// 단어 게임은 답을 매긴 순간 손에 알린다(2026-12-11): 맞으면 가볍게, 틀리면
// 조금 세게. 답을 매기지 않은 동작(카드 고르기, 다음으로 넘기기)에는 울리지
// 않는다.
//
// 실행: flutter test test/features/collection/word_game_haptic_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

const _light = 'HapticFeedbackType.lightImpact';
const _medium = 'HapticFeedbackType.mediumImpact';

const _questions = [
  WordGameQuestion(
      wordId: 'a', prompt: 'nervous', choices: ['긴장한', '일정'], answerIndex: 0),
  WordGameQuestion(
      wordId: 'b', prompt: 'schedule', choices: ['긴장한', '일정'], answerIndex: 1),
];

const _typing = [
  WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous'),
  WordTypingQuestion(wordId: 'b', prompt: '일정', answer: 'schedule'),
];

// 자리: 0 nervous, 1 일정, 2 schedule, 3 긴장한
const _cards = [
  WordMatchCard(wordId: 'a', text: 'nervous', isWord: true),
  WordMatchCard(wordId: 'b', text: '일정', isWord: false),
  WordMatchCard(wordId: 'b', text: 'schedule', isWord: true),
  WordMatchCard(wordId: 'a', text: '긴장한', isWord: false),
];

void main() {
  late List<String> haptics;

  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));

  Future<void> pump(WidgetTester tester, Widget sheet) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: sheet)));

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  test('맞으면 가볍게, 틀리면 조금 세게', () async {
    wordGameHaptic(correct: true);
    wordGameHaptic(correct: false);
    await Future<void>.delayed(Duration.zero);
    expect(haptics, [_light, _medium]);
  });

  testWidgets('고르는 게임: 답을 고를 때만 울린다', (tester) async {
    await pump(
        tester, const WordGamePlaySheet(title: '뜻 고르기', questions: _questions));
    expect(haptics, isEmpty);

    await tapKey(tester, 'word-game-choice-0'); // 맞음
    expect(haptics, [_light]);
    await tapKey(tester, 'word-game-choice-1'); // 이미 답했다
    expect(haptics, [_light], reason: '답한 뒤에 다시 눌러도 울리지 않는다');

    await tapKey(tester, 'word-game-next');
    expect(haptics, [_light], reason: '넘길 때는 울리지 않는다');
    await tapKey(tester, 'word-game-choice-0'); // 틀림
    expect(haptics, [_light, _medium]);
  });

  testWidgets('쓰는 게임: 확인하거나 모르겠어요를 누를 때 울린다', (tester) async {
    await pump(
        tester,
        const WordTypingSheet(
            title: '스펠링 쓰기',
            questions: _typing,
            inputHint: '단어를 적어요',
            spelling: true));
    await tester.enterText(
        find.byKey(const ValueKey('word-game-input')), 'nervous');
    await tester.pump();
    expect(haptics, isEmpty, reason: '적는 동안에는 울리지 않는다');
    await tapKey(tester, 'word-game-next'); // 확인: 맞음
    expect(haptics, [_light]);

    await tapKey(tester, 'word-game-next'); // 다음
    await tapKey(tester, 'word-game-give-up');
    expect(haptics, [_light, _medium]);
  });

  testWidgets('카드 짝 맞추기: 짝을 짓거나 틀릴 때 울린다', (tester) async {
    await pump(tester, const WordMatchSheet(title: '카드 짝 맞추기', cards: _cards));
    await tapKey(tester, 'word-match-card-0');
    expect(haptics, isEmpty, reason: '카드를 고르기만 해서는 울리지 않는다');
    await tapKey(tester, 'word-match-card-1'); // nervous + 일정: 틀림
    expect(haptics, [_medium]);
    await tester.pump(wordMatchWrongFlash);

    await tapKey(tester, 'word-match-card-0');
    await tapKey(tester, 'word-match-card-3'); // nervous + 긴장한: 짝
    expect(haptics, [_medium, _light]);
  });
}
