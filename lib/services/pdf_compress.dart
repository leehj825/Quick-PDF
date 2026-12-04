import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as img;
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models.dart';

class EncryptedPdfCompressException implements Exception {
  const EncryptedPdfCompressException();
}

class PdfCompressResult {
  const PdfCompressResult({
    required this.bytes,
    required this.originalSize,
    required this.imagesFound,
    required this.imagesRecompressed,
    this.skippedNotJpeg = 0,
    this.skippedColor = 0,
    this.skippedSmall = 0,
  });

  /// The smaller of (original, recompressed) PDF, so the result is never bigger than the input.
  final Uint8List bytes;
  final int originalSize;
  final int imagesFound;
  final int imagesRecompressed;

  /// Why the other images were left alone: not a plain JPEG (PNG/JBIG2/JPEG2000/masks...), a colour
  /// space that does not survive re-encoding (CMYK...), or already as small as we could make it.
  final int skippedNotJpeg, skippedColor, skippedSmall;

  int get newSize => bytes.length;
  bool get reduced => newSize < originalSize;
  double get ratio => originalSize == 0 ? 1 : newSize / originalSize;
}

/// Shrinks a PDF while keeping its text and vector graphics untouched: only the embedded JPEG
/// images are downscaled to the resolution they are actually shown at and re-encoded.
/// Works through PDFium (already bundled for PDF import), so it adds no new native library.
class PdfCompress {
  /// (target resolution in dpi for images, JPEG quality) per preset.
  static ({int dpi, int jpeg}) params(Quality q) => switch (q) {
        Quality.high => (dpi: 200, jpeg: 90),
        Quality.standard => (dpi: 150, jpeg: 75),
        Quality.low => (dpi: 100, jpeg: 55),
      };

  static Future<PdfCompressResult> compress(String path, Quality quality, {bool inIsolate = true}) async {
    final originalSize = await File(path).length();
    PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(path, passwordProvider: () => null);
    } on PdfPasswordException {
      throw const EncryptedPdfCompressException();
    }
    try {
      final p = params(quality);
      final modulePath = Pdfrx.pdfiumModulePath;
      final pageCount = doc.pages.length;
      // The pdfrx worker is paused while this task runs, so PDFium is only touched from one thread.
      final stats = await doc.useNativeDocumentHandle<_Stats>(
        (handle) => inIsolate
            ? Isolate.run(() => _recompressImages(handle, pageCount, p.dpi, p.jpeg, modulePath))
            : _recompressImages(handle, pageCount, p.dpi, p.jpeg, modulePath),
      );
      var out = await doc.encodePdf();
      if (stats.recompressed == 0 || out.length >= originalSize) {
        out = Uint8List.fromList(await File(path).readAsBytes()); // nothing gained: keep the original
      }
      return PdfCompressResult(
        bytes: out,
        originalSize: originalSize,
        imagesFound: stats.found,
        imagesRecompressed: stats.recompressed,
        skippedNotJpeg: stats.notJpeg,
        skippedColor: stats.color,
        skippedSmall: stats.small,
      );
    } finally {
      doc.dispose();
    }
  }
}

class _Stats {
  const _Stats(this.found, this.recompressed, this.notJpeg, this.color, this.small);
  final int found, recompressed, notJpeg, color, small;
}

