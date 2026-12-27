import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'word_test_sheet.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/write_whole_file.dart';

/// 단어 시험지를 A4 PDF로 그린다(2026-12-09, 사용자 요청).
///
/// 무엇을 넣을지는 `word_test_sheet.dart`가 정하고, 여기는 그리기만 한다.

/// 시험지에 쓰는 글꼴.
///
/// 앱 글꼴(IBM Plex Sans KR)은 한글·영어만 있고 일본어 가나·한자와 악센트
/// 붙은 라틴 문자가 없다. 그런 글자가 있을 때만 Noto 글꼴을 내려받아
/// [fallback]에 넣는다.
class WordTestFonts {
  const WordTestFonts({
    required this.regular,
    required this.bold,
    this.fallback = const [],
  });

  final pw.Font regular;
  final pw.Font bold;
  final List<pw.Font> fallback;
}

/// 내려받을 글꼴을 받지 못했을 때. 화면이 인터넷 연결을 확인하라고 알린다.
class WordTestFontException implements Exception {
  const WordTestFontException(this.font);
  final WordTestExtraFont font;

  /// 사용자에게 보일 말.
  String get message {
    final what = switch (font) {
      WordTestExtraFont.japanese => '일본어',
      WordTestExtraFont.chinese => '중국어',
      WordTestExtraFont.latin => '글자',
    };
    return '$what 글꼴을 받지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.';
  }

  @override
  String toString() => 'WordTestFontException($font)';
}

const _plexRegular = 'assets/fonts/IBMPlexSansKR/IBMPlexSansKR-Regular.ttf';
const _plexBold = 'assets/fonts/IBMPlexSansKR/IBMPlexSansKR-Bold.ttf';

/// [texts]를 그릴 글꼴을 준비한다. 앱 글꼴에 없는 글자가 있으면 그 글꼴을
/// 내려받는다(한 번 받으면 기기에 남겨 두고 다시 받지 않는다).
Future<WordTestFonts> loadWordTestFonts(
  Iterable<String> texts, {
  required String language,
}) async {
  final regularData = await rootBundle.load(_plexRegular);
  final boldData = await rootBundle.load(_plexBold);
  final glyphs = TtfParser(regularData).charToGlyphIndexMap.keys.toSet();
  final extras =
      wordTestExtraFonts(texts, hasGlyph: glyphs.contains, language: language);
  final fallback = <pw.Font>[];
  // 순서를 고정한다: 언어 글꼴이 먼저, 라틴은 뒤.
  for (final extra in WordTestExtraFont.values) {
    if (!extras.contains(extra)) continue;
    fallback.add(await loadExtraFont(extra));
  }
  return WordTestFonts(
    regular: pw.TtfFont(regularData),
    bold: pw.TtfFont(boldData),
    fallback: fallback,
  );
}

/// 앱 글꼴에 없는 글자를 그릴 글꼴을 받는다. 시험지와 자막 넣은 영상이 쓴다.
/// 받지 못하면 [WordTestFontException]을 던진다.
Future<pw.TtfFont> loadExtraFont(
  WordTestExtraFont extra, {
  bool semiBold = false,
}) async {
  await _WordTestFontCache.install();
  final font = await switch ((extra, semiBold)) {
    (WordTestExtraFont.japanese, false) => PdfGoogleFonts.notoSansJPRegular(),
    (WordTestExtraFont.japanese, true) => PdfGoogleFonts.notoSansJPSemiBold(),
    (WordTestExtraFont.chinese, false) => PdfGoogleFonts.notoSansSCRegular(),
    (WordTestExtraFont.chinese, true) => PdfGoogleFonts.notoSansSCSemiBold(),
    (WordTestExtraFont.latin, false) => PdfGoogleFonts.notoSansRegular(),
    (WordTestExtraFont.latin, true) => PdfGoogleFonts.notoSansSemiBold(),
  };
  // printing은 받지 못하면 말없이 Helvetica를 돌려준다. 그대로 그리면
  // 글자가 빈 네모로 나와서, 만들지 않고 알린다.
  if (font is! pw.TtfFont) throw WordTestFontException(extra);
  return font;
}

