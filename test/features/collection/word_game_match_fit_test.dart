// 짝 맞추기 카드: 긴 알파벳 낱말이 낱말 가운데서 줄이 바뀌지 않는다(2026-12-11).
//
// 작은 폰으로 화면을 그림으로 떠 보니 `suggestio/n`, `schedul/e`처럼 낱말이
// 잘려 두 줄이 됐다. 카드 폭에 들어가도록 글자를 줄인다.
//
// 테스트 글꼴은 글자 하나의 폭이 글자 크기와 같다(16이면 16). 실제 글꼴보다
// 넓어서, 여기서는 일곱 글자 낱말로도 같은 일이 난다.
//
// 실행: flutter test test/features/collection/word_game_match_fit_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';

const _texts = ['nervous', 'trend', 'huge', 'word', 'does', 'give up'];
const _meanings = ['긴장한', '경향', '거대한', '단어', '하다', '잘 부러지는, 깨지기 쉬운 것'];

void main() {
  group('글자 크기에 곱할 배율', () {
    // 테스트 글꼴: 16 크기의 열 글자 낱말은 폭 160이다.
    const style = TextStyle(fontSize: 16);

    test('한 줄에 들어가면 그대로 둔다', () {
      expect(wordMatchCardFontScale('suggestion', style, 160), 1);
      expect(wordMatchCardFontScale('suggestion', style, 300), 1);
      expect(wordMatchCardFontScale('', style, 10), 1);
      expect(wordMatchCardFontScale('   ', style, 10), 1);
    });

    test('넘치면 그 낱말이 한 줄에 들어갈 만큼 줄인다', () {
      final scale = wordMatchCardFontScale('suggestion', style, 120);
      expect(scale, lessThan(1));
      expect(scale, greaterThan(wordMatchCardMinFontScale));
      expect(160 * scale, lessThan(120),
          reason: '줄인 낱말이 폭 안이다(딱 맞추지 않고 조금 남긴다)');
      expect(160 * scale, greaterThan(110), reason: '필요한 것보다 훨씬 작게 줄이지 않는다');
    });

    test('여러 낱말이면 가장 긴 낱말만 본다(띄어쓰기에서는 줄이 바뀌어도 된다)', () {
      expect(wordMatchCardFontScale('give up', style, 70), 1,
          reason: 'give(64)와 up(32)는 각각 들어간다');
      expect(wordMatchCardFontScale('run out  of', style, 40), lessThan(1),
          reason: 'run(48)이 안 들어간다');
      expect(wordMatchCardFontScale('a suggestion', style, 120),
          wordMatchCardFontScale('suggestion', style, 120));
    });

    test('한글·한자·가나만으로 된 낱말은 줄이지 않는다', () {
      expect(wordMatchCardFontScale('깨지기쉬운것들이많다', style, 60), 1);
      expect(wordMatchCardFontScale('気をつけてください', style, 60), 1);
      expect(wordMatchCardFontScale('银行卡号码是多少', style, 60), 1);
      expect(wordMatchCardFontScale('잘 부러지는, 깨지기 쉬운', style, 30), 1);
      // 알파벳이 섞인 낱말은 본다.
      expect(wordMatchCardFontScale('café', style, 40), lessThan(1));
      expect(wordMatchCardFontScale('T셔츠를', style, 40), lessThan(1));
    });

    test('아무리 길어도 정해 둔 것보다 작게는 줄이지 않는다', () {
      expect(wordMatchCardFontScale('internationalization', style, 60),
          wordMatchCardMinFontScale);
      expect(wordMatchCardMinFontScale, inInclusiveRange(0.6, 0.8),
          reason: '더 작으면 읽기 어렵다');
    });

    test('기기에서 글자를 키웠으면 키운 폭으로 잰다', () {
      expect(
          wordMatchCardFontScale('nervous', style, 120,
              textScaler: const TextScaler.linear(1)),
          1,
          reason: '112는 들어간다');
      expect(
          wordMatchCardFontScale('nervous', style, 120,
              textScaler: const TextScaler.linear(1.3)),
          lessThan(1),
          reason: '1.3배면 145.6이라 안 들어간다');
    });
  });

  // 한글 뜻은 그대로 두면 글자 사이 어디서나 줄이 바뀌어 낱말이 갈라진다
  // ('잘 부러지/는, 깨지기/쉬운'). 띄어쓰기에서만 줄을 바꾼다.
  group('띄어쓰기에서만 줄 바꾸기', () {
    // 테스트 글꼴: 16 크기에서 글자 하나의 폭이 16이다(빈칸도).
    const style = TextStyle(fontSize: 16, height: 1.25);

    test('낱말을 들어가는 만큼씩 한 줄에 담는다', () {
      expect(wordMatchCardWrapped('가 나다라마바 사', style, 100), '가\n나다라마바\n사');
      expect(wordMatchCardWrapped('가나 다라 마바사', style, 100), '가나 다라\n마바사');
      expect(wordMatchCardWrapped('잘 부러지는, 깨지기 쉬운', style, 120),
          '잘 부러지는,\n깨지기 쉬운');
      expect(wordMatchCardWrapped('run out of', style, 60), 'run\nout\nof');
      // 빈칸이 여럿이어도 낱말로 나눈다. 글자 자리는 그대로 둔다(줄바꿈은 빈칸
      // 하나의 자리에 들어간다).
      final spaced = wordMatchCardWrapped(' 가나   다라마 ', style, 60);
      expect(
          [for (final line in spaced.split('\n')) line.trim()], ['가나', '다라마']);
      expect(spaced.replaceAll('\n', ' '), ' 가나   다라마 ');
    });

    test('줄 길이를 고르게 나눈다(끝 줄에 낱말 하나만 남기지 않는다)', () {
      // 폭 200이면 앞줄에 세 낱말(176)이 들어가 '차'만 남는다.
      expect(
          wordMatchCardWrapped('가나다 라마바 사아자 차', style, 200), '가나다 라마바\n사아자 차');
    });

    test('나눌 것이 없으면 받은 글 그대로다', () {
      expect(wordMatchCardWrapped('긴장한', style, 30), '긴장한', reason: '낱말이 하나다');
      expect(wordMatchCardWrapped('가나 다라', style, 100), '가나 다라',
          reason: '한 줄에 다 들어간다');
      expect(wordMatchCardWrapped('', style, 100), '');
    });

    test('나눌 수 없으면 받은 글 그대로다(글자 사이에서 나뉘게 둔다)', () {
      expect(wordMatchCardWrapped('가 나다라마바사아자 차', style, 100), '가 나다라마바사아자 차',
          reason: '낱말 하나가 카드보다 넓다');
      expect(wordMatchCardWrapped('가 나 다 라 마', style, 20), '가 나 다 라 마',
          reason: '다섯 줄이 된다');
      expect(wordMatchCardWrapped('가 나 다 라', style, 20), '가\n나\n다\n라',
          reason: '네 줄까지는 나눈다');
      expect(wordMatchCardMaxLines, 4);
    });

    test('나누면 카드보다 높아질 때는 그대로 둔다', () {
      // 세 줄이면 60(줄 하나 20)이다.
      expect(wordMatchCardWrapped('가 나다라마바 사', style, 100, maxHeight: 60),
          '가\n나다라마바\n사');
      expect(wordMatchCardWrapped('가 나다라마바 사', style, 100, maxHeight: 59),
          '가 나다라마바 사');
    });

    test('딱 맞는 줄은 넘치는 것으로 본다(그리다 다시 줄이 바뀌지 않게)', () {
      // '가나 다라'는 폭 80이다.
      expect(wordMatchCardWrapped('가나 다라 마바', style, 80), '가나\n다라\n마바');
      expect(wordMatchCardWrapped('가나 다라 마바', style, 84), '가나 다라\n마바');
    });

    test('기기에서 글자를 키웠으면 키운 폭으로 잰다', () {
      expect(
          wordMatchCardWrapped('가나 다라 마', style, 84,
              textScaler: const TextScaler.linear(1.5)),
          '가나\n다라\n마');
    });
  });

  group('글자 사이에서 나뉘는 글의 줄 길이 고르기', () {
    // 테스트 글꼴은 모든 글자의 폭이 글자 크기와 같다(16).
    const style = TextStyle(fontSize: 16, height: 1.25);

    test('끝 줄에 글자 하나만 남기지 않는다', () {
      // 그대로 두면 다섯 글자씩 차고 `お願いしま/す`가 된다.
      expect(wordMatchCardEvenLines('お願いします', style, 90), 'お願い\nします');
      expect(
          wordMatchCardEvenLines('我们一起去图书馆学习吧', style, 90), '我们一起\n去图书馆\n学习吧');
      expect(wordMatchCardEvenLines('어쩔수없다니까요', style, 100), '어쩔수없\n다니까요');
      // 알파벳 낱말도 가운데서 나뉘면 고르게 나눈다.
      expect(wordMatchCardEvenLines('internationalization', style, 230),
          'internatio\nnalization');
    });

    test('빈칸에서 나뉘면 줄 끝의 빈칸은 뗀다', () {
      // 그대로 그리면 `가나다라 마/바사아`다.
      expect(wordMatchCardEvenLines('가나다라 마바사아', style, 100), '가나다라\n마바사아');
    });

    test('줄 수는 그대로다', () {
      for (final (text, width) in [
        ('お願いします', 90.0),
        ('我们一起去图书馆学习吧', 90.0),
        ('コンビニエンスストアのアルバイト', 70.0),
        ('가나다라마바사아자차카타파하', 60.0),
      ]) {
        int linesOf(String shown) {
          final painter = TextPainter(
            text: TextSpan(text: shown, style: style),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: width);
          final lines = painter.computeLineMetrics().length;
          painter.dispose();
          return lines;
        }

        final even = wordMatchCardEvenLines(text, style, width);
        expect(linesOf(even), linesOf(text), reason: '$text → $even');
        expect(even.replaceAll('\n', ''), text, reason: '글자는 그대로다');
      }
    });

    test('이미 고르거나 한 줄이면 받은 글 그대로다', () {
      expect(wordMatchCardEvenLines('コンビニエンスストア', style, 90), 'コンビニエンスストア',
          reason: '다섯 글자씩 두 줄');
      expect(wordMatchCardEvenLines('大丈夫', style, 90), '大丈夫');
      expect(wordMatchCardEvenLines('', style, 90), '');
      expect(wordMatchCardEvenLines('긴장한', style, 30), '긴장한',
          reason: '한 글자씩 세 줄 - 더 고를 것이 없다');
    });

    test('작은 가나와 긴소리표가 줄을 열지 않게 나눈다', () {
      // 그대로 그리면 `チョコレ/ート`, `コーヒ/ー`다(그리는 쪽은 막지 않는다).
      expect(wordMatchCardEvenLines('チョコレート', style, 70), 'チョコ\nレート');
      expect(wordMatchCardEvenLines('コーヒー', style, 50), 'コー\nヒー');
      // 반으로 나누면 `いっし/ょに`라 작은 가나가 줄을 연다. 그러지 않는 폭을
      // 찾으면 그대로 그린 것(`いっしょ/に`)과 같아, 받은 글 그대로다.
      expect(wordMatchCardEvenLines('いっしょに', style, 70), 'いっしょに');
      // 카드 폭이 글자 넷에 딱 맞을 때도 같다(넓혀 볼 폭이 없다).
      expect(wordMatchCardEvenLines('いっしょに', style, 64), 'いっしょに');
      // 긴소리표도 줄을 열지 않는다: 반으로 나누면 `メニュ/ー表`다.
      expect(wordMatchCardEvenLines('メニュー表', style, 70), 'メニュー表');
      // 가장 좁은 폭(`コンピュ/ーター`)도 그대로 그린 것(`コンピュータ/ー`)도
      // 긴소리표가 줄을 연다. 그 사이의 폭에서 찾는다.
      expect(wordMatchCardEvenLines('コンピューター', style, 100), 'コンピュー\nター');
      // 세 글자씩 나누면 `しゅっ/ぱつし/んこう`가 고르고 줄을 여는 것도 없다.
      for (final (text, width) in [
        ('しゅっぱつしんこう', 90.0),
        ('チョコレートケーキ', 70.0),
        ('ニューヨークシティ', 60.0),
        ('きょうはいっしょに', 55.0),
      ]) {
        final even = wordMatchCardEvenLines(text, style, width);
        final natural = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        final naturalOpens = [
          for (final line in natural.computeLineMetrics().skip(1))
            text[natural
                .getPositionForOffset(
                    Offset(0, line.baseline - line.ascent + line.height / 2))
                .offset],
        ];
        natural.dispose();
        final naturalBad =
            naturalOpens.where('ぁぃぅぇぉっゃゅょァィゥェォッャュョー'.contains).length;
        final evenBad = even
            .split('\n')
            .skip(1)
            .where((line) => 'ぁぃぅぇぉっゃゅょァィゥェォッャュョー'.contains(line[0]))
            .length;
        expect(evenBad, lessThanOrEqualTo(naturalBad),
            reason: '$text → $even (그대로 그리면 $naturalOpens)');
      }
    });

    test('정해 둔 줄 수를 넘는 글과 줄바꿈이 든 글은 받은 그대로다', () {
      expect(wordMatchCardEvenLines('가나다라마바사아자차카', style, 40), '가나다라마바사아자차카',
          reason: '두 글자씩 여섯 줄 - 끝이 줄임표로 잘린다');
      expect(wordMatchCardEvenLines('お願いしま\nす', style, 90), 'お願いしま\nす');
      expect(wordMatchCardEvenLines('お願いします\nあ', style, 90), 'お願いします\nあ',
          reason: '줄바꿈이 든 글은 줄을 고를 수 있어도 손대지 않는다');
      // 여덟 글자씩 다섯 줄(끝 줄은 한 글자). 일곱 글자씩으로 좁혀도 다섯 줄이라
      // 고를 수는 있지만, 넷째 줄에서 잘리는 글이라 손대지 않는다.
      expect(wordMatchCardEvenLines('あ' * 33, style, 130), 'あ' * 33);
      expect(
          wordMatchCardEvenLines('お願いします', style, double.infinity), 'お願いします');
    });

    test('기기에서 글자를 키웠으면 키운 폭으로 잰다', () {
      expect(wordMatchCardEvenLines('お願いします', style, 120), 'お願いします',
          reason: '보통 크기에서는 한 줄');
      expect(
          wordMatchCardEvenLines('お願いします', style, 120,
              textScaler: const TextScaler.linear(1.5)),
          'お願い\nします');
    });

    test('카드 글: 띄어쓰기가 없는 긴 낱말만 고르게 나눈다', () {
      expect(wordMatchCardWrapped('お願いします', style, 90), 'お願い\nします');
      expect(
          wordMatchCardWrapped('お願いします', style, 120,
              textScaler: const TextScaler.linear(1.5)),
          'お願い\nします',
          reason: '기기에서 키운 글자 크기로 잰다');
      expect(wordMatchCardWrapped('internationalization', style, 230),
          'internatio\nnalization');
      // 띄어쓰기가 있으면 띄어쓰기에서 나눈다.
      expect(wordMatchCardWrapped('가나 다라 마바사', style, 100), '가나 다라\n마바사');
      // 띄어쓰기가 있는데 그렇게 못 나누는 글(넓은 낱말이 끼었거나 너무 높다)은
      // 그대로 둔다 - 고르게 하면 갈라지는 낱말이 는다.
      expect(
          wordMatchCardWrapped('가 나다라마바사아자차 카', style, 100), '가 나다라마바사아자차 카');
      expect(wordMatchCardWrapped('잘 부러지는, 깨지기 쉬운', style, 75, maxHeight: 60),
          '잘 부러지는, 깨지기 쉬운');
    });
  });

  group('카드에 그렸을 때', () {
    final cards = [
      for (var i = 0; i < 6; i++) ...[
        WordMatchCard(wordId: 'w$i', text: _texts[i], isWord: true),
        WordMatchCard(wordId: 'w$i', text: _meanings[i], isWord: false),
      ],
    ];

    Future<void> pumpAt(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
        ),
      ));
      await tester.pumpAndSettle();
    }

    RenderParagraph paragraphOf(WidgetTester tester, int card) =>
        tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byKey(ValueKey('word-match-card-$card')),
            matching: find.byType(RichText)));

    /// 카드의 글이 몇 줄인지.
    int linesOf(WidgetTester tester, int card) {
      final paragraph = paragraphOf(tester, card);
      final length = paragraph.text.toPlainText().length;
      return paragraph
          .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: length))
          .map((box) => box.top.round())
          .toSet()
          .length;
    }

    double fontSizeOf(WidgetTester tester, int card) =>
        paragraphOf(tester, card).text.style!.fontSize!;

    testWidgets('작은 폰: 긴 낱말 카드가 한 줄이고, 짧은 낱말은 그대로다', (tester) async {
      await pumpAt(tester, const Size(360, 640));
      // 0 nervous(일곱 글자), 2 trend(다섯 글자)
      expect(linesOf(tester, 0), 1, reason: '낱말 가운데서 줄이 바뀌지 않는다');
      expect(fontSizeOf(tester, 0), lessThan(fontSizeOf(tester, 2)),
          reason: '줄여서 넣었다');
      expect(linesOf(tester, 2), 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('작은 폰: 두 낱말은 띄어쓰기에서 줄이 바뀌고 글자는 그대로다', (tester) async {
      await pumpAt(tester, const Size(360, 640));
      // 10 give up, 2 trend
      expect(fontSizeOf(tester, 10), fontSizeOf(tester, 2));
    });

    testWidgets('작은 폰: 한글 뜻은 줄이지 않고 여러 줄로 둔다', (tester) async {
      await pumpAt(tester, const Size(360, 640));
      // 11 긴 뜻, 1 짧은 뜻
      expect(fontSizeOf(tester, 11), fontSizeOf(tester, 1));
      expect(linesOf(tester, 11), greaterThan(1));
    });

    testWidgets('기기에서 글자를 키워 넘치게 되면 그만큼 줄인다', (tester) async {
      // 이 폭에서 nervous는 보통 크기로는 들어가고 1.3배로는 넘친다.
      await pumpAt(tester, const Size(500, 900));
      expect(linesOf(tester, 0), 1);
      expect(fontSizeOf(tester, 0), fontSizeOf(tester, 2), reason: '보통 크기');

      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(linesOf(tester, 0), 1, reason: '키워도 낱말 가운데서 줄이 안 바뀐다');
      expect(fontSizeOf(tester, 0), lessThan(fontSizeOf(tester, 2)));
    });

    testWidgets('한글 뜻은 띄어쓰기에서만 줄이 바뀌고, 화면 읽기에는 원래 글로 읽힌다', (tester) async {
      // 이 폭에서 그대로 두면 '가 나다라마 / 바 사'로 낱말이 갈라진다.
      const meaning = '가 나다라마바 사';
      final cards = [
        const WordMatchCard(wordId: 'a', text: 'trend', isWord: true),
        const WordMatchCard(wordId: 'a', text: meaning, isWord: false),
        for (var i = 0; i < 5; i++) ...[
          WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
          WordMatchCard(wordId: 'w$i', text: '뜻$i', isWord: false),
        ],
      ];
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
        ),
      ));
      await tester.pumpAndSettle();

      final text = tester.widget<Text>(find.descendant(
          of: find.byKey(const ValueKey('word-match-card-1')),
          matching: find.byType(Text)));
      expect(text.data, '가\n나다라마바\n사');
      expect(linesOf(tester, 1), 3, reason: '나눈 줄 그대로 그려진다');
      expect(text.semanticsLabel, meaning);
      // 한 낱말짜리는 그대로다.
      final single = tester.widget<Text>(find.descendant(
          of: find.byKey(const ValueKey('word-match-card-3')),
          matching: find.byType(Text)));
      expect(single.data, '뜻0');
      expect(single.semanticsLabel, isNull);
      expect(tester.takeException(), isNull);
    });

    /// 뜻 카드 하나(자리 1)에 [meaning]을 넣은 판을 띄우고 그 카드의 글을 돌려준다.
    Future<Text> meaningCard(WidgetTester tester, String meaning, Size size,
        {double textScale = 1}) async {
      final cards = [
        const WordMatchCard(wordId: 'a', text: 'trend', isWord: true),
        WordMatchCard(wordId: 'a', text: meaning, isWord: false),
        for (var i = 0; i < 5; i++) ...[
          WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
          WordMatchCard(wordId: 'w$i', text: '뜻$i', isWord: false),
        ],
      ];
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
        ),
      ));
      await tester.pumpAndSettle();
      return tester.widget<Text>(find.descendant(
          of: find.byKey(const ValueKey('word-match-card-1')),
          matching: find.byType(Text)));
    }

    testWidgets('글자를 키운 화면: 키운 폭으로 줄을 나눠, 그리다 다시 줄이 바뀌지 않는다', (tester) async {
      final text = await meaningCard(tester, '가 나다라 마', const Size(375, 667),
          textScale: 1.3);
      expect(text.data, contains('\n'));
      expect(text.data!.replaceAll('\n', ' '), '가 나다라 마');
      expect(linesOf(tester, 1), text.data!.split('\n').length,
          reason: '나눈 줄 수와 그려진 줄 수가 같다');
      expect(tester.takeException(), isNull);
    });

    testWidgets('띄어쓰기에서 나누면 카드보다 높아질 때는 그대로 둔다', (tester) async {
      // 폭 320에서는 네 줄이 되어 카드에 다 안 들어간다.
      const meaning = '가 나다라마 바사아 자';
      final text = await meaningCard(tester, meaning, const Size(320, 568));
      expect(text.data, meaning);
      expect(text.semanticsLabel, isNull);
      // 같은 글이 넓은 카드에서는 나뉜다(위가 헛도는 것이 아니다).
      final wide = await meaningCard(tester, meaning, const Size(390, 844));
      expect(wide.data, contains('\n'));
    });

    testWidgets('긴 알파벳 낱말이 섞인 뜻: 줄인 글자로 재서 띄어쓰기에서 나눈다', (tester) async {
      // 이 폭에서 nervous는 줄여야 들어간다. 줄이기 전 크기로 재면 '낱말이
      // 카드보다 넓다'고 보고 나누지 않아, 뒤의 한글이 가운데서 갈라진다.
      const meaning = 'nervous 가나다라마바';
      final text = await meaningCard(tester, meaning, const Size(360, 640));
      final paragraph = paragraphOf(tester, 1);
      final plain = paragraphOf(tester, 3).text.style!.fontSize!;
      expect(text.style!.fontSize, lessThan(plain), reason: '줄였다');
      expect(text.data, 'nervous\n가나다라마바');
      expect(
          text.data,
          wordMatchCardWrapped(
              meaning, text.style!, paragraph.constraints.maxWidth,
              maxHeight: paragraph.constraints.maxHeight));
      expect(linesOf(tester, 1), 2);
    });

    testWidgets('넓은 화면: 들어가면 글자를 줄이지 않는다', (tester) async {
      await pumpAt(tester, const Size(600, 900));
      expect(linesOf(tester, 0), 1);
      expect(fontSizeOf(tester, 0), fontSizeOf(tester, 2));
    });
  });
  group('카드에 들어가는 줄 수와 카드 높이', () {
    // 테스트 글꼴: 글자 폭 16, 줄 높이 20.
    const style = TextStyle(fontSize: 16, height: 1.25);

    test('글을 다 적는 데 드는 높이: 줄 수 × 줄 높이, 많아도 네 줄', () {
      expect(wordMatchCardTextHeight('긴장한', style, 100), 20);
      expect(wordMatchCardTextHeight('お願いします', style, 90), 40);
      expect(wordMatchCardTextHeight('가 나다라마바 사', style, 100), 60,
          reason: '띄어쓰기에서 나눈 세 줄');
      expect(wordMatchCardTextHeight('가나다라마바사아자차카', style, 40), 80,
          reason: '여섯 줄이 되는 글도 네 줄까지만 센다');
      expect(wordMatchCardTextHeight('', style, 100), 20);
    });

    test('보통 높이에 들어가게 그릴 수 있으면 그렇게 그린 높이다', () {
      // 띄어쓰기를 지키면 세 줄(60), 글자 사이에서 나누면 두 줄(40)이다.
      expect(wordMatchCardTextHeight('가 나다라마바 사', style, 100, usualHeight: 60),
          60);
      expect(
          wordMatchCardTextHeight('가 나다라마바 사', style, 100, usualHeight: 59), 40,
          reason: '낱말을 덜 가르자고 카드를 높이지는 않는다');
      // 어떻게 그려도 넘치는 글은 넘치는 높이 그대로다.
      expect(wordMatchCardTextHeight('가나다라마바사아자차카', style, 40, usualHeight: 30),
          80);
    });

    test('줄인 글자와 키운 글자로 잰다', () {
      // 긴 알파벳 낱말은 글자를 줄여 한 줄에 넣는다 - 줄 높이도 그만큼 낮다.
      final shrunk = wordMatchCardTextHeight('suggestion', style, 120);
      expect(shrunk, lessThan(20));
      // 16 × (120 ÷ 160 × 0.97) × 1.25 = 14.55. 그리는 쪽이 줄 높이를 올림한다.
      expect(shrunk, closeTo(14.55, 0.5));
      expect(
          wordMatchCardTextHeight('お願いします', style, 120,
              textScaler: const TextScaler.linear(1.5)),
          60,
          reason: '키운 글자로는 두 줄이고 줄 높이가 30이다');
    });

    test('온전히 들어가는 줄 수: 반쯤 걸친 줄은 세지 않는다', () {
      const four = '가\n나\n다\n라';
      expect(wordMatchCardLinesThatFit(four, style, 100, 80), 4);
      expect(wordMatchCardLinesThatFit(four, style, 100, 79), 3);
      expect(wordMatchCardLinesThatFit(four, style, 100, 60), 3);
      expect(wordMatchCardLinesThatFit(four, style, 100, 59), 2);
      expect(wordMatchCardLinesThatFit(four, style, 100, 20), 1);
      // 한 줄도 안 들어가는 카드에도 한 줄은 적는다.
      expect(wordMatchCardLinesThatFit(four, style, 100, 5), 1);
      expect(wordMatchCardLinesThatFit(four, style, 100, 0), 1);
      // 높이가 정해지지 않았으면 정해 둔 줄 수다.
      expect(wordMatchCardLinesThatFit(four, style, 100, double.infinity),
          wordMatchCardMaxLines);
      expect(wordMatchCardLinesThatFit('가', style, 100, double.infinity),
          wordMatchCardMaxLines,
          reason: '한 줄짜리 글이어도');
      // 나눗셈의 작은 차이는 봐준다.
      expect(wordMatchCardLinesThatFit(four, style, 100, 79.6), 4);
      expect(wordMatchCardLinesThatFit(four, style, 100, 79.4), 3);
    });

    test('온전히 들어가는 줄 수: 정해 둔 줄 수를 넘지 않고, 키운 글자로 잰다', () {
      const six = '가\n나\n다\n라\n마\n바';
      expect(wordMatchCardLinesThatFit(six, style, 100, 500),
          wordMatchCardMaxLines);
      expect(
          wordMatchCardLinesThatFit('가\n나\n다\n라', style, 100, 80,
              textScaler: const TextScaler.linear(2)),
          2);
      // 글자 사이에서 나뉘는 글도 그려지는 줄대로 센다.
      expect(wordMatchCardLinesThatFit('가나다라마바사아자차', style, 40, 45), 2);
    });
  });

  group('긴 글이 든 판', () {
    /// [texts]를 차례로 단어·뜻 카드로 놓은 판(모자라는 자리는 짧은 글).
    Future<void> pumpBoard(
      WidgetTester tester,
      Size size, {
      String? word,
      String? meaning,
      double textScale = 1,
    }) async {
      final cards = [
        WordMatchCard(wordId: 'a', text: word ?? 'trend', isWord: true),
        WordMatchCard(wordId: 'a', text: meaning ?? '경향', isWord: false),
        for (var i = 0; i < 5; i++) ...[
          WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
          WordMatchCard(wordId: 'w$i', text: '뜻$i', isWord: false),
        ],
      ];
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Size cardSize(WidgetTester tester, int card) =>
        tester.getSize(find.byKey(ValueKey('word-match-card-$card')));

    RenderParagraph paragraphOf(WidgetTester tester, int card) =>
        tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byKey(ValueKey('word-match-card-$card')),
            matching: find.byType(RichText)));

    Text textOf(WidgetTester tester, int card) =>
        tester.widget<Text>(find.descendant(
            of: find.byKey(ValueKey('word-match-card-$card')),
            matching: find.byType(Text)));

    /// 그 글을 줄 수 한도 없이 그리면 몇 줄이고 얼마나 높은지.
    (int, double) wholeOf(WidgetTester tester, int card) {
      final paragraph = paragraphOf(tester, card);
      final painter = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
      )..layout(maxWidth: paragraph.constraints.maxWidth);
      final result = (painter.computeLineMetrics().length, painter.height);
      painter.dispose();
      return result;
    }

    /// 카드마다: 적는 줄이 카드 안에 온전히 들어간다(반쯤 잘린 줄이 없다).
    /// 글자를 키운 작은 화면에서는 아래쪽 카드가 아직 만들어지지 않는다 -
    /// 만들어진 카드만 본다(첫 줄의 세 장은 늘 있다).
    void expectNoCutLine(WidgetTester tester) {
      final built = [
        for (var card = 0; card < 12; card++)
          if (find
              .byKey(ValueKey('word-match-card-$card'))
              .evaluate()
              .isNotEmpty)
            card,
      ];
      expect(built, containsAll([0, 1, 2]));
      for (final card in built) {
        final paragraph = paragraphOf(tester, card);
        final (lines, height) = wholeOf(tester, card);
        final shownLines = min(lines, textOf(tester, card).maxLines!);
        final lineHeight = height / lines;
        expect(shownLines * lineHeight,
            lessThanOrEqualTo(paragraph.constraints.maxHeight + 0.5),
            reason: '카드 $card: $shownLines줄 × $lineHeight > '
                '${paragraph.constraints.maxHeight}');
      }
    }

    // 짝을 찾으려고 위아래로 밀지 않게 한다. 가로로 든 아이패드의 창과, 폰만 하게
    // 줄인 창에서 마지막 줄이 잘렸다(12-29).
    testWidgets('낮은 창에서도 열두 장이 다 들어온다', (tester) async {
      for (final size in const [Size(560, 750), Size(375, 480)]) {
        await pumpBoard(tester, size);
        final last =
            tester.getRect(find.byKey(const ValueKey('word-match-card-11')));
        expect(last.bottom, lessThanOrEqualTo(size.height), reason: '$size');
        expect(last.height, greaterThanOrEqualTo(48), reason: '$size');
        expectNoCutLine(tester);
      }
    });

    testWidgets('짧은 글만 있으면 카드 높이는 그대로다', (tester) async {
      for (final size in const [
        Size(320, 568),
        Size(360, 640),
        Size(430, 932)
      ]) {
        await pumpBoard(tester, size);
        final card = cardSize(tester, 0);
        expect(
            card.width / card.height, closeTo(wordMatchCardAspectRatio, 0.001),
            reason: '$size');
        expectNoCutLine(tester);
      }
    });

    testWidgets('작은 폰: 네 줄짜리 뜻이 있으면 모든 카드를 그만큼 높여 다 보인다', (tester) async {
      // 띄어쓰기가 없어 글자 사이에서 나뉜다. 폭 320에서 네 줄이다.
      const meaning = '가나다라마바사아자차카타파하거너';
      await pumpBoard(tester, const Size(320, 568), meaning: meaning);
      final (lines, height) = wholeOf(tester, 1);
      expect(lines, 4, reason: '이 테스트의 글이 네 줄이어야 한다');
      // 카드가 보통보다 높고, 글이 통째로 들어간다.
      final card = cardSize(tester, 1);
      expect(card.height, greaterThan(card.width / wordMatchCardAspectRatio));
      expect(paragraphOf(tester, 1).constraints.maxHeight,
          greaterThanOrEqualTo(height));
      expect(textOf(tester, 1).maxLines, 4);
      // 판의 카드는 모두 같은 높이다.
      for (var other = 0; other < 12; other++) {
        expect(cardSize(tester, other).height, card.height);
      }
      expectNoCutLine(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('굵은 단어 카드가 가장 높으면 그 높이에 맞춘다', (tester) async {
      // 폭 393: 뜻은 네 줄이 들어가지만 굵은 단어는 세 줄까지만 들어갔다.
      const word = '가나다라마바사아자차카타파하거너더러머버';
      await pumpBoard(tester, const Size(393, 852), word: word);
      final (lines, height) = wholeOf(tester, 0);
      expect(lines, 4, reason: '이 테스트의 글이 네 줄이어야 한다');
      expect(paragraphOf(tester, 0).constraints.maxHeight,
          greaterThanOrEqualTo(height));
      expect(textOf(tester, 0).maxLines, 4);
      expectNoCutLine(tester);
    });

    testWidgets('네 줄을 넘는 글: 카드는 네 줄 높이까지만 높이고, 넷째 줄까지 적는다', (tester) async {
      final meaning = '가나다라마' * 8;
      await pumpBoard(tester, const Size(320, 568), meaning: meaning);
      final (lines, height) = wholeOf(tester, 1);
      expect(lines, greaterThan(4));
      final fourLines = height / lines * 4;
      final inner = paragraphOf(tester, 1).constraints.maxHeight;
      expect(inner, greaterThanOrEqualTo(fourLines));
      expect(inner, lessThan(fourLines + 1), reason: '다섯째 줄 몫까지 높이지 않는다');
      expect(textOf(tester, 1).maxLines, 4);
      expect(textOf(tester, 1).overflow, TextOverflow.ellipsis);
      expectNoCutLine(tester);
    });

    testWidgets('기기에서 글자를 키워도 잘린 줄이 없다', (tester) async {
      const meaning = '가나다라마바사아자차카타파하거너더러머버';
      for (final scale in [1.3, 1.6, 2.0]) {
        for (final size in const [
          Size(320, 568),
          Size(360, 640),
          Size(393, 852)
        ]) {
          await pumpBoard(tester, size, meaning: meaning, textScale: scale);
          expectNoCutLine(tester);
          // 줄 수를 줄여서 안 잘리는 것이 아니다: 네 줄이 다 들어가게 높였다.
          final (lines, height) = wholeOf(tester, 1);
          expect(lines, greaterThanOrEqualTo(4), reason: '$size x$scale');
          expect(paragraphOf(tester, 1).constraints.maxHeight + 0.5,
              greaterThanOrEqualTo(height / lines * 4),
              reason: '$size x$scale');
          expect(textOf(tester, 1).maxLines, 4, reason: '$size x$scale');
          expect(tester.takeException(), isNull, reason: '$size x$scale');
        }
      }
    });

    testWidgets('띄어쓰기를 지키면 넘치지만 글자 사이에서 나누면 들어가는 뜻: 카드를 높이지 않는다',
        (tester) async {
      // 폭 320: 띄어쓰기에서 나누면 네 줄, 글자 사이에서 나누면 세 줄이다.
      await pumpBoard(tester, const Size(320, 568), meaning: '가 나다라마 바사아 자');
      final card = cardSize(tester, 1);
      expect(
          card.width / card.height, closeTo(wordMatchCardAspectRatio, 0.001));
      expectNoCutLine(tester);
    });
  });
}