/// Runs in a background isolate. [docAddress] is a live FPDF_DOCUMENT of the (paused) pdfrx worker.
_Stats _recompressImages(int docAddress, int pageCount, int dpi, int jpegQuality, String? modulePath) {
  final pdfium = getPdfium(modulePath: modulePath);
  final doc = FPDF_DOCUMENT.fromAddress(docAddress);
  var found = 0, replaced = 0, notJpeg = 0, badColor = 0, small = 0;

  final meta = calloc<FPDF_IMAGEOBJ_METADATA>();
  final matrix = calloc<FS_MATRIX>();
  final nameBuf = calloc<ffi.Uint8>(64);
  final pagesPtr = calloc<FPDF_PAGE>(1);
  final access = calloc<FPDF_FILEACCESS>();
  try {
    for (var pi = 0; pi < pageCount; pi++) {
      final page = pdfium.FPDF_LoadPage(doc, pi);
      if (page == ffi.nullptr) continue;
      pagesPtr[0] = page;
      var changed = false;
      final count = pdfium.FPDFPage_CountObjects(page);
      for (var oi = 0; oi < count; oi++) {
        final obj = pdfium.FPDFPage_GetObject(page, oi);
        if (obj == ffi.nullptr || pdfium.FPDFPageObj_GetType(obj) != FPDF_PAGEOBJ_IMAGE) continue;
        found++;

        // Only plain JPEG (DCT) images, in colour spaces that survive a decode/encode round trip.
        if (pdfium.FPDFImageObj_GetImageFilterCount(obj) != 1) {
          notJpeg++;
          continue;
        }
        final nameLen = pdfium.FPDFImageObj_GetImageFilter(obj, 0, nameBuf.cast(), 64);
        if (nameLen <= 1 || nameLen > 64) {
          notJpeg++;
          continue;
        }
        final filter = String.fromCharCodes(nameBuf.asTypedList(nameLen - 1));
        if (filter != 'DCTDecode') {
          notJpeg++;
          continue;
        }
        if (pdfium.FPDFImageObj_GetImageMetadata(obj, page, meta) == 0) continue;
        final cs = meta.ref.colorspace;
        if (!const {
          FPDF_COLORSPACE_DEVICEGRAY, FPDF_COLORSPACE_DEVICERGB, FPDF_COLORSPACE_CALGRAY,
          FPDF_COLORSPACE_CALRGB, FPDF_COLORSPACE_ICCBASED,
        }.contains(cs)) {
          badColor++;
          continue;
        }
        final w = meta.ref.width, h = meta.ref.height;
        if (w == 0 || h == 0) continue;

        // Size the image is shown at, in points (from its placement matrix).
        if (pdfium.FPDFPageObj_GetMatrix(obj, matrix) == 0) continue;
        final shownW = math.sqrt(matrix.ref.a * matrix.ref.a + matrix.ref.b * matrix.ref.b);
        final shownH = math.sqrt(matrix.ref.c * matrix.ref.c + matrix.ref.d * matrix.ref.d);
        if (shownW <= 1 || shownH <= 1) continue;
        final scale = math.min(1.0, math.max(shownW / 72 * dpi / w, shownH / 72 * dpi / h));

        // Original JPEG bytes.
        final rawLen = pdfium.FPDFImageObj_GetImageDataRaw(obj, ffi.nullptr, 0);
        if (rawLen <= 0) continue;
        final rawBuf = calloc<ffi.Uint8>(rawLen);
        Uint8List raw;
        try {
          if (pdfium.FPDFImageObj_GetImageDataRaw(obj, rawBuf.cast(), rawLen) != rawLen) continue;
          raw = Uint8List.fromList(rawBuf.asTypedList(rawLen));
        } finally {
          calloc.free(rawBuf);
        }

        final decoded = img.decodeJpg(raw);
        if (decoded == null) {
          notJpeg++;
          continue;
        }
        final resized = scale < 0.98
            ? img.copyResize(decoded, width: math.max(1, (w * scale).round()), interpolation: img.Interpolation.average)
            : decoded;
        final jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: jpegQuality));
        if (jpeg.length >= raw.length * 0.95) {
          small++; // not worth it: keep the original image
          continue;
        }
        if (_loadJpeg(pdfium, pagesPtr, obj, access, jpeg)) {
          replaced++;
          changed = true;
        }
      }
      if (changed) pdfium.FPDFPage_GenerateContent(page);
      pdfium.FPDF_ClosePage(page);
    }
  } finally {
    calloc.free(meta);
    calloc.free(matrix);
    calloc.free(nameBuf);
    calloc.free(pagesPtr);
    calloc.free(access);
  }
  return _Stats(found, replaced, notJpeg, badColor, small);
}

/// Replaces the image of [obj] with [jpeg].
///
/// Uses the *Inline* loader: PDFium copies the JPEG immediately, so the callback and buffer can be freed
/// as soon as it returns. (The non-inline `FPDFImageObj_LoadJpegFile` keeps reading through the callback
/// until the document is saved, which crashes once the callback is gone.)
bool _loadJpeg(PDFium pdfium, ffi.Pointer<FPDF_PAGE> pages, FPDF_PAGEOBJECT obj,
    ffi.Pointer<FPDF_FILEACCESS> access, Uint8List jpeg) {
  final data = calloc<ffi.Uint8>(jpeg.length);
  data.asTypedList(jpeg.length).setAll(0, jpeg);
  final callable = ffi.NativeCallable<
      ffi.Int Function(ffi.Pointer<ffi.Void>, ffi.UnsignedLong, ffi.Pointer<ffi.UnsignedChar>, ffi.UnsignedLong)>.isolateLocal(
    (ffi.Pointer<ffi.Void> param, int position, ffi.Pointer<ffi.UnsignedChar> out, int size) {
      if (position + size > jpeg.length) return 0;
      out.cast<ffi.Uint8>().asTypedList(size).setRange(0, size, data.asTypedList(jpeg.length), position);
      return 1;
    },
    exceptionalReturn: 0,
  );
  try {
    access.ref.m_FileLen = jpeg.length;
    access.ref.m_GetBlock = callable.nativeFunction;
    access.ref.m_Param = ffi.nullptr;
    return pdfium.FPDFImageObj_LoadJpegFileInline(pages, 1, obj, access) != 0;
  } finally {
    callable.close();
    calloc.free(data);
  }
}
