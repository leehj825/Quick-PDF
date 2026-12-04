import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

import '../l10n.dart';
import '../models.dart';
import '../services/filters.dart';
import '../services/history_service.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../services/reward_service.dart';
import '../services/pdf_compress.dart';
import '../services/pdf_import.dart';
import 'busy_dialog.dart';
import 'page_editor_screen.dart';
import 'reward_sheet.dart';
import 'result_screen.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.initialItems});
  final List<PageItem> initialItems;
  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final List<PageItem> _pages = [];
  int _nextId = 0;
  final _name = TextEditingController(text: HistoryService.defaultName());
  Quality _quality = Quality.standard;
  DocFilter _filter = DocFilter.original;
  PageSizeMode _size = PageSizeMode.letter; // default: Letter
  bool _margin = false;
  bool _shrink = false; // PDF-only mode: shrink embedded images, keep text/vectors
  bool _shrinking = false;
  bool _forceImages = false; // PDF-only input: turn the pages into images instead of keeping the text
  bool _ocr = false; // searchable PDF (English); needs a rewarded-ad credit
  bool _premium = false; // this conversion uses a rewarded-ad credit (text recognition)
  ({int done, int total})? _progress;

  // Size estimate shown before converting (exact for "keep text", sampled for "convert to images").
  _Estimate? _estimate;
  bool _estBusy = false;
  int _estGen = 0;
  Timer? _estTimer;
  Future<void>? _estRun;

  /// Reserves a credit for this conversion (asks for a rewarded ad if there is none).
  Future<bool> _ensurePremium(String reasonKey) async {
    if (_premium) return true;
    if (RewardService.instance.credits.value > 0) {
      setState(() => _premium = true);
      return true;
    }
    final ok = await showRewardSheet(context, reasonKey: reasonKey);
    if (ok && mounted) setState(() => _premium = true);
    return ok;
  }

  @override
  void initState() {
    super.initState();
    _addItems(widget.initialItems, notify: false);
  }

  @override
  void dispose() {
    _estTimer?.cancel();
    _estimate?.discard();
    _name.dispose();
    super.dispose();
  }

  /// True when every page is an imported PDF page.
  bool get _allPdf => _pages.isNotEmpty && _pages.every((p) => p.isPdfPage);

  /// PDF pages only and the user keeps the text: the pages are merged as they are (lossless).
  bool get _lossless => _allPdf && !_forceImages;

  // ---- size estimate -------------------------------------------------------------------------
  bool get _needsAsyncEstimate => (_lossless && _shrink) || (!_lossless && _pages.any((p) => p.isPdfPage));
  String get _modeKey => _lossless ? 'shrink|${_quality.name}' : 'img|${_quality.name}|${_filter.name}';

  /// Same pages + settings (order and rotation do not change the size).
  String _sizeKey() => '$_modeKey|${(_pages.map((p) => '${p.pdfPath ?? p.path}:${p.pdfPageIndex}').toList()..sort()).join('|')}';

  /// Exactly the same output (also order and rotation): the estimated file can be reused.
  String _fileKey() => '${_sizeKey()}#${_pages.map((p) => '${p.id}:${p.quarterTurns}').join(',')}';

  /// Call inside setState: forgets the old estimate and starts a new one after a short pause.
  void _scheduleEstimate() {
    _estTimer?.cancel();
    final gen = ++_estGen;
    if (!_needsAsyncEstimate) {
      _estBusy = false;
      _estimate?.discard();
      _estimate = null;
      return;
    }
    _estBusy = true;
    _estTimer = Timer(const Duration(milliseconds: 500), () {
      // One estimate at a time: PDFium must not be used from two places at once.
      final previous = _estRun ?? Future<void>.value();
      _estRun = previous.then((_) => gen == _estGen ? _runEstimate(gen) : null);
    });
  }

  Future<void> _runEstimate(int gen) async {
    final sizeKey = _sizeKey(), fileKey = _fileKey();
    try {
      final e = _lossless ? await _estimateShrink(sizeKey, fileKey) : await _estimateImages(sizeKey, fileKey);
      if (!mounted || gen != _estGen) {
        e.discard();
        return;
      }
      setState(() {
        _estimate?.discard();
        _estimate = e;
        _estBusy = false;
      });
    } catch (_) {
      if (mounted && gen == _estGen) {
        setState(() {
          _estimate?.discard();
          _estimate = null;
          _estBusy = false;
        });
      }
    }
  }

  /// Exact: really shrinks the merged PDF once; the result is kept so "Create" can reuse it.
  Future<_Estimate> _estimateShrink(String sizeKey, String fileKey) async {
    final merged = await PdfImport.mergeLossless(List.of(_pages));
    final id = DateTime.now().microsecondsSinceEpoch;
    final src = File('${Directory.systemTemp.path}/est_src_$id.pdf');
    await src.writeAsBytes(merged, flush: true);
    try {
      final res = await PdfCompress.compress(src.path, _quality);
      final out = File('${Directory.systemTemp.path}/est_out_$id.pdf');
      await out.writeAsBytes(res.bytes, flush: true);
      return _Estimate(
        sizeKey: sizeKey,
        fileKey: fileKey,
        size: res.newSize,
        baseline: res.originalSize,
        file: out.path,
        noGain: !res.reduced,
        stats: res,
      );
    } finally {
      if (src.existsSync()) src.deleteSync();
    }
  }

  /// Sampled: renders up to three PDF pages and scales by the page count.
  Future<_Estimate> _estimateImages(String sizeKey, String fileKey) async {
    int? baseline;
    if (_allPdf) baseline = (await PdfImport.mergeLossless(List.of(_pages))).length;
    final size = await PdfService.estimateTotal(List.of(_pages), _quality, _filter);
    return _Estimate(sizeKey: sizeKey, fileKey: fileKey, size: size, baseline: baseline);
  }

  void _addPaths(List<String> paths, {bool notify = true}) =>
      _addItems([for (final p in paths) PageItem(id: 0, path: p)], notify: notify);

  void _addItems(List<PageItem> items, {bool notify = true}) {
    for (final it in items) {
      it.id = _nextId++;
    }
    if (notify) {
      setState(() {
        _pages.addAll(items);
        _scheduleEstimate();
      });
    } else {
      _pages.addAll(items);
    }
  }

  Future<void> _addMore() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(s('gallery')),
              onTap: () => Navigator.pop(c, 'gallery')),
          ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(s('scan')),
              onTap: () => Navigator.pop(c, 'scan')),
          ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(s('importPdf')),
              onTap: () => Navigator.pop(c, 'pdf')),
        ]),
      ),
    );
    if (choice == 'gallery') {
      final f = await ImagePicker().pickMultiImage();
      _addPaths(f.map((e) => e.path).toList());
    } else if (choice == 'pdf') {
      try {
        final paths = await PdfImport.pickPdfPaths();
        if (paths.isEmpty || !mounted) return;
        final items = await runWithBusyDialog(
          context,
          (a, b) => s('loadingPages', {'a': a, 'b': b}),
          (report) => PdfImport.importPages(paths, nextId: () => 0, onProgress: report),
        );
        _addItems(items);
      } on EncryptedPdfException {
        messenger.showSnackBar(SnackBar(content: Text(s('pdfEncrypted'))));
      } catch (_) {
        messenger.showSnackBar(SnackBar(content: Text(s('pdfFailed'))));
      }
    } else if (choice == 'scan') {
      final scanner = DocumentScanner(
          options: DocumentScannerOptions(documentFormats: {DocumentFormat.jpeg}, isGalleryImport: false));
      try {
        final r = await scanner.scanDocument();
        _addPaths(r.images ?? []);
      } catch (_) {} finally {
        scanner.close();
      }
    }
  }

  Future<void> _make() async {
    final s = S.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final useOcr = _ocr && _premium;
    final ocr = useOcr ? OcrService() : null;
    int? beforeSize;
    var noGain = false, keptOriginal = false, tip = false;
    String? details;
    try {
      setState(() => _progress = (done: 0, total: _pages.length));
      final dir = await HistoryService.pdfDir();
      final name = HistoryService.sanitize(_name.text);
      final id = DateTime.now().millisecondsSinceEpoch.toString();
      final path = '${dir.path}/$id.pdf';
      int size;

      // A size estimate may still be running: wait for it (PDFium is used by one task at a time).
      _estTimer?.cancel();
      _estGen++;
      await _estRun;

      PdfCompressResult? stats;
      if (_lossless) {
        // PDF pages only, text kept: copy the pages as they are ...
        var bytes = await PdfImport.mergeLossless(_pages);
        if (_shrink) {
          // ... and optionally shrink only the embedded images (text and vectors are untouched).
          if (mounted) setState(() => _shrinking = true);
          final e = _estimate;
          if (e != null && e.fileKey == _fileKey() && e.file != null && File(e.file!).existsSync()) {
            // The estimate already did exactly this work: reuse it.
            bytes = await File(e.file!).readAsBytes();
            stats = e.stats;
          } else {
            final tmp = File('${Directory.systemTemp.path}/merge_$id.pdf');
            await tmp.writeAsBytes(bytes, flush: true);
            try {
              stats = await PdfCompress.compress(tmp.path, _quality);
              bytes = stats.bytes;
            } finally {
              if (tmp.existsSync()) tmp.deleteSync();
            }
          }
          beforeSize = stats!.originalSize;
          noGain = !stats.reduced;
          if (stats.imagesFound > 0) {
            details = s('shrinkDetails', {
              'total': stats.imagesFound,
              'done': stats.imagesRecompressed,
              'ot': stats.skippedNotJpeg + stats.skippedColor,
              'sm': stats.skippedSmall,
            });
          }
          tip = !noGain && stats.ratio > 0.9;
        }
        await File(path).writeAsBytes(bytes, flush: true);
        size = bytes.length;
      } else {
        // Pages are rendered to images. For PDF-only input, remember the original to compare with.
        final merged = _allPdf ? await PdfImport.mergeLossless(_pages) : null;
        size = await PdfService.build(
          pages: _pages,
          options: PdfOptions(quality: _quality, filter: _filter, pageSize: _size, margin: _margin, ocr: useOcr),
          outPath: path,
          recognize: ocr?.recognize,
          onProgress: (d, t) => mounted ? setState(() => _progress = (done: d, total: t)) : null,
        );
        if (merged != null) {
          beforeSize = merged.length;
          if (size >= merged.length) {
            // Images would be bigger than the original: keep the original pages instead.
            await File(path).writeAsBytes(merged, flush: true);
            size = merged.length;
            keptOriginal = true;
          }
        }
      }
      final entry = HistoryEntry(
          id: id, name: '$name.pdf', path: path, pages: _pages.length, size: size, createdAt: DateTime.now());
      await HistoryService.add(entry);
      if (useOcr && !keptOriginal) await RewardService.instance.consume(); // only when text recognition really ran
      final count = await HistoryService.bumpSuccessCount();
      nav.pushReplacement(MaterialPageRoute(
          builder: (_) => ResultScreen(
                entry: entry,
                askReview: count == 3,
                originalSize: beforeSize,
                noGain: noGain,
                keptOriginal: keptOriginal,
                details: details,
                tip: tip,
              )));
    } on EncryptedPdfException catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s('pdfEncrypted'))));
      if (mounted) setState(() { _progress = null; _shrinking = false; });
    } on EncryptedPdfCompressException catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s('pdfEncrypted'))));
      if (mounted) setState(() { _progress = null; _shrinking = false; });
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s('error'))));
      if (mounted) setState(() { _progress = null; _shrinking = false; });
    } finally {
      await ocr?.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final busy = _progress != null;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s('total', {'n': _pages.length}), style: const TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            TextButton.icon(
              onPressed: busy ? null : _addMore,
              icon: const Icon(Icons.add, color: Colors.white),
              label: Text(s('add'), style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
        body: Column(children: [
          Expanded(
            child: ReorderableGridView.builder(
              padding: const EdgeInsets.all(12),
              dragEnabled: !busy,
              dragStartDelay: const Duration(milliseconds: 250),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: _pages.length,
              onDragStart: (_) => HapticFeedback.mediumImpact(),
              onReorder: (o, n) => setState(() => _pages.insert(n, _pages.removeAt(o))),
              itemBuilder: (_, i) => _thumb(_pages[i], i),
            ),
          ),
          Material(
            elevation: 8,
            color: cs.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: SingleChildScrollView(child: _panel(s, busy)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _thumb(PageItem p, int i) {
    return GestureDetector(
      key: ValueKey(p.id),
      onTap: _progress != null || _lossless
          ? null
          : () async {
              await Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => PageEditorScreen(item: p, filter: _filter)));
              setState(() {});
            },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(
            color: Colors.black12,
            child: ColorFiltered(
              colorFilter: _lossless ? const ColorFilter.mode(Colors.transparent, BlendMode.dst) : buildColorFilter(_filter, p.brightness, p.contrast),
              child: RotatedBox(
                quarterTurns: p.quarterTurns,
                child: Image.file(File(p.path), fit: BoxFit.cover, cacheWidth: 360),
              ),
            ),
          ),
          Positioned(
            left: 6,
            top: 6,
            child: CircleAvatar(
              radius: 12,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          ),
          if (_lossless)
            Positioned(
              left: 0,
              bottom: 0,
              child: InkResponse(
                radius: 24,
                onTap: _progress != null ? null : () => setState(() => p.quarterTurns = (p.quarterTurns + 1) % 4),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: CircleAvatar(radius: 14, backgroundColor: Colors.black54, child: Icon(Icons.rotate_right, size: 18, color: Colors.white)),
                ),
              ),
            ),
          Positioned(
            right: 0,
            top: 0,
            child: InkResponse(
              radius: 24,
              onTap: _progress != null
                  ? null
                  : () {
                      setState(() {
                        _pages.remove(p);
                        _scheduleEstimate();
                      });
                      if (_pages.isEmpty) Navigator.of(context).pop();
                    },
              child: const Padding(
                padding: EdgeInsets.all(12), // 48dp touch area with 24dp icon
                child: CircleAvatar(radius: 10, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _nameField(S s, bool busy) => TextField(
        controller: _name,
        enabled: !busy,
        decoration: InputDecoration(
          labelText: s('filename'),
          suffixText: '.pdf',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  Widget _panel(S s, bool busy) {
    final est = PdfService.estimateSize(_pages, _quality);
    Widget label(String t, [String? trailing]) => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
            if (trailing != null) Text(trailing, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        );
    Widget seg<T>(T value, Map<T, String> opts, ValueChanged<T> on) => SizedBox(
          width: double.infinity,
          child: SegmentedButton<T>(
            showSelectedIcon: false,
            style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 44))),
            segments: [for (final e in opts.entries) ButtonSegment(value: e.key, label: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis))],
            selected: {value},
            onSelectionChanged: busy ? null : (v) => setState(() => on(v.first)),
          ),
        );
    final e = _estimate;
    final estValid = e != null && e.sizeKey == _sizeKey();
    String pct(_Estimate x) => '${((1 - x.size / x.baseline!) * 100).round()}';

    // Keep text <-> convert to images, only when every page comes from a PDF.
    final Widget modeBlock = !_allPdf
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: seg<bool>(_forceImages, {false: s('modeKeepText'), true: s('modeImages')}, (v) {
              _forceImages = v;
              if (v) _size = PageSizeMode.original; // keep each page's own size
              _scheduleEstimate();
            }),
          );

    // Estimated result next to the options (shrink: exact, images: sampled).
    Widget estimateBlock({required bool showDetails}) {
      if (!estValid) {
        if (!_estBusy) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Row(children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text(s('estimating'), style: const TextStyle(fontSize: 12)),
          ]),
        );
      }
      final x = e;
      final lines = <Widget>[];
      if (x.baseline != null) {
        final bool bad = x.noGain || x.size >= x.baseline!;
        final String text = _lossless
            ? (x.noGain
                ? s('estimateNoGain')
                : s('estimateLine', {'a': HistoryService.formatSize(x.baseline!), 'b': HistoryService.formatSize(x.size), 'p': pct(x)}))
            : (x.size >= x.baseline!
                ? s('estimateBigger', {'a': HistoryService.formatSize(x.baseline!), 'b': HistoryService.formatSize(x.size)})
                : s('estimateLine', {'a': HistoryService.formatSize(x.baseline!), 'b': HistoryService.formatSize(x.size), 'p': pct(x)}));
        lines.add(Text(text,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: bad ? const Color(0xFFB45309) : const Color(0xFF059669))));
      }
      final st = x.stats;
      if (showDetails && st != null && st.imagesFound > 0) {
        lines.add(Text(
            s('shrinkDetails', {
              'total': st.imagesFound,
              'done': st.imagesRecompressed,
              'ot': st.skippedNotJpeg + st.skippedColor,
              'sm': st.skippedSmall,
            }),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)));
      } else if (showDetails && st != null && st.imagesFound == 0) {
        lines.add(Text(s('noGain'), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)));
      }
      return Padding(padding: const EdgeInsets.only(top: 6, bottom: 2), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines));
    }

    if (_lossless) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            const Icon(Icons.info_outline, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(_shrink ? s('shrinkPdfSub') : s('pdfMergeNote'), style: const TextStyle(fontSize: 13))),
          ]),
        ),
        modeBlock,
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(s('shrinkPdf'), style: const TextStyle(fontWeight: FontWeight.w600)),
          value: _shrink,
          onChanged: busy
              ? null
              : (v) => setState(() {
                    _shrink = v;
                    _scheduleEstimate();
                  }),
        ),
        if (_shrink) ...[
          label(s('quality')),
          seg(_quality, {Quality.high: s('qHigh'), Quality.standard: s('qStd'), Quality.low: s('qLow')}, (v) {
            _quality = v;
            _scheduleEstimate();
          }),
          estimateBlock(showDetails: true),
          const SizedBox(height: 8),
        ],
        _nameField(s, busy),
        const SizedBox(height: 12),
        FilledButton(onPressed: busy || _pages.isEmpty ? null : _make, child: Text(busy ? (_shrinking ? s('shrinking') : s('progress', {'a': _progress!.done, 'b': _progress!.total})) : s('make'))),
        if (busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
      ]);
    }
    final String estText = _needsAsyncEstimate
        ? (estValid ? '${s('estimate')}: ≈ ${HistoryService.formatSize(e.size)}' : s('estimating'))
        : '${s('estimate')}: ≈ ${HistoryService.formatSize(est)}';
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_allPdf) ...[
        modeBlock,
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.info_outline, size: 16)),
            const SizedBox(width: 8),
            Expanded(child: Text(s('modeImagesNote'), style: const TextStyle(fontSize: 12))),
          ]),
        ),
      ],
      label(s('filter')),
      seg(_filter, {DocFilter.original: s('fOriginal'), DocFilter.vivid: s('fVivid'), DocFilter.mono: s('fMono')}, (v) {
        _filter = v;
        _scheduleEstimate();
      }),
      label(s('quality'), estText),
      seg(_quality, {Quality.high: s('qHigh'), Quality.standard: s('qStd'), Quality.low: s('qLow')}, (v) {
        _quality = v;
        _scheduleEstimate();
      }),
      if (_allPdf) estimateBlock(showDetails: false),
      label(s('pageSize')),
      seg(_size, {PageSizeMode.letter: s('letter'), PageSizeMode.a4: s('a4'), PageSizeMode.original: s('original')}, (v) => _size = v),
      const SizedBox(height: 4),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _name,
            enabled: !busy,
            decoration: InputDecoration(
              labelText: s('filename'),
              suffixText: '.pdf',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilterChip(
          label: Text(s('margin')),
          selected: _margin,
          onSelected: busy ? null : (v) => setState(() => _margin = v),
        ),
      ]),
      ValueListenableBuilder<int>(
        valueListenable: RewardService.instance.credits,
        builder: (ctx, credits, _) {
          final unlocked = _premium || credits > 0;
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Row(children: [
              Flexible(child: Text(s('ocr'), style: const TextStyle(fontWeight: FontWeight.w600))),
              if (!unlocked)
                const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.ondemand_video, size: 16, color: Color(0xFF2563EB))),
            ]),
            subtitle: Text(unlocked ? s('ocrSub') : s('adUnlock'), style: const TextStyle(fontSize: 12)),
            value: _ocr,
            onChanged: busy
                ? null
                : (v) async {
                    if (!v) {
                      setState(() => _ocr = false);
                    } else if (await _ensurePremium('rewardReasonOcr')) {
                      setState(() => _ocr = true);
                    }
                  },
          );
        },
      ),
      const SizedBox(height: 4),
      FilledButton(
        onPressed: busy || _pages.isEmpty ? null : _make,
        child: Text(busy ? s('progress', {'a': _progress!.done, 'b': _progress!.total}) : s('make')),
      ),
      if (busy)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: LinearProgressIndicator(value: _progress!.total == 0 ? null : _progress!.done / _progress!.total),
        ),
    ]);
  }
}

/// A size estimate shown before converting. For "keep text" it also holds the finished output file,
/// so pressing "Create" can reuse it instead of shrinking the PDF a second time.
class _Estimate {
  _Estimate({
    required this.sizeKey,
    required this.fileKey,
    required this.size,
    this.baseline,
    this.file,
    this.noGain = false,
    this.stats,
  });

  final String sizeKey, fileKey;
  final int size;
  final int? baseline; // size of the original (merged) PDF
  final String? file; // finished output (keep-text mode)
  final bool noGain;
  final PdfCompressResult? stats;

  void discard() {
    final f = file;
    if (f != null) {
      try {
        File(f).deleteSync();
      } catch (_) {}
    }
  }
}
