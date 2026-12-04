import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx_engine/pdfrx_engine.dart';
import 'package:quick_pdf/models.dart';
import 'package:quick_pdf/services/pdf_import.dart';
import 'package:quick_pdf/services/pdf_service.dart';
import 'package:quick_pdf/services/pdf_compress.dart';

/// A noisy "photo" (hard to compress, like a real camera picture) as a high-quality JPEG.
List<int> _photo(int w, int h) {
  final rnd = math.Random(5);
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    final base = (p.x * 255 / w + p.y * 120 / h) % 256;
    p
      ..r = (base + rnd.nextInt(50)).clamp(0, 255)
      ..g = (255 - base + rnd.nextInt(50)).clamp(0, 255)
      ..b = (128 + 60 * math.sin(p.x / 40) + rnd.nextInt(50)).clamp(0, 255);
  }
  return img.encodeJpg(im, quality: 95);
}

Future<String> _makePdf(Directory d, String name, {bool withPhoto = true}) async {
  final doc = pw.Document();
  doc.addPage(pw.Page(
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Keep this text selectable 12345', style: const pw.TextStyle(fontSize: 22)),
      pw.SizedBox(height: 16),
      if (withPhoto) pw.Image(pw.MemoryImage(Uint8List.fromList(_photo(2400, 1600))), width: 420, height: 280, fit: pw.BoxFit.fill),
    ]),
  ));
  final f = File('${d.path}/$name.pdf')..writeAsBytesSync(await doc.save());
  return f.path;
}

Future<String> _run(String cmd, List<String> args) async {
  final r = await Process.run(cmd, args);
  return '${r.stdout}${r.stderr}';
}

