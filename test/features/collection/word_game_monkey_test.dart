// 게임 화면을 아무렇게나 눌러 본다(2026-12-11).
//
// 정해 둔 차례로만 누르는 테스트는 그 차례 밖의 흠을 못 본다 - 답한 뒤 화면이
// 다시 그려지기 전에 또 눌리는 경우를 그래서 놓쳤었다. 여기서는 씨앗마다 다른
// 차례로, 가끔은 화면을 다시 그리지 않은 채 이어서 누른다. 무엇을 누르든 터지지
// 않아야 하고, 결과 화면의 셈이 맞아야 한다(맞힌 수 + 틀린 줄 = 문제 수).
//
// 씨앗의 절반은 가장 작은 폰에 글자를 키운 화면으로 돈다. 글을 폭에 맞춰 나누고
// 줄이는 코드가 이상한 차례로 눌려도 버티는지 본다.
//
// 실행: flutter test test/features/collection/word_game_monkey_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

const _seeds = 25;
const _steps = 120;

// 씨앗이 짝수면 큰 폰, 홀수면 가장 작은 폰에 글자 1.3배로 돈다(2026-12-12).
// 재 보니 두 화면에서 누름이 닿는 비율이 거의 같다(76.5%와 74.5%).
const _bigPhone = Size(440, 956);
const _smallPhone = Size(320, 568);

final _questions = [
  for (var i = 0; i < 4; i++)
    WordGameQuestion(
        wordId: 'w$i',
        prompt: 'word$i',
        choices: const ['뜻0', '뜻1', '뜻2', '뜻3'],
        answerIndex: i,
        say: 'word$i'),
];

final _typing = [
  for (var i = 0; i < 4; i++)
    WordTypingQuestion(
        wordId: 'w$i', prompt: '뜻$i', answer: 'word$i', say: 'word$i'),
];

final _cards = [
  for (var i = 0; i < 4; i++) ...[
    WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
    WordMatchCard(wordId: 'w$i', text: '뜻$i', isWord: false),
  ],
];

