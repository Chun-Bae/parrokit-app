// 게임 화면의 글은 띄어쓰기에서만 줄이 바뀐다(2026-12-11).
//
// 한글은 그대로 두면 글자 사이 어디서나 줄이 바뀐다. 화면을 그림으로 떠 보니
// 문제의 해석이 '…잠을 설쳤/다.'로, 쓰기 문제의 뜻이 '…모자/라다'로 갈라졌고,
// 폭 360에서는 '모르겠어요' 단추가 '모르겠어/요' 두 줄이 됐다.
//
// 여기서는 좁은 폰 크기로 화면을 띄워, 긴 한글이 든 자리마다 **나눈 줄 수와
// 그려진 줄 수가 같은지**(그리다 낱말 가운데서 다시 줄이 바뀌지 않았는지)를 본다.
//
// 실행: flutter test test/features/collection/word_game_keep_words_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 테스트 글꼴은 글자 폭이 넓어서, 폭 360에서 이 글들은 꼭 줄을 넘긴다.
const _hint = '그녀는 어제 있었던 큰 면접을 앞두고 몹시 긴장해서 잠을 설쳤다.';
const _longMeaning = '기대에 못 미치는 것으로 드러나다, 모자라다, 부족하다';
const _longPrompt = '가나다라마 바사아자차 카타파하가 나다라마바 사아자차카';

