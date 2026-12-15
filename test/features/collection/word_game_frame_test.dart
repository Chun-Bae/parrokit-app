// 단어 게임 화면들이 같이 쓰는 틀(2026-12-11).
//
// 머리 줄, 답한 뒤의 한 줄, 듣기 단추, 그만할지 묻는 창, 결과 화면은 게임마다
// 따로 그리지 않고 한 곳에 있다. 여기서는 게임 화면을 거치지 않고 그 조각들을
// 바로 본다 - 갈림길을 하나씩 망가뜨려 보니 게임 쪽 테스트가 잡지 못한 자리다.
//
// 실행: flutter test test/features/collection/word_game_frame_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';

/// 색의 밝기(WCAG의 상대 휘도).
double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// 두 색의 대비(1~21). 본문 글은 4.5를 넘어야 읽기 편하다.
double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)));

  // 틀린 답에 정답을 보일 때, 틀린 글자를 짚는다(2026-12-11): 굵게 하고 뒤에 글
  // 색을 옅게 깐다. 처음에는 밑줄이었는데 한글 받침과 붙어 글자가 뭉개졌다.
  group('정답의 틀린 글자 짚기', () {
    const red = Color(0xFFCC0000);
    bool isMarked(TextSpan span) => span.style?.backgroundColor != null;

    /// (글, 짚었는지)로 본 조각들.
    List<(String, bool)> pieces(String text, String answer, Set<int> missed) =>
        [
          for (final span
              in wordGameMarkedAnswerSpans(text, answer, missed, color: red))
            (span.text!, isMarked(span)),
        ];

    test('짚은 자리만 따로 조각이 되고, 이어진 자리는 한 조각이다', () {
      expect(pieces('정답은 abcdef', 'abcdef', {1, 2, 4}), [
        ('정답은 ', false),
        ('a', false),
        ('bc', true),
        ('d', false),
        ('e', true),
        ('f', false),
      ]);
      expect(pieces('정답은 abc', 'abc', {0}),
          [('정답은 ', false), ('a', true), ('bc', false)]);
      expect(pieces('정답은 abc', 'abc', {2}),
          [('정답은 ', false), ('ab', false), ('c', true)]);
      expect(pieces('abc', 'abc', {0, 1, 2}), [('', false), ('abc', true)]);
    });

    test('자리는 글자로 센다(코드 둘짜리 글자도 하나다)', () {
      expect(pieces('정답은 𠮷野家', '𠮷野家', {2}),
          [('정답은 ', false), ('𠮷野', false), ('家', true)]);
    });

    test('짚은 것이 없거나 글이 정답으로 끝나지 않으면 한 조각 그대로다', () {
      expect(pieces('정답은 abc', 'abc', const {}), [('정답은 abc', false)]);
      expect(pieces('맞았어요!', 'abc', {0}), [('맞았어요!', false)]);
      expect(pieces('뜻은 긴장한', 'nervous', {1}), [('뜻은 긴장한', false)]);
    });

    test('짚은 글자는 굵고, 뒤에 준 색이 옅게 깔린다. 밑줄은 없다', () {
      final spans =
          wordGameMarkedAnswerSpans('정답은 abc', 'abc', {1}, color: red);
      expect(spans[2].text, 'b');
      final style = spans[2].style!;
      expect(style.backgroundColor,
          red.withValues(alpha: wordGameMissedLetterTint));
      expect(wordGameMissedLetterTint, inExclusiveRange(0.1, 0.4),
          reason: '너무 옅으면 안 보이고, 짙으면 같은 색 글자가 묻힌다');
      expect(style.fontWeight, FontWeight.w900);
      expect(style.decoration, isNull, reason: '밑줄은 한글 받침·g의 꼬리와 붙어 글자가 뭉개진다');
      expect(style.color, isNull, reason: '글자 색을 주지 않으면 둘레 글과 같다');
      expect(spans[1].style, isNull);
      const ink = Color(0xFF111111);
      final inked = wordGameMarkedAnswerSpans('정답은 abc', 'abc', {1},
          color: red, letterColor: ink);
      expect(inked[2].style!.color, ink);
      expect(inked[1].style, isNull, reason: '짚지 않은 글자는 그대로다');
    });

    // 옅은 빨강 위에 빨간 글자를 두면 흐리다(재 보니 밝은 화면에서 3.5).
    // 짚은 글자는 본문 색으로 써서, 두 화면 모두에서 또렷해야 한다.
    for (final (name, theme) in [
      ('밝은 화면', AppTheme.light),
      ('어두운 화면', AppTheme.dark),
    ]) {
      testWidgets('$name: 짚은 글자가 제 바탕 위에서 또렷하고, 바탕도 눈에 띈다', (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: WordGameFeedback(
                shown: true,
                correct: false,
                text: '정답은 nervous',
                answer: 'nervous',
                missed: {5}),
          ),
        ));
        final text = tester
            .widget<Text>(find.byKey(const ValueKey('word-game-feedback')));
        final span = (text.textSpan! as TextSpan)
            .children!
            .whereType<TextSpan>()
            .firstWhere(isMarked);
        // 게임 시트의 바탕은 테마의 surface다.
        final sheet = theme.colorScheme.surface;
        final behind = Color.alphaBlend(span.style!.backgroundColor!, sheet);
        expect(_contrast(span.style!.color!, behind), greaterThan(7),
            reason: '짚은 글자 대 그 바탕');
        expect(_contrast(behind, sheet), greaterThan(1.2),
            reason: '바탕 대 시트 - 깔린 것이 보여야 한다');
        expect(_contrast(text.style!.color!, sheet), greaterThan(4.5),
            reason: '짚지 않은 글자 대 시트');
      });
    }

    testWidgets('한 줄에 그리면 이어 읽은 글도, 화면 읽기에 주는 글도 그대로다', (tester) async {
      await pump(
          tester,
          const WordGameFeedback(
              shown: true,
              correct: false,
              text: '정답은 nervous',
              answer: 'nervous',
              missed: {5}));
      final text =
          tester.widget<Text>(find.byKey(const ValueKey('word-game-feedback')));
      expect(text.textSpan!.toPlainText(), '정답은 nervous');
      expect(text.semanticsLabel, '정답은 nervous · 틀린 글자 u',
          reason: '짚은 글자는 화면 읽기에 말로 덧붙인다');
      final marked = (text.textSpan! as TextSpan)
          .children!
          .whereType<TextSpan>()
          .where(isMarked)
          .toList();
      expect([for (final s in marked) s.text], ['u']);
      expect(marked.single.style!.backgroundColor,
          text.style!.color!.withValues(alpha: wordGameMissedLetterTint),
          reason: '바탕은 글 색을 옅게 한 것이다');
      expect(tester.takeException(), isNull);
    });

    testWidgets('짚은 것이 없으면 전처럼 글 한 줄이다', (tester) async {
      await pump(
          tester,
          const WordGameFeedback(
              shown: true,
              correct: false,
              text: '정답은 nervous',
              answer: 'nervous'));
      final text =
          tester.widget<Text>(find.byKey(const ValueKey('word-game-feedback')));
      expect(text.data, '정답은 nervous');
    });
  });

  // 긴 결과 글은 띄어쓰기에서만 줄을 바꾼다(2026-12-11). 그대로 두면 한글은 글자
  // 사이 어디서나 줄이 바뀌어 '…깨지기 쉬/운'처럼 낱말이 갈라진다.
  group('결과 글의 줄 나누기', () {
    // 테스트 글꼴: 16 크기에서 글자 하나의 폭이 16이다(빈칸도).
    const style = TextStyle(fontSize: 16);
    const text = '정답은 가나다라 마바사아';

    test('낱말을 들어가는 만큼씩 한 줄에 담고, 글의 길이는 그대로다', () {
      final narrow = wordGameWrappedAtSpaces(text, style, 130);
      expect(narrow, '정답은\n가나다라\n마바사아');
      expect(narrow.length, text.length);
      expect(wordGameWrappedAtSpaces(text, style, 150), '정답은 가나다라\n마바사아');
    });

    test('빈칸이 이어져도 글자 자리가 그대로고, 빈 줄이 생기지 않는다', () {
      // 마침표 뒤에 두 칸을 띄운 글, 앞뒤에 빈칸이 붙은 글.
      for (final spaced in [
        '가나  다라 마바',
        '가나.   다라마   바사',
        ' 가나   다라마 ',
        '가   나   다   라   마',
      ]) {
        for (final width in [40.0, 70.0, 100.0, 130.0]) {
          final wrapped = wordGameWrappedAtSpaces(spaced, style, width);
          final why = "'$spaced' 폭 $width → '$wrapped'";
          expect(wrapped.length, spaced.length, reason: why);
          expect(wrapped.replaceAll('\n', ' '), spaced, reason: why);
          for (final line in wrapped.split('\n')) {
            expect(line.trim(), isNotEmpty, reason: '$why: 빈 줄');
          }
          // 새 줄은 낱말로 시작한다(이어진 빈칸은 앞줄 끝에 남는다).
          for (final line in wrapped.split('\n').skip(1)) {
            expect(line.startsWith(' '), isFalse, reason: why);
          }
        }
      }
      expect(wordGameWrappedAtSpaces('가나  다라 마바', style, 70), contains('\n'));
    });

    test('나눌 것이 없거나 나눌 수 없으면 받은 글 그대로다', () {
      expect(wordGameWrappedAtSpaces('정답은 nervous', style, 400), '정답은 nervous',
          reason: '한 줄에 다 들어간다');
      expect(wordGameWrappedAtSpaces(text, style, double.infinity), text,
          reason: '폭이 정해지지 않았다');
      expect(wordGameWrappedAtSpaces('', style, 10), '');
    });

    // OX 퀴즈의 문제 글은 '단어\n뜻' 두 줄이다. 줄바꿈이 이미 든 글은 줄마다
    // 따로 나눈다(다른 눈으로 읽힌 검토에서 나왔다 - 전에는 첫 줄의 폭만 재서
    // 둘째 줄은 나누지 않았다).
    test('줄바꿈이 이미 든 글은 줄마다 따로 나눈다', () {
      expect(
          wordGameWrappedAtSpaces('take care of\n가나다라 마바사아 자차카타', style, 150),
          'take\ncare of\n가나다라 마바사아\n자차카타');
      expect(wordGameWrappedAtSpaces('word\n가나 다라 마바', style, 84),
          'word\n가나 다라\n마바');
      const twoLines = 'suggestion\n제안';
      expect(wordGameWrappedAtSpaces(twoLines, style, 400), twoLines);
      final wrapped = wordGameWrappedAtSpaces('가나 다라\n\n마바 사아 자차', style, 84);
      expect(wrapped.length, '가나 다라\n\n마바 사아 자차'.length);
      expect(wrapped, '가나 다라\n\n마바 사아\n자차', reason: '빈 줄은 그대로 둔다');
      // 줄마다 나눌 때도 기기에서 키운 글자 크기로 잰다.
      expect(
          wordGameWrappedAtSpaces('word\n가나 다라 마', style, 84,
              textScaler: const TextScaler.linear(1.5)),
          'word\n가나\n다라\n마');
    });

    // 폭보다 넓은 낱말이 하나 있다고 나머지까지 포기하지 않는다(같은 검토에서
    // 나왔다). 그 낱말만 제 줄에 두고 - 그 줄은 가운데서 나뉠 수밖에 없다 -
    // 나머지는 띄어쓰기에서 나눈다.
    test('폭보다 넓은 낱말은 제 줄에 따로 두고 나머지는 띄어쓰기에서 나눈다', () {
      expect(wordGameWrappedAtSpaces('가나 다라 마바사아자차카타파 하가 나다', style, 100),
          '가나 다라\n마바사아자차카타파\n하가 나다');
      expect(
          wordGameWrappedAtSpaces('마바사아자차카타파 가나', style, 100), '마바사아자차카타파\n가나');
      expect(
          wordGameWrappedAtSpaces('가나 마바사아자차카타파', style, 100), '가나\n마바사아자차카타파');
      // 낱말이 하나뿐이면 바꿀 자리가 없다.
      expect(wordGameWrappedAtSpaces('마바사아자차카타파', style, 100), '마바사아자차카타파');
      expect(
          wordGameWrappedAtSpaces('今日はとてもいい天気ですね', style, 100), '今日はとてもいい天気ですね',
          reason: '띄어 쓰지 않는 글은 그대로다');
    });

    test('딱 맞는 줄은 넘치는 것으로 본다(그리다 다시 줄이 바뀌지 않게)', () {
      // '가나 다라'는 폭 80이다.
      expect(wordGameWrappedAtSpaces('가나 다라 마바', style, 80), '가나\n다라\n마바');
      expect(wordGameWrappedAtSpaces('가나 다라 마바', style, 84), '가나 다라\n마바');
    });

    test('기기에서 글자를 키웠으면 키운 폭으로 잰다', () {
      expect(
          wordGameWrappedAtSpaces('가나 다라 마', style, 84,
              textScaler: const TextScaler.linear(1.5)),
          '가나\n다라\n마');
    });

    // 앞줄을 가득 채우면 끝 줄에 낱말 하나만 남기 쉽다('…잠을 / 설쳤다.').
    test('같은 줄 수로 줄 길이를 고르게 나눈다(끝 줄에 낱말 하나만 남기지 않는다)', () {
      // 폭 200이면 앞줄에 세 낱말(176)이 들어가 '차'만 남는다.
      expect(wordGameWrappedAtSpaces('가나다 라마바 사아자 차', style, 200),
          '가나다 라마바\n사아자 차');
      // 줄 수는 늘리지 않는다: 두 줄로 되는 것을 세 줄로 만들지 않는다.
      expect(
          wordGameWrappedAtSpaces('가나다 라마바 사아자 차', style, 200)
              .split('\n')
              .length,
          2);
      // 세 줄이 필요하면 세 줄 안에서 고르게.
      expect(wordGameWrappedAtSpaces('가나 다라 마바 사아 자', style, 100),
          '가나 다라\n마바 사아\n자');
      expect(wordGameWrappedAtSpaces('가나다라마 바 사 아자차카타', style, 120),
          '가나다라마 바\n사 아자차카타',
          reason: '두 줄이면 되는 것은 두 줄로, 길이를 맞춰');
    });

    test('고르게 나눈 줄도 폭을 넘지 않는다', () {
      const words = ['가', '나다', '라마바', '사아자차', '카타파하가', 'abc', 'de'];
      final rng = Random(3);
      for (var round = 0; round < 300; round++) {
        final text = [
          for (var i = 0; i < 2 + rng.nextInt(9); i++)
            words[rng.nextInt(words.length)],
        ].join(' ');
        final width = 90.0 + rng.nextInt(200);
        final wrapped = wordGameWrappedAtSpaces(text, style, width);
        expect(wrapped.replaceAll('\n', ' '), text);
        for (final line in wrapped.split('\n')) {
          // 테스트 글꼴에서는 글자 하나가 16이다.
          expect(line.length * 16, lessThanOrEqualTo(width),
              reason: "'$text' 폭 $width → '$line'");
        }
      }
    });

    /// 폭 [width]인 칸에 결과 글을 그리고 그 글 위젯을 돌려준다.
    Future<Text> pumpIn(WidgetTester tester, double width,
        {String answer = '', Set<int> missed = const {}}) async {
      await pump(
          tester,
          Center(
            child: SizedBox(
              width: width,
              child: WordGameFeedback(
                  shown: true,
                  correct: false,
                  text: text,
                  answer: answer,
                  missed: missed),
            ),
          ));
      return tester
          .widget<Text>(find.byKey(const ValueKey('word-game-feedback')));
    }

    int linesDrawn(WidgetTester tester) {
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.byKey(const ValueKey('word-game-feedback')),
          matching: find.byType(RichText)));
      final length = paragraph.text.toPlainText().length;
      return paragraph
          .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: length))
          .map((box) => box.top.round())
          .toSet()
          .length;
    }

    testWidgets('좁은 칸: 띄어쓰기에서만 줄이 바뀌고, 화면 읽기에는 원래 글 한 줄이다', (tester) async {
      final shown = await pumpIn(tester, 150);
      expect(shown.data, contains('\n'));
      expect(shown.data!.replaceAll('\n', ' '), text);
      expect(linesDrawn(tester), shown.data!.split('\n').length,
          reason: '나눈 줄 그대로 그려진다(그리다 다시 줄이 바뀌지 않는다)');
      expect(shown.semanticsLabel, text);
      expect(tester.takeException(), isNull);
    });

    testWidgets('넓은 칸: 한 줄에 들어가면 전처럼 그대로다', (tester) async {
      final shown = await pumpIn(tester, 600);
      expect(shown.data, text);
      expect(shown.semanticsLabel, isNull);
      expect(linesDrawn(tester), 1);
    });

    testWidgets('기기에서 글자를 키우면 키운 폭으로 나눈다', (tester) async {
      // 이 칸에서 보통 크기로는 한 줄이다.
      final normal = await pumpIn(tester, 250);
      expect(normal.data, text);

      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final bigger = await pumpIn(tester, 250);
      expect(bigger.data, contains('\n'));
      expect(linesDrawn(tester), bigger.data!.split('\n').length,
          reason: '나눈 줄 그대로 그려진다');
    });

    testWidgets('줄을 나눠도 짚은 글자가 제자리다', (tester) async {
      // 정답 '가나다라 마바사아'의 여섯째 글자(마)를 짚는다. 그 앞의 빈칸이
      // 줄바꿈으로 바뀌어도 자리가 밀리지 않아야 한다.
      final shown =
          await pumpIn(tester, 150, answer: '가나다라 마바사아', missed: const {5});
      final spans =
          (shown.textSpan! as TextSpan).children!.whereType<TextSpan>();
      expect(shown.textSpan!.toPlainText(), contains('\n'));
      expect(shown.textSpan!.toPlainText().replaceAll('\n', ' '), text);
      expect([
        for (final span in spans)
          if (span.style?.backgroundColor != null) span.text,
      ], [
        '마'
      ]);
      expect(shown.semanticsLabel, '$text · 틀린 글자 마');
    });
  });

  // 결과 화면의 틀린 줄: 왼쪽은 문제 글, 오른쪽은 정답(2026-12-11). 전에는 두
  // 칸이 늘 반씩 나눠 가져, 정답이 한 낱말이어도 문제 글이 좁은 칸에서 여러
  // 줄이 됐다.
  group('결과 화면의 틀린 줄', () {
    const longText = '가나다라 마바사아 자차카타 파하가나 다라마바';

    Future<List<Rect>> pumpRows(
        WidgetTester tester, (String, String) row) async {
      await pump(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: WordGameResultView(
                  title: '1문제 중 0개 맞혔어요', note: '', rows: [row]),
            ),
          ));
      final texts = find.descendant(
          of: find.byKey(const ValueKey('word-game-wrong-list')),
          matching: find.byType(Text));
      expect(texts, findsNWidgets(2));
      return [tester.getRect(texts.at(0)), tester.getRect(texts.at(1))];
    }

    testWidgets('정답이 짧으면 문제 글이 남는 폭을 쓴다', (tester) async {
      final [left, right] = await pumpRows(tester, (longText, 'ab'));
      final row = right.right - left.left;
      expect(left.width, greaterThan(row * 0.7),
          reason: '왼쪽 ${left.width}, 줄 $row');
      expect(left.right, lessThan(right.left), reason: '겹치지 않는다');
      expect(tester.takeException(), isNull);
    });

    testWidgets('정답이 길어도 절반까지만 쓴다', (tester) async {
      final [left, right] = await pumpRows(tester, (longText, longText));
      final row = right.right - left.left;
      expect(right.width, lessThanOrEqualTo(row * wordGameResultAnswerShare));
      expect(right.width, greaterThan(row * 0.3), reason: '절반 가까이는 쓴다');
      expect(left.right, lessThan(right.left));
      expect(wordGameResultAnswerShare, 0.5);
      expect(tester.takeException(), isNull);
    });
  });

  group('답한 뒤의 한 줄', () {
    final feedback = find.byKey(const ValueKey('word-game-feedback'));
    double opacity(WidgetTester tester) => tester
        .widget<Opacity>(
            find.ancestor(of: feedback, matching: find.byType(Opacity)).first)
        .opacity;

    testWidgets('답하기 전에는 자리만 차지하고 보이지 않는다. 답하면 보인다', (tester) async {
      await pump(tester,
          const WordGameFeedback(shown: false, correct: false, text: '정답은 a'));
      expect(feedback, findsOneWidget, reason: '자리는 미리 잡아 둔다');
      expect(opacity(tester), 0);

      await pump(tester,
          const WordGameFeedback(shown: true, correct: false, text: '정답은 a'));
      expect(opacity(tester), 1);
    });

    testWidgets('맞으면 맞은 색, 틀리면 틀린 색이다', (tester) async {
      Color? color(WidgetTester tester) =>
          tester.widget<Text>(feedback).style!.color;

      await pump(tester,
          const WordGameFeedback(shown: true, correct: true, text: '맞았어요!'));
      final tokens = tester.element(feedback).tokens;
      expect(tokens.success, isNot(tokens.danger));
      expect(color(tester), tokens.success);

      await pump(tester,
          const WordGameFeedback(shown: true, correct: false, text: '정답은 a'));
      expect(color(tester), tokens.danger);
    });
  });

  testWidgets('듣기 단추는 누른 뒤에도 하나뿐이다(되풀이 단추를 두지 않는다)', (tester) async {
    const channel = MethodChannel('flutter_tts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    await pump(
        tester, const WordGameSayButton(text: 'nervous', language: '영어'));
    expect(find.byType(IconButton), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('word-game-say')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-game-say')), findsOneWidget);
    expect(find.byType(IconButton), findsOneWidget);
  });

  testWidgets('그만할지 묻는 창은 밖을 눌러 닫으면 그만두지 않는다', (tester) async {
    bool? answer;
    await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await confirmLeaveWordGame(context),
            child: const Text('묻기'),
          ),
        ));
    await tester.tap(find.text('묻기'));
    await tester.pumpAndSettle();
    expect(find.text('게임을 그만할까요?'), findsOneWidget);

    await tester.tapAt(const Offset(5, 5)); // 창 밖
    await tester.pumpAndSettle();
    expect(find.text('게임을 그만할까요?'), findsNothing);
    expect(answer, isFalse);
  });

  testWidgets('진행 막대는 0과 1을 벗어난 값을 받아도 그 안에 그린다', (tester) async {
    double? value(WidgetTester tester) => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value;

    await pump(
        tester,
        const WordGameHeader(
            title: '게임', progressText: '3 / 2', progress: 1.5));
    expect(value(tester), 1);

    await pump(tester,
        const WordGameHeader(title: '게임', progressText: '0 / 2', progress: -1));
    expect(value(tester), 0);
  });

  group('결과 화면의 닫기 단추', () {
    final done = find.byKey(const ValueKey('word-game-done'));

    testWidgets('다시 할 것이 있으면 다시 단추가 앞서고 닫기는 테두리만 있다', (tester) async {
      await pump(
          tester,
          WordGameResultView(
              title: '2문제 중 1개 맞혔어요',
              note: '',
              retryLabel: '틀린 1문제 다시',
              onRetry: () {}));
      expect(tester.widget(done), isA<OutlinedButton>());
      expect(tester.widget(find.byKey(const ValueKey('word-game-retry-wrong'))),
          isA<FilledButton>());
    });

    testWidgets('다시 할 것이 없으면 닫기가 채운 단추다', (tester) async {
      await pump(
          tester, const WordGameResultView(title: '2문제 중 2개 맞혔어요', note: ''));
      expect(tester.widget(done), isA<FilledButton>());
    });

    // 닫기를 눌러도 안 닫히게 망가뜨려도 잡는 테스트가 없었다(2026-12-12).
    // 단추의 꼴만 보고 있었다.
    for (final (name, result) in [
      (
        '다시 할 것이 있을 때',
        WordGameResultView(
            title: '2문제 중 1개 맞혔어요',
            note: '',
            retryLabel: '틀린 1문제 다시',
            onRetry: () {}),
      ),
      (
        '다시 할 것이 없을 때',
        const WordGameResultView(title: '2문제 중 2개 맞혔어요', note: ''),
      ),
    ]) {
      testWidgets('닫기를 누르면 결과 화면이 닫힌다($name)', (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => Scaffold(body: result))),
                child: const Text('열기'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        expect(find.byType(WordGameResultView), findsOneWidget);

        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(find.byType(WordGameResultView), findsNothing);
        expect(find.text('열기'), findsOneWidget);
      });
    }
  });
}