/// 내려받은 글꼴을 앱 지원 폴더에 두는 캐시.
///
/// printing의 기본 캐시는 메모리라 앱을 다시 켜면 몇 MB짜리 글꼴을 또 받는다.
/// [PdfGoogleFonts]는 캐시를 받는 자리가 없어 기본 캐시를 이것으로 바꾼다
/// (printing은 시험지와 자막 넣은 영상에서만 쓴다).
class _WordTestFontCache extends PdfBaseCache {
  _WordTestFontCache(this.dir);

  final Directory dir;

  static Future<void> install() async {
    if (PdfBaseCache.defaultCache is _WordTestFontCache) return;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/pdf_fonts');
    if (!await dir.exists()) await dir.create(recursive: true);
    PdfBaseCache.defaultCache = _WordTestFontCache(dir);
  }

  File _file(String key) => File(
      '${dir.path}/${key.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_')}.ttf');

  @override
  Future<void> add(String key, Uint8List bytes) async {
    try {
      await writeWholeFile(
          _file(key), (part) => part.writeAsBytes(bytes, flush: true));
    } catch (e) {
      // 글꼴은 이미 받았다. 던지면 printing이 못 받은 것으로 보고, 화면이 인터넷을
      // 확인하라고 한다('마3', 12-26 - 까닭은 꽉 찬 폰이었다).
      AppLogger.w('[WordTest] 글꼴을 적어 두지 못했어요: $e');
    }
  }

  @override
  Future<Uint8List?> get(String key) async {
    final file = _file(key);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<bool> contains(String key) => _file(key).exists();

  @override
  Future<void> remove(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

const _ink = PdfColor.fromInt(0xFF1F2328);
const _muted = PdfColor.fromInt(0xFF6E7781);
const _rule = PdfColor.fromInt(0xFFB8BEC6);

/// 시험지 PDF를 만든다. 문제 페이지 뒤에 [includeAnswerKey]면 정답 페이지를
/// 붙인다.
Future<Uint8List> buildWordTestPdf({
  required List<WordTestQuestion> questions,
  required String language,
  required DateTime now,
  required WordTestFonts fonts,
  bool includeAnswerKey = true,
}) {
  final theme = pw.ThemeData.withFont(
    base: fonts.regular,
    bold: fonts.bold,
    fontFallback: fonts.fallback,
  );
  final doc = pw.Document(
    theme: theme,
    title: wordTestTitle(language),
    creator: 'Parrokit',
  );
  final questionPages = paginateWordTest(questions, wordTestQuestionsPerPage);
  final answerPages = includeAnswerKey
      ? paginateWordTest(questions, wordTestAnswersPerPage)
      : <List<WordTestQuestion>>[];
  final total = questionPages.length + answerPages.length;
  var pageNumber = 0;

  for (final page in questionPages) {
    pageNumber++;
    final current = pageNumber;
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _header(
            title: wordTestTitle(language),
            subtitle: wordTestSubtitle(questions),
            date: wordTestDateText(now),
            scoreTotal: questions.length,
          ),
          pw.SizedBox(height: 10),
          pw.Expanded(
            child: _columns(page, wordTestRowsPerColumn, _questionRow),
          ),
          _footer(current, total),
        ],
      ),
    ));
  }

  for (final page in answerPages) {
    pageNumber++;
    final current = pageNumber;
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _answerHeader(wordTestTitle(language), wordTestDateText(now)),
          pw.SizedBox(height: 10),
          pw.Expanded(
            child: _columns(page, wordTestAnswerRowsPerColumn, _answerRow),
          ),
          _footer(current, total),
        ],
      ),
    ));
  }

  return doc.save();
}

pw.Widget _header({
  required String title,
  required String subtitle,
  required String date,
  required int scoreTotal,
}) {
  pw.Widget blank(double width) => pw.Container(
        width: width,
        height: 16,
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 0.7)),
        ),
      );
  const label = pw.TextStyle(fontSize: 10, color: _ink);
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink)),
          pw.Spacer(),
          pw.Text(date, style: const pw.TextStyle(fontSize: 10, color: _muted)),
        ],
      ),
      pw.SizedBox(height: 4),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Text(subtitle,
                style: const pw.TextStyle(fontSize: 10, color: _muted)),
          ),
          pw.Text('이름 ', style: label),
          blank(110),
          pw.SizedBox(width: 16),
          pw.Text('점수 ', style: label),
          blank(40),
          pw.Text(' / $scoreTotal', style: label),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Container(height: 1.2, color: _ink),
    ],
  );
}

