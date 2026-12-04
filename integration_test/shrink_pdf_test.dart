// Real-device check of "Reduce file size (keeps text)": runs the app on an Android emulator, makes a PDF
// from photos, opens it again through the PDF picker, switches the option on and converts.
// This exercises PDFium via FFI, an isolate and a NativeCallable on Android (the PC tests cannot).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quick_pdf/main.dart' as app;
import 'package:quick_pdf/services/history_service.dart';

import 'sample_data.dart';

// ignore: avoid_print
void step(String message) => print('STEP: $message');

class _FakeImagePicker extends ImagePickerPlatform {
  List<String> next = [];
  @override
  Future<List<XFile>> getMultiImageWithOptions({MultiImagePickerOptions options = const MultiImagePickerOptions()}) async =>
      [for (final p in next) XFile(p)];
}

final class _LocalFile extends PlatformFile {
  _LocalFile(this._path);
  final String _path;
  @override
  String get name => _path.split('/').last;
  @override
  Uri get uri => Uri.file(_path);
  @override
  XFile get xFile => XFile(_path);
  @override
  int? lengthSync() => File(_path).lengthSync();
  @override
  Future<int?> length() async => File(_path).length();
  @override
  Future<Uint8List> readAsBytes() => File(_path).readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() => File(_path).openRead().map(Uint8List.fromList);
}

class _FakeFilePicker extends FilePickerPlatform {
  List<String> next = [];
  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async =>
      [for (final p in next) _LocalFile(p)];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shrink a PDF on a real Android runtime', (t) async {
    final dir = Directory('${Directory.systemTemp.path}/shrink_samples')..createSync(recursive: true);
    final f = <String, String>{};
    sampleJpegsBase64.forEach((name, b64) {
      f[name] = (File('${dir.path}/$name.jpg')..writeAsBytesSync(base64Decode(b64))).path;
    });
    expect(f.length, 6, reason: 'integration_test/sample_data.dart was not generated');
    final images = _FakeImagePicker();
    final files = _FakeFilePicker();
    ImagePickerPlatform.instance = images;
    FilePickerPlatform.instance = files;

    Future<void> wait(Duration d) async {
      final end = DateTime.now().add(d);
      while (DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await t.pump();
      }
    }

    Future<void> waitFor(Finder finder, {Duration timeout = const Duration(seconds: 150)}) async {
      step('waiting for $finder');
      final end = DateTime.now().add(timeout);
      while (finder.evaluate().isEmpty) {
        if (DateTime.now().isAfter(end)) throw TestFailure('timed out waiting for $finder');
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await t.pump();
      }
      await wait(const Duration(milliseconds: 400));
    }

    Future<void> tap(Finder finder) async {
      await waitFor(finder);
      await t.ensureVisible(finder.first);
      await t.tap(finder.first);
      await wait(const Duration(milliseconds: 500));
    }

    step('start app');
    await app.main();
    await wait(const Duration(seconds: 6));

    // 1) a PDF made from six photos (JPEG pages)
    images.next = [f['receipt_photo']!, f['invoice_photo']!, f['letter_photo']!, f['form_photo']!, f['idcard_photo']!, f['notes_photo']!];
    await tap(find.text('Gallery'));
    await waitFor(find.text('6 pages'));
    await wait(const Duration(seconds: 2));
    await t.enterText(find.byType(TextField), 'Source_Doc');
    await tap(find.text('Create PDF'));
    await waitFor(find.text('Done!'));
    await tap(find.text('Home'));
    final source = (await HistoryService.load()).first;
    step('source pdf: ${source.size} bytes, ${source.pages} pages');

    // 2) open that PDF again through the PDF picker -> merge screen (lossless) -> turn the option on
    files.next = [source.path];
    await tap(find.byIcon(Icons.picture_as_pdf_outlined));
    await waitFor(find.textContaining('Merging PDFs only'));
    await tap(find.text('Reduce file size (keeps text)'));
    await waitFor(find.text('Small'));
    await tap(find.text('Small'));

    // The predicted size must show up BEFORE converting ...
    await waitFor(find.textContaining('Estimated:'));
    final estimateText = find.textContaining('Estimated:').evaluate().map((e) => (e.widget as Text).data ?? '').first;
    step('ESTIMATE LINE: $estimateText');

    await t.enterText(find.byType(TextField), 'Shrunk_Doc');
    await tap(find.text('Create PDF'));
    step('shrinking...');
    await waitFor(find.text('Done!'));

    final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data ?? '').where((x) => x.contains('Size') || x.contains('No images') || x.contains('smaller')).toList();
    step('RESULT LINE: $texts');
    final shrunk = (await HistoryService.load()).first;
    step('shrunk pdf: ${shrunk.size} bytes (source ${source.size})');
    // ... and it must be the size the conversion really produced.
    final predicted = RegExp(r'≈([\d.]+ [KM]B)').firstMatch(estimateText)?.group(1);
    final produced = RegExp(r'→ ([\d.]+ [KM]B)').firstMatch(texts.join(' '))?.group(1);
    step('predicted $predicted, produced $produced');
    expect(predicted, isNotNull);
    expect(produced, predicted, reason: 'the size shown before converting must equal the final size');
    expect(shrunk.name, 'Shrunk_Doc.pdf');
    expect(shrunk.pages, source.pages);
    expect(shrunk.size, lessThanOrEqualTo(source.size), reason: 'shrinking must never make the file bigger');
    expect(File(shrunk.path).existsSync(), isTrue);
  }, timeout: const Timeout(Duration(minutes: 20)));
}
