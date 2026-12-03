import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quick_pdf/l10n.dart';
import 'package:quick_pdf/main.dart';

void main() {
  Future<(String lang, String text)> probe(WidgetTester tester, Locale phoneLocale) async {
    late String lang, text;
    await tester.pumpWidget(QuickPdfApp(
      locale: phoneLocale, // what the OS reports as the system language
      home: Builder(builder: (c) {
        lang = Localizations.localeOf(c).languageCode;
        text = S.of(c)('gallery');
        MaterialLocalizations.of(c).backButtonTooltip; // must exist for every supported language
        return Text(text);
      }),
    ));
    return (lang, text);
  }

  testWidgets('the app follows the phone language (regression: it always showed English)', (tester) async {
    expect((await probe(tester, const Locale('ko', 'KR'))), ('ko', '갤러리에서 선택'));
    expect((await probe(tester, const Locale('ja', 'JP'))).$1, 'ja');
    expect((await probe(tester, const Locale('es', 'ES'))).$1, 'es');
    expect((await probe(tester, const Locale('en', 'US'))), ('en', 'Gallery'));
  });

  testWidgets('unsupported languages fall back to English', (tester) async {
    expect((await probe(tester, const Locale('fr', 'FR'))), ('en', 'Gallery'));
  });

  test('PDF-shrink strings exist in every language and the size line fills in', () {
    for (final lang in supportedLangs) {
      final t = S(lang);
      for (final k in ['shrinkPdf', 'shrinkPdfSub', 'shrinking', 'reducedFromTo', 'noGain']) {
        expect(t(k), isNot(k), reason: '$lang missing $k');
      }
      final line = t('reducedFromTo', {'a': '8.2 MB', 'b': '1.4 MB', 'p': 83});
      expect(line, allOf(contains('8.2 MB'), contains('1.4 MB'), contains('83')), reason: lang);
      expect(line, isNot(contains('{')), reason: '$lang left a placeholder unfilled');
    }
  });
}