void main() {
  const tts = MethodChannel('flutter_tts');
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(tts, (call) async {
        if (call.method == 'isLanguageAvailable') return true;
        return 1;
      }));
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(tts, null));

  Finder key(String k) => find.byKey(ValueKey(k));

  /// 시트를 여는 단추가 있는 바닥 화면을 띄운다.
  ///
  /// [small]이면 가장 작은 폰에 글자를 가장 크게 키운 화면이다. 좁은 폭에 맞춰
  /// 줄을 나누고 글자를 줄이는 코드는 그 조건에서만 일한다.
  Future<void> pumpOpener(WidgetTester tester, Widget Function() sheet,
      {bool small = false}) async {
    tester.view.physicalSize = small ? _smallPhone : _bigPhone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (small) {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
                context: context, dismissible: false, builder: (_) => sheet()),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    // 고른 화면 크기와 글자 크기가 정말 들어갔는지(안 들어가면 작은 화면 판이
    // 큰 화면으로 헛돈다).
    final context = tester.element(find.text('열기'));
    expect(MediaQuery.sizeOf(context), small ? _smallPhone : _bigPhone);
    expect(MediaQuery.textScalerOf(context).scale(10), small ? 13 : 10);
  }

  /// [keys] 가운데 지금 화면에 있는 것을 아무거나 하나 누른다. 가끔은 화면을 다시
  /// 그리지 않고 돌아와, 다음 누름이 같은 틀에 들어가게 한다.
  Future<void> poke(WidgetTester tester, Random rng, List<String> keys) async {
    if (key('word-game-title').evaluate().isEmpty) {
      // 시트가 닫혔다. 다시 연다.
      await tester.pumpAndSettle();
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return;
    }
    final present = [
      for (final k in keys)
        if (key(k).evaluate().isNotEmpty) k,
    ];
    if (present.isEmpty) {
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
    // 묻는 창이 닫히는 중에 또 열리면 같은 단추가 잠깐 둘이다(하나는 사라지는
    // 중). 맨 위의 것을 누른다.
    await tester.tap(key(present[rng.nextInt(present.length)]).last,
        warnIfMissed: false);
    switch (rng.nextInt(6)) {
      case 0:
        break; // 다시 그리지 않는다
      case 1:
        await tester.pump(const Duration(seconds: 1));
      case 2:
        await tester.pumpAndSettle();
      default:
        await tester.pump();
    }
  }

  /// 끝까지 풀었을 때의 결과 화면이면 셈이 맞는지 본다.
  void checkResult(WidgetTester tester, {required int max}) {
    final title = key('word-game-result-title').evaluate();
    if (title.isEmpty) return;
    final text = (title.single.widget as Text).data!;
    final match = RegExp(r'^(\d+)문제 중 (\d+)개 맞혔어요$').firstMatch(text);
    expect(match, isNotNull, reason: text);
    final total = int.parse(match!.group(1)!);
    final right = int.parse(match.group(2)!);
    final list = key('word-game-wrong-list').evaluate();
    final wrong = list.isEmpty
        ? 0
        : (list.single.widget as Column).children.whereType<Container>().length;
    expect(total, inInclusiveRange(1, max), reason: text);
    expect(right + wrong, total, reason: '$text, 틀린 줄 $wrong');
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    // 남은 타이머(알림, 빨간 표시)를 보낸다.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  for (var seed = 0; seed < _seeds; seed++) {
    testWidgets('고르는 게임을 아무렇게나 눌러도 터지지 않고 셈이 맞다 (씨앗 $seed)', (tester) async {
      final rng = Random(seed);
      final played = <String>[];
      await pumpOpener(
          tester,
          () => WordGamePlaySheet(
              title: '뜻 고르기',
              questions: _questions,
              language: '영어',
              onPlayed: played.add,
              onWrongAnswer: (_) {}),
          small: seed.isOdd);
      const keys = [
        'word-game-choice-0',
        'word-game-choice-1',
        'word-game-choice-2',
        'word-game-choice-3',
        'word-game-next',
        'word-game-next',
        'word-game-say',
        'word-game-retry-wrong',
        'word-game-done',
        'close-word-game',
        'word-game-leave-stay',
        'word-game-leave-confirm',
      ];
      for (var step = 0; step < _steps; step++) {
        await poke(tester, rng, keys);
        expect(tester.takeException(), isNull, reason: '씨앗 $seed, $step번째');
        checkResult(tester, max: _questions.length);
      }
      await finish(tester);
    });

    testWidgets('쓰는 게임을 아무렇게나 눌러도 터지지 않고 셈이 맞다 (씨앗 $seed)', (tester) async {
      final rng = Random(seed);
      await pumpOpener(
          tester,
          () => WordTypingSheet(
              title: '스펠링 쓰기',
              questions: _typing,
              language: '영어',
              onPlayed: (_) {},
              onWrongAnswer: (_) {}),
          small: seed.isOdd);
      const keys = [
        'word-game-next',
        'word-game-next',
        'word-game-give-up',
        'word-game-hint-button',
        'word-game-say',
        'word-game-retry-wrong',
        'word-game-done',
        'close-word-game',
        'word-game-leave-stay',
        'word-game-leave-confirm',
      ];
      for (var step = 0; step < _steps; step++) {
        // 셋에 한 번은 무엇인가 적는다(맞는 답, 틀린 답, 빈 글).
        final input = key('word-game-input');
        if (rng.nextInt(3) == 0 && input.evaluate().isNotEmpty) {
          final prompt = key('word-game-prompt').evaluate();
          final answer = prompt.isEmpty
              ? ''
              : 'word${(prompt.single.widget as Text).data!.substring(1)}';
          await tester.enterText(
              input, ['', answer, 'zzz', answer.toUpperCase()][rng.nextInt(4)]);
          if (rng.nextBool()) await tester.pump();
          if (rng.nextInt(4) == 0) {
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pump();
          }
        } else {
          await poke(tester, rng, keys);
        }
        expect(tester.takeException(), isNull, reason: '씨앗 $seed, $step번째');
        checkResult(tester, max: _typing.length);
      }
      await finish(tester);
    });

    testWidgets('카드 짝 맞추기를 아무렇게나 눌러도 터지지 않고 셈이 맞다 (씨앗 $seed)', (tester) async {
      final rng = Random(seed);
      var wrongCalls = 0;
      await pumpOpener(
          tester,
          () => WordMatchSheet(
              title: '카드 짝 맞추기',
              cards: _cards,
              random: Random(seed),
              onPlayed: (_) {},
              onWrongAnswer: (_) => wrongCalls++),
          small: seed.isOdd);
      final keys = [
        for (var i = 0; i < _cards.length; i++) 'word-match-card-$i',
        'word-game-retry-wrong',
        'word-game-done',
        'close-word-game',
        'word-game-leave-stay',
        'word-game-leave-confirm',
      ];
      for (var step = 0; step < _steps; step++) {
        await poke(tester, rng, keys);
        expect(tester.takeException(), isNull, reason: '씨앗 $seed, $step번째');
        // 진행 글은 늘 '지은 짝 / 전체 짝'이고 전체를 넘지 않는다.
        final progress = key('word-game-progress').evaluate();
        if (progress.isNotEmpty) {
          final parts = (progress.single.widget as Text).data!.split(' / ');
          expect(int.parse(parts[0]), inInclusiveRange(0, int.parse(parts[1])));
          expect(parts[1], '${_cards.length ~/ 2}');
        }
      }
      // 틀린 짝은 늘 두 장씩 알린다.
      expect(wrongCalls.isEven, isTrue);
      await finish(tester);
    });
  }
}
