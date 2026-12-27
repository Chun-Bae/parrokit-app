// 단어 시험지(2026-12-09, 사용자 요청: 모은 단어로 A4 시험지를 만들어 출력).
//
// 단어 거르기(여러 조건을 함께), 고르기·섞기, 페이지 나누기, 더 받을 글꼴
// 정하기, 실제 PDF 페이지 수를 묶는다.
//
// 실행: flutter test test/core/content/word_test_sheet_test.dart
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/content/word_test_pdf.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

final now = DateTime(2026, 12, 9, 15);

MyWord word(
  String id, {
  String language = '영어',
  String meaning = '뜻',
  String source = '',
  DateTime? addedAt,
}) =>
    MyWord(
      id: id,
      language: language,
      word: id,
      meaning: meaning,
      sourceSentenceId: source,
      example: source.isEmpty ? '' : 'example',
      addedAt: addedAt ?? DateTime(2026, 11, 1),
    );

List<String> ids(Iterable<MyWord> words) => [for (final w in words) w.id];

void main() {
  group('거르기', () {
    final words = [
      word('new'), // 기록 없음 = 오늘 복습할 새 단어
      word('later', source: 's1'),
      word('missed', source: 's2', addedAt: DateTime(2026, 12, 7)),
      word('solid'),
      word('ja', language: '일본어'),
      word('blank', meaning: '  '),
    ];
    final reviews = {
      'later': WordReview(step: 1, dueAt: DateTime(2026, 12, 12)),
      'missed':
          WordReview(step: 0, dueAt: DateTime(2026, 12, 9), againCount: 2),
      'solid': WordReview(step: 5, dueAt: DateTime(2026, 12, 30)),
    };

    WordTestPool pool(Set<WordTestFilter> filters) => wordTestPool(
        words, reviews, WordTestOptions(language: '영어', filters: filters), now);

    test('조건 없이: 그 언어의 뜻 있는 단어 모두, 뜻 없는 것은 세어서 뺀다', () {
      final p = pool({});
      expect(ids(p.words), ['new', 'later', 'missed', 'solid']);
      expect(p.withoutMeaning, 1);
    });

    test('조건 하나씩', () {
      expect(ids(pool({WordTestFilter.due}).words), ['new', 'missed']);
      expect(ids(pool({WordTestFilter.missed}).words), ['missed']);
      expect(ids(pool({WordTestFilter.learning}).words),
          ['new', 'later', 'missed']);
      expect(ids(pool({WordTestFilter.recent}).words), ['missed']);
      expect(
          ids(pool({WordTestFilter.fromSentence}).words), ['later', 'missed']);
      expect(ids(pool({WordTestFilter.manual}).words), ['new', 'solid']);
    });

    test('여러 조건은 모두 맞는 단어만 남긴다', () {
      expect(ids(pool({WordTestFilter.due, WordTestFilter.fromSentence}).words),
          ['missed']);
      expect(ids(pool({WordTestFilter.due, WordTestFilter.manual}).words),
          ['new']);
      expect(ids(pool({WordTestFilter.learning, WordTestFilter.missed}).words),
          ['missed']);
    });

    test('최근 7일: 오늘부터 6일 전 0시까지', () {
      final edge = [
        word('in', addedAt: DateTime(2026, 12, 3)),
        word('out', addedAt: DateTime(2026, 12, 2, 23, 59)),
      ];
      final p = wordTestPool(
          edge,
          const {},
          const WordTestOptions(
              language: '영어', filters: {WordTestFilter.recent}),
          now);
      expect(ids(p.words), ['in']);
    });

    test('함께 고를 수 없는 조건은 켤 때 다른 쪽을 끈다', () {
      var selected = toggleWordTestFilter({}, WordTestFilter.due);
      selected = toggleWordTestFilter(selected, WordTestFilter.fromSentence);
      expect(selected, {WordTestFilter.due, WordTestFilter.fromSentence});
      selected = toggleWordTestFilter(selected, WordTestFilter.manual);
      expect(selected, {WordTestFilter.due, WordTestFilter.manual});
      selected = toggleWordTestFilter(selected, WordTestFilter.due);
      expect(selected, {WordTestFilter.manual});
    });
  });

  group('문제 만들기', () {
    final words = [
      for (var i = 0; i < 30; i++)
        word('w$i', meaning: '뜻$i', addedAt: DateTime(2026, 11, 1 + i)),
    ];
    final pool = WordTestPool(words: words, withoutMeaning: 0);

    test('문제 수만큼, 번호는 1부터, 같은 단어는 두 번 나오지 않는다', () {
      final qs = buildWordTestQuestions(
          pool, const {}, const WordTestOptions(language: '영어', count: 20),
          random: Random(1));
      expect(qs.length, 20);
      expect([for (final q in qs) q.number], List.generate(20, (i) => i + 1));
      expect({for (final q in qs) q.word}.length, 20);
      expect(qs.every((q) => q.asksMeaning), isTrue);
      expect(qs.first.answer, '뜻${qs.first.word.substring(1)}');
    });

    test('모두를 고르거나 단어가 모자라면 있는 만큼', () {
      for (final count in [null, 50]) {
        final qs = buildWordTestQuestions(
            pool, const {}, WordTestOptions(language: '영어', count: count),
            random: Random(1));
        expect(qs.length, 30);
      }
    });

    test('뜻 보고 단어 쓰기는 뜻이 문제, 단어가 답', () {
      final qs = buildWordTestQuestions(
          pool,
          const {},
          const WordTestOptions(
              language: '영어',
              count: 5,
              direction: WordTestDirection.meaningToWord),
          random: Random(1));
      expect(qs.every((q) => !q.asksMeaning), isTrue);
      expect(qs.every((q) => q.prompt.startsWith('뜻')), isTrue);
      expect(qs.every((q) => q.answer.startsWith('w')), isTrue);
    });

    test('섞기는 반반(홀수면 뜻 쓰기가 하나 더)', () {
      for (final count in [10, 7]) {
        final qs = buildWordTestQuestions(
            pool,
            const {},
            WordTestOptions(
                language: '영어',
                count: count,
                direction: WordTestDirection.mixed),
            random: Random(3));
        expect(qs.where((q) => q.asksMeaning).length, (count + 1) ~/ 2);
      }
    });

    test('최근에 넣은 순은 최근 단어를 고르고, 내는 순서는 섞는다', () {
      final qs = buildWordTestQuestions(
          pool,
          const {},
          const WordTestOptions(
              language: '영어', count: 5, order: WordTestOrder.recent),
          random: Random(2));
      expect({for (final q in qs) q.word}, {'w29', 'w28', 'w27', 'w26', 'w25'});
    });

    test('많이 틀린 순은 틀린 횟수가 많은 단어부터 고른다', () {
      final reviews = {
        'w3': const WordReview(againCount: 5),
        'w10': const WordReview(againCount: 2),
        'w20': const WordReview(againCount: 9),
      };
      final qs = buildWordTestQuestions(
          pool,
          reviews,
          const WordTestOptions(
              language: '영어', count: 3, order: WordTestOrder.mostMissed),
          random: Random(4));
      expect({for (final q in qs) q.word}, {'w3', 'w10', 'w20'});
    });

    test('뜻은 한 줄로 잇고 길면 자른다', () {
      expect(wordTestMeaningText('먹다\n 식사하다 '), '먹다 / 식사하다');
      final long = wordTestMeaningText('가' * 60);
      expect(long.runes.length, 40);
      expect(long.endsWith('…'), isTrue);
    });

    // 맞게 적은 뜻이 정답지에 없으면 채점할 수 없다(손님 눈 목록 27 '오2').
    test('정답지에는 뜻을 더 길게 적는다', () {
      const meaning = '1. 떠나다 2. 출발하다 3. (직장을) 그만두다 4. (뒤에) 남기다 5. 맡기다';
      final words = WordTestPool(
          words: [word('leave', meaning: meaning)], withoutMeaning: 0);
      WordTestQuestion asked(WordTestDirection direction) =>
          buildWordTestQuestions(words, const {},
                  WordTestOptions(language: '영어', direction: direction))
              .single;
      expect(meaning.runes.length, greaterThan(40));
      expect(asked(WordTestDirection.wordToMeaning).meaning, meaning);
      expect(asked(WordTestDirection.meaningToWord).prompt, endsWith('…'));
    });
  });

  group('페이지 나누기', () {
    test('한 장에 40문제, 남은 것은 다음 장', () {
      final pages = paginateWordTest(List.generate(85, (i) => i), 40);
      expect([for (final p in pages) p.length], [40, 40, 5]);
      expect(paginateWordTest(<int>[], 40), isEmpty);
    });

    test('두 단: 왼쪽부터 위에서 아래로 채운다', () {
      final (left, right) =
          splitWordTestColumns(List.generate(25, (i) => i + 1), 20);
      expect(left.first, 1);
      expect(left.last, 20);
      expect(right, [21, 22, 23, 24, 25]);
      final (few, none) = splitWordTestColumns([1, 2, 3], 20);
      expect(few, [1, 2, 3]);
      expect(none, isEmpty);
    });
  });

  group('글꼴', () {
    final plex = File('assets/fonts/IBMPlexSansKR/IBMPlexSansKR-Regular.ttf');
    final glyphs = TtfParser(ByteData.sublistView(plex.readAsBytesSync()))
        .charToGlyphIndexMap
        .keys
        .toSet();

    test('한글·영어는 앱 글꼴로 되고, 일본어·중국어·악센트는 더 받는다', () {
      Set<WordTestExtraFont> need(List<String> texts, String language) =>
          wordTestExtraFonts(texts,
              hasGlyph: glyphs.contains, language: language);
      expect(need(['apple', '사과, 먹다 (명사) ~을/를!'], '영어'), isEmpty);
      expect(need(['食べる', '먹다'], '일본어'), {WordTestExtraFont.japanese});
      expect(need(['ひらがな'], '일본어'), {WordTestExtraFont.japanese});
      expect(need(['学习', '공부하다'], '중국어'), {WordTestExtraFont.chinese});
      expect(need(['café'], '영어'), {WordTestExtraFont.latin});
    });

    test('실제 PDF: 문제 41개면 시험지 2장 + 정답 1장', () async {
      final fonts = WordTestFonts(
        regular: pw.TtfFont(ByteData.sublistView(plex.readAsBytesSync())),
        bold: pw.TtfFont(ByteData.sublistView(
            File('assets/fonts/IBMPlexSansKR/IBMPlexSansKR-Bold.ttf')
                .readAsBytesSync())),
      );
      final words = [
        for (var i = 0; i < 41; i++)
          word('word$i', meaning: '아주 긴 뜻을 가진 단어 $i번, 두 줄까지 들어간다'),
      ];
      final qs = buildWordTestQuestions(
          WordTestPool(words: words, withoutMeaning: 0),
          const {},
          const WordTestOptions(
              language: '영어', count: null, direction: WordTestDirection.mixed),
          random: Random(5));
      Future<int> pages(bool answerKey) async {
        final bytes = await buildWordTestPdf(
          questions: qs,
          language: '영어',
          now: now,
          fonts: fonts,
          includeAnswerKey: answerKey,
        );
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        return RegExp(r'/Type\s*/Page(?![a-zA-Z])')
            .allMatches(String.fromCharCodes(bytes))
            .length;
      }

      expect(await pages(true), 3);
      expect(await pages(false), 2);
    });
  });

  test('제목·안내·파일 이름', () {
    expect(wordTestTitle('일본어'), '일본어 단어 시험');
    const q = WordTestQuestion(
        number: 1, prompt: 'a', answer: 'b', asksMeaning: true);
    const r = WordTestQuestion(
        number: 2, prompt: 'b', answer: 'a', asksMeaning: false);
    expect(wordTestSubtitle([q, q]), '단어를 보고 뜻을 쓰세요 · 2문제');
    expect(wordTestSubtitle([r]), '뜻을 보고 단어를 쓰세요 · 1문제');
    expect(wordTestSubtitle([q, r]), '단어는 뜻을, 뜻은 단어를 쓰세요 · 2문제');
    expect(wordTestDateText(now), '2026. 12. 9.');
    expect(wordTestFileName('영어', now), startsWith('Parrokit_단어시험_영어_'));
    expect(wordTestFileName('영어', now), endsWith('.pdf'));
  });
}
