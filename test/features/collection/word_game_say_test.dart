// 답한 뒤에 그 단어(빈칸 문제는 예문)를 들을 수 있다(2026-12-11).
//
// 듣기 단추는 답하기 전에는 보이지도 눌리지도 않고, 답한 뒤에 누르면 그 글을
// 읽는다. 읽는 기능은 처음 누를 때 만든다 - 누르기 전에는 소리 쪽을 건드리지
// 않는다. 들려줄 글이 없는 문제(듣고 고르기)에는 단추가 없다.
//
// 실행: flutter test test/features/collection/word_game_say_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

const _questions = [
  WordGameQuestion(
      wordId: 'a',
      prompt: 'nervous',
      choices: ['긴장한', '일정'],
      answerIndex: 0,
      say: 'nervous'),
  WordGameQuestion(
      wordId: 'b',
      prompt: 'schedule',
      choices: ['긴장한', '일정'],
      answerIndex: 1,
      say: 'schedule'),
];

void main() {
  const channel = MethodChannel('flutter_tts');
  late List<MethodCall> calls;
  List<String> spoken() => [
        for (final call in calls)
          if (call.method == 'speak') '${call.arguments}',
      ];
  List<String> languages() => [
        for (final call in calls)
          if (call.method == 'setLanguage') '${call.arguments}',
      ];

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  final say = find.byKey(const ValueKey('word-game-say'));
  Future<void> pump(WidgetTester tester, Widget sheet) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: sheet)));
  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  group('고르는 게임', () {
    const sheet = WordGamePlaySheet(
        title: '뜻 고르기', questions: _questions, language: '일본어');

    testWidgets('답하기 전에는 눌리지 않고, 소리 쪽을 건드리지도 않는다', (tester) async {
      await pump(tester, sheet);
      await tester.tap(say, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
    });

    testWidgets('답한 뒤에 누르면 그 단어를 그 언어로 읽는다', (tester) async {
      await pump(tester, sheet);
      await tapKey(tester, 'word-game-choice-0');
      expect(calls, isEmpty, reason: '답하기만 해서는 읽지 않는다');

      await tester.tap(say);
      await tester.pumpAndSettle();
      expect(spoken(), ['nervous']);
      expect(languages(), ['ja-JP']);

      // 다시 누르면 또 읽는다.
      await tester.tap(say);
      await tester.pumpAndSettle();
      expect(spoken(), ['nervous', 'nervous']);
    });

    testWidgets('문제가 바뀌면 그 문제의 단어를 읽는다', (tester) async {
      await pump(tester, sheet);
      await tapKey(tester, 'word-game-choice-0');
      await tester.tap(say);
      await tester.pumpAndSettle();
      int stops() => calls.where((call) => call.method == 'stop').length;
      final stopsBefore = stops();
      await tapKey(tester, 'word-game-next');
      await tester.pumpAndSettle();
      expect(stops(), greaterThan(stopsBefore), reason: '넘어가면 읽던 것을 멈춘다');

      await tester.tap(say, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(spoken(), ['nervous'], reason: '새 문제는 답하기 전이라 눌리지 않는다');

      await tapKey(tester, 'word-game-choice-1');
      await tester.tap(say);
      await tester.pumpAndSettle();
      expect(spoken(), ['nervous', 'schedule']);
    });

    testWidgets('들려줄 글이 없는 문제에는 단추가 없다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(title: '뜻 고르기', questions: [
            WordGameQuestion(
                wordId: 'a',
                prompt: 'nervous',
                choices: ['긴장한', '일정'],
                answerIndex: 0),
          ]));
      await tapKey(tester, 'word-game-choice-0');
      expect(say, findsNothing);
    });
  });

  testWidgets('쓰는 게임: 답을 매긴 뒤에 누르면 그 단어를 읽는다', (tester) async {
    await pump(
        tester,
        const WordTypingSheet(
          title: '스펠링 쓰기',
          inputHint: '단어를 적어요',
          spelling: true,
          language: '영어',
          questions: [
            WordTypingQuestion(
                wordId: 'a', prompt: '긴장한', answer: 'nervous', say: 'nervous'),
          ],
        ));
    await tester.tap(say, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, isEmpty, reason: '답을 매기기 전에는 눌리지 않는다');

    await tapKey(tester, 'word-game-give-up');
    await tester.tap(say);
    await tester.pumpAndSettle();
    expect(spoken(), ['nervous']);
    expect(languages(), ['en-US']);
  });
}
