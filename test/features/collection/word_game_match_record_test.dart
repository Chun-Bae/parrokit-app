// 카드 짝 맞추기를 들머리(`openWordGames`)로 열면 지난 가장 빠른 기록과 견주고,
// 새로 세운 기록을 기기에 적어 둔다(2026-12-11).
//
// 실행: flutter test test/features/collection/word_game_match_record_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_match_record.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 게임은 단어 10개부터 할 수 있다.
final _words = [
  for (var i = 0; i < 10; i++)
    MyWord(id: 'w$i', language: '영어', word: 'word$i', meaning: '뜻$i'),
];

void main() {
  final key = WordMatchRecordStore.keyOf(
      accountId: 'me', language: '영어', pairs: wordMatchPairCount);

  /// 들머리로 짝 맞추기를 열어 놓인 카드를 모두 짝짓는다.
  Future<void> playMatch(WidgetTester tester) async {
    // 카드 열두 장이 한 화면에 다 놓이게 한다(가려진 칸은 그려지지 않는다).
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWordGames(context,
                accountId: 'me',
                words: _words,
                reviews: const {},
                language: '영어'),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(ValueKey('word-game-${WordGame.matchCards.name}')));
    await tester.pumpAndSettle();
    var paired = 0;
    for (final word in _words) {
      if (find.text(word.word).evaluate().isEmpty) continue;
      await tester.tap(find.text(word.word));
      await tester.pump();
      await tester.tap(find.text(word.meaning));
      await tester.pump();
      paired++;
    }
    expect(paired, wordMatchPairCount);
    await tester.pumpAndSettle();
  }

  String note(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('word-game-result-note')))
      .data!;

  testWidgets('처음 판의 기록을 적어 둔다. 견줄 것이 없어 기록 말은 없다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await playMatch(tester);
    expect(note(tester), isNot(contains('최고')));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(key), isNotNull);
  });

  testWidgets('적어 둔 기록보다 빠르면 최고 기록이라 하고 새 기록을 적는다', (tester) async {
    SharedPreferences.setMockInitialValues({key: 9999});
    await playMatch(tester);
    expect(note(tester), contains('최고 기록'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(key), lessThan(9999));
  });

  testWidgets('적어 둔 기록보다 느리면 그 기록을 보여 주고 그대로 둔다', (tester) async {
    // 0초보다 빠를 수는 없다.
    SharedPreferences.setMockInitialValues({key: 0});
    await playMatch(tester);
    expect(note(tester), contains('최고 0초'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(key), 0);
  });

  testWidgets('다른 언어의 기록과는 견주지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      WordMatchRecordStore.keyOf(
          accountId: 'me', language: '일본어', pairs: wordMatchPairCount): 0,
    });
    await playMatch(tester);
    expect(note(tester), isNot(contains('최고')));
  });
}