pw.Widget _answerHeader(String title, String date) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text('정답',
                style: pw.TextStyle(
                    fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink)),
            pw.SizedBox(width: 10),
            pw.Text(title,
                style: const pw.TextStyle(fontSize: 11, color: _muted)),
            pw.Spacer(),
            pw.Text(date,
                style: const pw.TextStyle(fontSize: 10, color: _muted)),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Container(height: 1.2, color: _ink),
      ],
    );

/// 두 단. 문제가 적어도 칸 수는 그대로 두어 줄 간격이 페이지마다 같다.
pw.Widget _columns(
  List<WordTestQuestion> page,
  int rowsPerColumn,
  pw.Widget Function(WordTestQuestion) row,
) {
  final (left, right) = splitWordTestColumns(page, rowsPerColumn);
  pw.Widget column(List<WordTestQuestion> items) => pw.Column(
        children: [
          for (var i = 0; i < rowsPerColumn; i++)
            pw.Expanded(
              child: i < items.length ? row(items[i]) : pw.SizedBox(),
            ),
        ],
      );
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Expanded(child: column(left)),
      pw.SizedBox(width: 20),
      pw.Expanded(child: column(right)),
    ],
  );
}

pw.Widget _number(int number) => pw.SizedBox(
      width: 22,
      child: pw.Text('$number.',
          style: const pw.TextStyle(fontSize: 9, color: _muted)),
    );

/// 글의 폭을 한글 글자 수로 어림한 것. 영문·부호는 반쯤, 빈칸은 더 좁다.
double _widthInLetters(String text) => text.runes.fold(
    0, (sum, rune) => sum + (rune == 0x20 ? 0.3 : (rune < 0x1100 ? 0.6 : 1)));

/// 뜻 한 칸. 두 줄에 안 들어가면 글자를 줄이고, 그래도 넘치면 세 줄로 적는다.
/// [lettersInTwoLines]는 [size]로 두 줄에 들어가는 한글 글자 수다.
///
/// 전에는 두 줄을 넘는 뜻이 '…'도 없이 끊겨, 뜻을 여러 개 적은 단어는 정답지에
/// 뒤의 뜻이 없었다(손님 눈 목록 27 '오2', 12-26).
pw.Widget _meaningText(
  String meaning, {
  required double size,
  required double middleSize,
  required double smallSize,
  required double lettersInTwoLines,
}) {
  final letters = _widthInLetters(meaning);
  final fits = letters <= lettersInTwoLines;
  final fitsMiddle = letters <= lettersInTwoLines * size / middleSize;
  return pw.Text(meaning,
      maxLines: fits || fitsMiddle ? 2 : 3,
      style: pw.TextStyle(
          fontSize: fits
              ? size
              : fitsMiddle
                  ? middleSize
                  : smallSize,
          lineSpacing: fits || fitsMiddle ? 0 : -0.7,
          color: _ink));
}

pw.Widget _questionRow(WordTestQuestion q) => pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        _number(q.number),
        // 뜻은 길어서 칸을 넓게, 단어는 짧아서 답 칸을 넓게 준다.
        pw.SizedBox(
          width: q.asksMeaning ? 86 : 128,
          child: q.asksMeaning
              ? pw.Text(q.prompt,
                  maxLines: 2,
                  style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: _ink))
              : _meaningText(q.prompt,
                  size: 10.5,
                  middleSize: 9,
                  smallSize: 7.6,
                  lettersInTwoLines: 22),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: pw.Container(
            height: 20,
            decoration: const pw.BoxDecoration(
              border:
                  pw.Border(bottom: pw.BorderSide(color: _rule, width: 0.7)),
            ),
          ),
        ),
      ],
    );

pw.Widget _answerRow(WordTestQuestion q) => pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        _number(q.number),
        pw.SizedBox(
          width: 84,
          child: pw.Text(q.word,
              maxLines: 2,
              style: pw.TextStyle(
                  fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink)),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: _meaningText(q.meaning,
              size: 9.5,
              middleSize: 8.2,
              smallSize: 6.8,
              lettersInTwoLines: 27),
        ),
      ],
    );

pw.Widget _footer(int page, int total) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Row(
        children: [
          pw.Text('Parrokit',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
          pw.Spacer(),
          pw.Text('$page / $total',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ],
      ),
    );