void main() {
  late Directory tmp;
  var pdfiumOk = true;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('qcompress');
    try {
      await pdfrxInitialize();
    } catch (_) {
      pdfiumOk = false;
    }
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('keeps the text, shrinks the embedded photo to its display resolution', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final src = await _makePdf(tmp, 'photo');
    final res = await PdfCompress.compress(src, Quality.standard);

    // ignore: avoid_print
    print('original ${res.originalSize} B -> ${res.newSize} B (${(res.ratio * 100).toStringAsFixed(1)}%), '
        'images ${res.imagesRecompressed}/${res.imagesFound}');
    expect(res.imagesFound, 1);
    expect(res.imagesRecompressed, 1);
    expect(res.reduced, isTrue);
    expect(res.ratio, lessThan(0.4));

    final out = File('${tmp.path}/photo_small.pdf')..writeAsBytesSync(res.bytes);

    // 1) text is still real, selectable text
    expect(await _run('pdftotext', [out.path, '-']), contains('Keep this text selectable 12345'));
    // 2) still one page, and the image is still a JPEG but at roughly 150 dpi for a 420pt-wide picture
    expect(await _run('pdfinfo', [out.path]), matches(RegExp(r'Pages:\s+1')));
    final list = await _run('pdfimages', ['-list', out.path]);
    final m = RegExp(r'\n\s*1\s+0\s+image\s+(\d+)\s+(\d+)\s+\w+\s+\d+\s+\d+\s+jpeg').firstMatch(list);
    expect(m, isNotNull, reason: list);
    final w = int.parse(m![1]!);
    expect(w, inInclusiveRange(780, 900), reason: '420pt at 150dpi = 875px (was 2400px)');
  });

  test('page still looks like the original (image placed and scaled correctly)', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final src = await _makePdf(tmp, 'photo2');
    final res = await PdfCompress.compress(src, Quality.standard);
    final small = File('${tmp.path}/photo2_small.pdf')..writeAsBytesSync(res.bytes);
    for (final f in [src, small.path]) {
      await Process.run('pdftoppm', ['-r', '40', '-png', f, f.replaceAll('.pdf', '')]);
    }
    final a = img.decodePng(File('${src.replaceAll('.pdf', '')}-1.png').readAsBytesSync())!;
    final b = img.decodePng(File('${small.path.replaceAll('.pdf', '')}-1.png').readAsBytesSync())!;
    expect(a.width, b.width);
    expect(a.height, b.height);
    var diff = 0.0;
    for (var y = 0; y < a.height; y++) {
      for (var x = 0; x < a.width; x++) {
        final p = a.getPixel(x, y), q = b.getPixel(x, y);
        diff += ((p.r - q.r).abs() + (p.g - q.g).abs() + (p.b - q.b).abs()) / 3;
      }
    }
    final mean = diff / (a.width * a.height);
    // ignore: avoid_print
    print('mean per-pixel difference at 40 dpi: ${mean.toStringAsFixed(2)} / 255');
    expect(mean, lessThan(12));
  });

  test('a text-only PDF is returned unchanged (nothing to shrink)', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final src = await _makePdf(tmp, 'textonly', withPhoto: false);
    final res = await PdfCompress.compress(src, Quality.low);
    expect(res.imagesFound, 0);
    expect(res.reduced, isFalse);
    expect(res.bytes, File(src).readAsBytesSync());
  });

  test('never returns a bigger file than the input', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    // a tiny image already smaller than anything we could produce
    final doc = pw.Document();
    final tiny = img.encodeJpg(img.Image(width: 40, height: 40), quality: 30);
    doc.addPage(pw.Page(build: (_) => pw.Image(pw.MemoryImage(Uint8List.fromList(tiny)), width: 300, height: 300)));
    final f = File('${tmp.path}/tiny.pdf')..writeAsBytesSync(await doc.save());
    final res = await PdfCompress.compress(f.path, Quality.high);
    expect(res.newSize, lessThanOrEqualTo(res.originalSize));
  });

  test('merge two PDFs, then shrink: text of both stays real text, size drops', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final a = await _makePdf(tmp, 'mergeA');
    final b = await _makePdf(tmp, 'mergeB');
    final merged = await PdfImport.mergeLossless([
      PageItem.pdfPage(id: 1, thumbPath: '', pdfPath: a, index: 0),
      PageItem.pdfPage(id: 2, thumbPath: '', pdfPath: b, index: 0),
    ]);
    final f = File('${tmp.path}/merged.pdf')..writeAsBytesSync(merged);
    final res = await PdfCompress.compress(f.path, Quality.low);
    expect(res.imagesFound, 2);
    expect(res.reduced, isTrue);
    expect(res.ratio, lessThan(0.3));
    final out = File('${tmp.path}/merged_small.pdf')..writeAsBytesSync(res.bytes);
    expect(await _run('pdfinfo', [out.path]), matches(RegExp(r'Pages:\s+2')));
    final text = await _run('pdftotext', [out.path, '-']);
    expect('Keep this text selectable'.allMatches(text).length, 2);
  });

  test('a corrupt / non-PDF file fails cleanly instead of crashing', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final f = File('${tmp.path}/broken.pdf')..writeAsStringSync('this is not a pdf');
    await expectLater(PdfCompress.compress(f.path, Quality.standard), throwsA(isA<Object>()));
  });

  test('a PDF whose picture is a PNG (not JPEG): reports it instead of silently doing nothing', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final doc = pw.Document();
    final png = img.encodePng(img.Image(width: 600, height: 400)..clear(img.ColorRgb8(10, 120, 200)));
    doc.addPage(pw.Page(build: (_) => pw.Image(pw.MemoryImage(Uint8List.fromList(png)), width: 300, height: 200)));
    final f = File('${tmp.path}/png.pdf')..writeAsBytesSync(await doc.save());
    final res = await PdfCompress.compress(f.path, Quality.low);
    expect(res.imagesFound, 1);
    expect(res.imagesRecompressed, 0);
    expect(res.skippedNotJpeg, 1, reason: 'the stats must say why nothing was shrunk');
    expect(res.reduced, isFalse);
  });

  test('convert-to-images keeps each PDF page size and shrinks a photo PDF a lot', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final src = await _makePdf(tmp, 'toimg');
    final items = await PdfImport.importPages([src], nextId: () => 0);
    expect(items.length, 1);
    expect(items.first.ptWidth, closeTo(595.28, 0.5)); // the `pdf` package default page is A4
    expect(items.first.ptHeight, closeTo(841.89, 0.5));

    final out = '${tmp.path}/toimg_images.pdf';
    final size = await PdfService.build(
      pages: items,
      options: const PdfOptions(quality: Quality.low, pageSize: PageSizeMode.original),
      outPath: out,
    );
    final info = await _run('pdfinfo', [out]);
    expect(info, matches(RegExp(r'Page size:\s+595\.\d+ x 841\.\d+ pts')), reason: info);
    expect(size, lessThan(File(src).lengthSync() ~/ 5));
    // the price: the text is now part of the picture
    expect((await _run('pdftotext', [out, '-'])).trim(), isEmpty);
  });

  test('sampled estimate for PDF pages is close to what the conversion really produces', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final a = await _makePdf(tmp, 'estA');
    final b = await _makePdf(tmp, 'estB');
    final items = await PdfImport.importPages([a, b], nextId: () => 0);
    for (final q in [Quality.standard, Quality.low]) {
      final estimate = await PdfService.estimateTotal(items, q, DocFilter.original);
      final out = '${tmp.path}/est_${q.name}.pdf';
      final actual = await PdfService.build(pages: items, options: PdfOptions(quality: q, pageSize: PageSizeMode.original), outPath: out);
      // ignore: avoid_print
      print('${q.name}: estimate $estimate B vs real $actual B (${(estimate / actual * 100).round()}%)');
      expect(estimate / actual, inInclusiveRange(0.6, 1.4), reason: 'estimate $estimate vs real $actual');
    }
  });

  test('importPages has no page cap and reports progress', () async {
    if (!pdfiumOk) return markTestSkipped('PDFium unavailable');
    final doc = pw.Document();
    for (var i = 0; i < 45; i++) {
      doc.addPage(pw.Page(build: (_) => pw.Text('page ${i + 1}')));
    }
    final f = File('${tmp.path}/many.pdf')..writeAsBytesSync(await doc.save());
    final progress = <int>[];
    final items = await PdfImport.importPages([f.path], nextId: () => 0, onProgress: (d, t) => progress.add(d * 1000 + t));
    expect(items.length, 45, reason: 'pages beyond 20 (and 60) must not be dropped');
    expect(progress.first, 0 * 1000 + 45);
    expect(progress.last, 45 * 1000 + 45);
  });
}