void main() {
  Future<void> pumpAt(WidgetTester tester, Size size, Widget child,
      {double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)));
    await tester.pumpAndSettle();
  }

  /// [finder]가 가리키는 글이 그려진 줄 수.
  int linesDrawn(WidgetTester tester, Finder finder) {
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: finder, matching: find.byType(RichText)));
    final length = paragraph.text.toPlainText().length;
    return paragraph
        .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: length))
        .map((box) => box.top.round())
        .toSet()
        .length;
  }

  /// 그 글이 띄어쓰기에서 나뉘어 그려졌는지: 줄바꿈을 넣은 글이고, 이어 읽으면
  /// [original]이고, 넣은 줄바꿈 말고는 줄이 바뀌지 않았고, 화면 읽기에는 원래
  /// 글이 간다.
  void expectBrokenAtSpaces(
      WidgetTester tester, Finder finder, String original) {
    final text = tester.widget<Text>(finder);
    expect(text.data, contains('\n'), reason: '$original: 줄을 나누지 않았다');
    expect(text.data!.replaceAll('\n', ' '), original);
    expect(linesDrawn(tester, finder), text.data!.split('\n').length,
        reason: '$original: 그리다 낱말 가운데서 다시 줄이 바뀌었다');
    expect(text.semanticsLabel, original);
  }

  final prompt = find.byKey(const ValueKey('word-game-prompt'));
  final hint = find.byKey(const ValueKey('word-game-hint'));

  testWidgets('고르는 게임: 문제 글, 해석, 보기', (tester) async {
    await pumpAt(
        tester,
        const Size(360, 640),
        const WordGamePlaySheet(title: '뜻 고르기', language: '영어', questions: [
          WordGameQuestion(
              wordId: 'a',
              prompt: _longPrompt,
              hint: _hint,
              choices: [_longMeaning, '짧은 뜻'],
              answerIndex: 0),
          WordGameQuestion(
              wordId: 'b', prompt: 'x', choices: ['a', 'b'], answerIndex: 0),
        ]));
    expectBrokenAtSpaces(tester, prompt, _longPrompt);
    expectBrokenAtSpaces(tester, hint, _hint);
    final choice = find.descendant(
        of: find.byKey(const ValueKey('word-game-choice-0')),
        matching: find.byType(Text));
    expectBrokenAtSpaces(tester, choice, _longMeaning);
    // 짧은 글은 그대로다.
    final short = tester.widget<Text>(find.descendant(
        of: find.byKey(const ValueKey('word-game-choice-1')),
        matching: find.byType(Text)));
    expect(short.data, '짧은 뜻');
    expect(short.semanticsLabel, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('고르는 게임: 답한 뒤 채워 보이는 글과 결과 목록', (tester) async {
    await pumpAt(
        tester,
        const Size(360, 640),
        const WordGamePlaySheet(title: '뜻 고르기', language: '영어', questions: [
          WordGameQuestion(
              wordId: 'a',
              prompt: 'x',
              reveal: _longPrompt,
              choices: ['맞는 것', '틀린 것'],
              answerIndex: 0,
              recap: (_longPrompt, _longMeaning)),
        ]));
    await tester.tap(find.byKey(const ValueKey('word-game-choice-1')));
    await tester.pumpAndSettle();
    expectBrokenAtSpaces(tester, prompt, _longPrompt);

    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pumpAndSettle();
    final rows = find.descendant(
        of: find.byKey(const ValueKey('word-game-wrong-list')),
        matching: find.byType(Text));
    expect(rows, findsNWidgets(2));
    expectBrokenAtSpaces(tester, rows.at(0), _longPrompt);
    expectBrokenAtSpaces(tester, rows.at(1), _longMeaning);
    expect(tester.takeException(), isNull);
  });

  // OX 퀴즈의 문제 글은 '단어\n뜻' 두 줄이다. 둘째 줄(뜻)이 길면 그 줄도
  // 띄어쓰기에서 나뉘어야 한다.
  testWidgets('OX 퀴즈: 두 줄짜리 문제 글의 긴 뜻', (tester) async {
    const twoLines = 'take care of\n$_longMeaning';
    await pumpAt(
        tester,
        const Size(360, 640),
        const WordGamePlaySheet(title: 'OX 퀴즈', language: '영어', questions: [
          WordGameQuestion(
              wordId: 'a',
              prompt: twoLines,
              choices: wordGameTrueFalseChoices,
              answerIndex: 0),
        ]));
    final text = tester.widget<Text>(prompt);
    expect(text.data!.replaceAll('\n', ' '), twoLines.replaceAll('\n', ' '));
    expect(text.data!.startsWith('take care of\n'), isTrue,
        reason: '원래 줄바꿈은 그대로다');
    expect('\n'.allMatches(text.data!).length, greaterThan(1),
        reason: '뜻이 길어 줄을 더 나눴다');
    expect(linesDrawn(tester, prompt), text.data!.split('\n').length,
        reason: '그리다 낱말 가운데서 다시 줄이 바뀌지 않았다');
    expect(text.semanticsLabel, twoLines);
    expect(tester.takeException(), isNull);
  });

  testWidgets('쓰는 게임: 문제 글과 덧붙인 글', (tester) async {
    await pumpAt(
        tester,
        const Size(360, 640),
        const WordTypingSheet(
            title: '스펠링 쓰기',
            language: '영어',
            inputHint: '단어를 적어요',
            questions: [
              WordTypingQuestion(
                  wordId: 'a',
                  prompt: _longMeaning,
                  hint: _hint,
                  answer: 'fall short'),
            ]));
    expectBrokenAtSpaces(tester, prompt, _longMeaning);
    expectBrokenAtSpaces(tester, hint, _hint);
    expect(tester.takeException(), isNull);
  });

  testWidgets('게임 목록: 한 줄 설명, 잠긴 까닭, 알림', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Future<void> openPicker(int count) async {
      // 앞에 열어 둔 시트를 치운다(남아 있으면 여는 단추를 가린다).
      await tester.pumpWidget(const SizedBox());
      await pumpAt(
          tester,
          const Size(320, 568),
          Builder(
            builder: (context) => Center(
              child: IconButton(
                key: const ValueKey('open'),
                icon: const Icon(Icons.sports_esports_outlined),
                onPressed: () => openWordGamePicker(context,
                    words: [
                      for (var i = 0; i < count; i++)
                        MyWord(
                            id: 'w$i',
                            language: '영어',
                            word: 'word$i',
                            meaning: '뜻$i'),
                    ],
                    reviews: const {},
                    language: '영어'),
              ),
            ),
          ),
          textScale: 1.3);
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    Finder textOf(String original) => find.byWidgetPredicate((widget) =>
        widget is Text && (widget.semanticsLabel ?? widget.data) == original);

    await openPicker(12);
    final description = WordGame.meaningChoice.description;
    expectBrokenAtSpaces(tester, textOf(description), description);
    // 예문이 없는 단어들이라 빈칸 채우기는 낼 것이 없다 - 알림이 뜬다.
    await tester
        .tap(find.byKey(ValueKey('word-game-${WordGame.clozeExample.name}')));
    await tester.pump();
    final notice = find.byKey(const ValueKey('word-game-notice'));
    final message = tester.widget<Text>(notice);
    expectBrokenAtSpaces(
        tester, notice, message.semanticsLabel ?? message.data!);
    await tester.pump(const Duration(seconds: 5)); // 알림이 사라질 때까지

    await openPicker(3);
    final locked = find.byKey(const ValueKey('word-game-locked'));
    expectBrokenAtSpaces(tester, locked, wordGameLockedMessage(3));
    expect(tester.takeException(), isNull);
  });

  group("'모르겠어요' 단추는 한 줄이다", () {
    final label = find.descendant(
        of: find.byKey(const ValueKey('word-game-give-up')),
        matching: find.byType(Text));
    const sheet = WordTypingSheet(
        title: '스펠링 쓰기',
        language: '영어',
        inputHint: '단어를 적어요',
        questions: [
          WordTypingQuestion(wordId: 'a', prompt: '일정', answer: 'schedule'),
        ]);

    for (final (name, size, scale) in [
      ('폭 320', Size(320, 568), 1.0),
      ('폭 360', Size(360, 640), 1.0),
      ('폭 375, 글자 1.3배', Size(375, 667), 1.3),
    ]) {
      testWidgets(name, (tester) async {
        await pumpAt(tester, size, sheet, textScale: scale);
        expect(linesDrawn(tester, label), 1);
        final button =
            tester.getRect(find.byKey(const ValueKey('word-game-give-up')));
        final drawn = tester.getRect(label);
        expect(drawn.left, greaterThanOrEqualTo(button.left));
        expect(drawn.right, lessThanOrEqualTo(button.right),
            reason: '단추 밖으로 나가지 않는다');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('폭 375에서는 글자를 줄이지 않고 들어간다', (tester) async {
      // 테스트 글꼴은 실제 글꼴보다 넓다. 그래도 옆 여백을 줄여 둔 덕에 들어간다.
      await pumpAt(tester, const Size(375, 667), sheet);
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: label, matching: find.byType(RichText)));
      final natural = paragraph.getMaxIntrinsicWidth(double.infinity);
      // 줄여 그리면 화면에 그려진 폭이 글의 제 폭보다 작다(글 위젯의 크기는
      // 줄여도 그대로라, 그려진 자리로 잰다).
      expect(
          tester.getRect(label).width, moreOrLessEquals(natural, epsilon: 0.5),
          reason: '줄여 그리지 않았다');
    });
  });

  group('줄이 띄어쓰기에서만 바뀌는 글', () {
    Future<Text> pumpText(WidgetTester tester, double width, String text,
        {TextStyle? style}) async {
      await pumpAt(
          tester,
          const Size(800, 600),
          Center(
            child: SizedBox(
              width: width,
              child: WordGameText(text,
                  textKey: const ValueKey('t'), style: style),
            ),
          ));
      return tester.widget<Text>(find.byKey(const ValueKey('t')));
    }

    testWidgets('좁으면 띄어쓰기에서 나누고, 넓으면 그대로다', (tester) async {
      await pumpText(tester, 120, '가나다라 마바사아 자차카타');
      expectBrokenAtSpaces(
          tester, find.byKey(const ValueKey('t')), '가나다라 마바사아 자차카타');

      final wide = await pumpText(tester, 700, '가나다라 마바사아 자차카타');
      expect(wide.data, '가나다라 마바사아 자차카타');
      expect(wide.semanticsLabel, isNull);
    });

    testWidgets('기기에서 글자를 키우면 키운 폭으로 나눈다', (tester) async {
      const text = '가나다 라마바';
      final normal = await pumpText(tester, 160, text);
      expect(normal.data, text, reason: '보통 크기로는 한 줄이다');

      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      expectBrokenAtSpaces(tester, find.byKey(const ValueKey('t')), text);
    });

    testWidgets('준 글꼴의 크기로 잰다', (tester) async {
      // 큰 글꼴이면 같은 칸에서도 더 일찍 줄을 넘긴다.
      const text = '가나다 라마바';
      final small = await pumpText(tester, 240, text,
          style: const TextStyle(fontSize: 14));
      expect(small.data, text);
      await pumpText(tester, 240, text, style: const TextStyle(fontSize: 40));
      expectBrokenAtSpaces(tester, find.byKey(const ValueKey('t')), text);
    });
  });
}
