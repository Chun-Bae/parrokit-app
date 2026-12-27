// 가로로 눕힌 폰에서 단어 게임(손님 눈 목록 20 '겨', 12-25).
//
// 높이가 400dp쯤이라 위아래로 쌓으면 고르기는 보기 넷 가운데 하나둘만, 카드
// 짝은 열두 장 가운데 첫 줄 반만 보였다. 쓰기는 자판이 올라오면 적는 칸이 안
// 보였다. 양옆으로 나눈 뒤 한 화면에 다 들어오는지 본다.
//
// 실행: flutter test test/features/collection/word_game_landscape_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _screen = Size(914, 411);
const _keyboard = 210.0;

Future<void> _open(WidgetTester tester, Widget sheet) async {
  SharedPreferences.setMockInitialValues({});
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'), (_) async => 1);
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppSheet<void>(
              context: context, dismissible: false, builder: (_) => sheet),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

/// 밀지 않아도 온전히 보이고 누를 수 있다.
void _seen(WidgetTester tester, String key, {double bottom = 411}) {
  final finder = find.byKey(ValueKey(key));
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(0), reason: key);
  expect(rect.bottom, lessThanOrEqualTo(bottom), reason: key);
  // 구르는 칸에 잘리지 않았는지: 위아래 끝이 다 눌린다.
  final box = tester.renderObject(finder);
  for (final at in [
    rect.topCenter + const Offset(0, 3),
    rect.bottomCenter - const Offset(0, 3),
  ]) {
    expect(tester.hitTestOnBinding(at).path.any((e) => e.target == box), isTrue,
        reason: '$key 가 $at 에서 잘렸다');
  }
}

void main() {
  testWidgets('고르기: 문제와 보기 넷, 다음 단추가 한 화면에 있다', (tester) async {
    await _open(
      tester,
      const WordGamePlaySheet(
        title: '예문 빈칸 채우기',
        questions: [
          WordGameQuestion(
            wordId: 'w1',
            prompt: 'The word _____ appears here. They hope to see the report.',
            hint: '_____가 들어간 예문이에요.',
            choices: ['daimen', 'apograph', 'resorbent', 'uncharted'],
            answerIndex: 0,
          ),
        ],
      ),
    );
    _seen(tester, 'word-game-prompt');
    for (var i = 0; i < 4; i++) {
      _seen(tester, 'word-game-choice-$i');
    }
    _seen(tester, 'word-game-next');
    await tester.tap(find.byKey(const ValueKey('word-game-choice-3')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    _seen(tester, 'word-game-feedback');
    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pumpAndSettle();
    _seen(tester, 'word-game-result-title');
    _seen(tester, 'word-game-retry-wrong');
    _seen(tester, 'word-game-done');
  });

  testWidgets('카드 짝: 열두 장이 한 화면에 있다', (tester) async {
    await _open(
      tester,
      WordMatchSheet(
        title: '카드 짝 맞추기',
        cards: [
          for (var i = 0; i < 6; i++) ...[
            WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
            WordMatchCard(wordId: 'w$i', text: '연습용 뜻 $i', isWord: false),
          ],
        ],
      ),
    );
    for (var i = 0; i < 12; i++) {
      _seen(tester, 'word-match-card-$i');
    }
  });

  testWidgets('쓰기: 자판을 올려도 문제, 칸, 확인 단추가 보이고 답까지 볼 수 있다', (tester) async {
    await _open(
      tester,
      const WordTypingSheet(
        title: '뜻 그대로 쓰기',
        inputHint: '뜻을 적어요',
        questions: [
          WordTypingQuestion(wordId: 'w1', prompt: 'resorbent', answer: '흡수제'),
          WordTypingQuestion(wordId: 'w2', prompt: 'shawl', answer: '어깨걸이'),
        ],
      ),
    );
    const top = 411 - _keyboard;
    tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final key in [
      'close-word-game',
      'word-game-prompt',
      'word-game-input',
      'word-game-give-up',
      'word-game-next',
    ]) {
      _seen(tester, key, bottom: top);
    }
    // 자판이 올라오는 동안 칸이 새로 만들어지면 초점을 잃는다.
    expect(tester.testTextInput.hasAnyClients, isTrue);

    await tester.enterText(
        find.byKey(const ValueKey('word-game-input')), '모르는 말');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pumpAndSettle();
    _seen(tester, 'word-game-feedback', bottom: top);
    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pumpAndSettle();
    expect(find.text('shawl'), findsOneWidget);
    _seen(tester, 'word-game-prompt', bottom: top);
    _seen(tester, 'word-game-input', bottom: top);
  });
}
