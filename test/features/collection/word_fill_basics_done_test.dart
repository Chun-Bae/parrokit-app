// 뜻과 발음을 이미 적어 둔 단어에서 '뜻·발음 생성'을 눌러도 아무 일이
// 없던 것(5차 525).
//
// _fillBasics는 둘 다 차 있으면 서버를 부르지 않고 돌아선다(한도를 아끼려는
// 것이라 맞다). 그런데 단추는 파랗게 켜진 채였고 까닭은 시트 맨 아래
// _notice에만 적혀서, 예문 칸을 다 지나 내려가야 보였다. 기기에서 세 번
// 눌러 보고서야 알았다. 506·515·519에서 고친 것과 같은 결함이다.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingAssist implements SentenceAssist {
  _CountingAssist(
      [this.reply =
          const WordSuggestion(translation: '경향', pronunciation: '트렌드')]);

  /// 서버가 돌려줄 답.
  final WordSuggestion reply;
  int calls = 0;

  /// 마지막으로 서버에 보낸 낱말.
  String? lastWord;

  @override
  int? get remainingToday => 3;
  @override
  int? get dailyLimit => 3;
  @override
  int? get examplesRemainingToday => 5;
  @override
  int? get exampleDailyLimit => 5;
  @override
  int? get maxExamplesPerWord => 3;

  @override
  int? get exampleCredits => null;

  @override
  int? get assistCredits => null;
  @override
  Future<void> refreshUsage() async {}
  @override
  Future<SentenceSuggestion> suggest(
          {required String language, required String text}) async =>
      const SentenceSuggestion();
  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async =>
      const SentenceComplete();

  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async {
    calls++;
    lastWord = word;
    return reply;
  }
}

Future<MyWord> _addWord(
    {String meaning = '', String pronunciation = ''}) async {
  await MyWordStore.add('guest',
      language: '영어',
      word: 'trend',
      meaning: meaning,
      pronunciation: pronunciation);
  return (await MyWordStore.loadFor('guest', '영어')).single;
}

Future<void> _open(
    WidgetTester tester, MyWord word, SentenceAssist assist) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: WordEditSheet(word: word, accountId: 'guest', assist: assist),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// 뜻·발음 단추 아래 말. 막힌 까닭이 없으면 줄이 없다(2026-12-09).
String? _hint(WidgetTester tester) {
  final found = find.byKey(const ValueKey('edit-word-autofill-hint'));
  return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 전에는 꺼진 단추와 까닭 한 줄이 늘 자리를 차지했다(12-29 아이폰).
  testWidgets('둘 다 차 있으면 단추가 없고, 칸을 비우면 나타나 그대로 남는다', (tester) async {
    final word = await _addWord(meaning: '경향', pronunciation: '트렌드');
    final assist = _CountingAssist();
    await _open(tester, word, assist);
    final fill = find.byKey(const ValueKey('edit-word-fill'));
    final usage = find.byKey(const ValueKey('edit-word-assist-usage'));

    expect(_hint(tester), isNull);
    expect(fill, findsNothing);
    expect(usage, findsNothing);
    expect(
        find.byKey(const ValueKey('edit-word-examples-usage')), findsOneWidget);

    final sound = find.byKey(const ValueKey('edit-word-pronunciation-input'));
    await tester.enterText(sound, '');
    await tester.pumpAndSettle();
    expect(usage, findsOneWidget);
    expect(tester.widget<FilledButton>(fill).onPressed, isNotNull);

    // 다시 적어도 사라지지 않는다. 사라지면 적던 칸이 움직인다.
    await tester.enterText(sound, '트');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(fill).onPressed, isNull);
    expect(_hint(tester), wordFillBasicsDoneHint);
    expect(assist.calls, 0);
  });

  // 단어는 재료가 낱말 하나뿐이라 뜻과 발음이 어긋날 자리가 없다. 한쪽만
  // 비어 있으면 그것을 채운다(5차 557, 사용자 결정).
  testWidgets('한쪽만 비어 있으면 아직 채울 수 있다', (tester) async {
    final word = await _addWord(meaning: '경향');
    await _open(tester, word, _CountingAssist());

    expect(_hint(tester), isNull);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('edit-word-fill')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('둘 다 비어 있으면 채울 수 있다', (tester) async {
    final word = await _addWord();
    await _open(tester, word, _CountingAssist());

    expect(_hint(tester), isNull);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('edit-word-fill')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('채우고 나면 그 자리에서 단추가 꺼진다', (tester) async {
    final word = await _addWord();
    final assist = _CountingAssist();
    await _open(tester, word, assist);

    expect(_hint(tester), isNull);
    await tester.tap(find.byKey(const ValueKey('edit-word-fill')));
    await tester.pumpAndSettle();

    expect(assist.calls, 1);
    expect(_hint(tester), wordFillBasicsDoneHint);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('edit-word-fill')))
          .onPressed,
      isNull,
      reason: '한 번 채우면 끝이다. 또 누르면 한도만 쓴다',
    );
  });

  // 서버가 뜻·발음 칸을 비워 보냈을 때(정리 잡 반복 854). 다른 테스트는 둘 다
  // 채운 답만 받아서, 빈 답의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면
  // 아무것도 못 받았는데 뜻·발음 칸에 'x'가 들어가고 '받지 못했어요'가 안 뜬다.
  testWidgets('서버가 뜻·발음을 안 보내면 칸을 비워 두고 받지 못했다고 한다', (tester) async {
    final word = await _addWord();
    final assist = _CountingAssist(const WordSuggestion());
    await _open(tester, word, assist);

    await tester.tap(find.byKey(const ValueKey('edit-word-fill')));
    await tester.pumpAndSettle();

    expect(assist.calls, 1);
    String field(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    expect(field('edit-word-meaning-input'), '');
    expect(field('edit-word-pronunciation-input'), '');
    expect(find.text('받지 못했어요. 잠시 뒤 다시 해 주세요.'), findsOneWidget);
  });

  // 빈칸만 든 칸(정리 잡 반복 889). 다른 테스트는 빈 칸('')과 깨끗한 답만 봐서,
  // 채우기 쪽 `.trim()` 열 곳을 하나씩 빼도 통과했다 - 그러면 빈칸만 든 뜻·발음을
  // 적은 것으로 보아 단추가 막히거나 채우지 않고, 서버에 ' trend '를 보내고,
  // 서버 답의 빈칸이 칸에 그대로 들어간다.
  testWidgets('빈칸만 든 뜻·발음은 빈 칸으로 보고, 보내고 받는 값의 빈칸을 뗀다', (tester) async {
    final word = await _addWord();
    final assist = _CountingAssist(
        const WordSuggestion(translation: ' 경향 ', pronunciation: '  트렌드 '));
    await _open(tester, word, assist);

    Future<void> type(String key, String text) =>
        tester.enterText(find.byKey(ValueKey(key)), text);
    await type('edit-word-word-input', '  trend ');
    await type('edit-word-meaning-input', '   ');
    await type('edit-word-pronunciation-input', '  ');
    await tester.pumpAndSettle();
    expect(_hint(tester), isNull);

    await tester.tap(find.byKey(const ValueKey('edit-word-fill')));
    await tester.pumpAndSettle();

    expect(assist.calls, 1);
    expect(assist.lastWord, 'trend');
    String field(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    expect(field('edit-word-meaning-input'), '경향');
    expect(field('edit-word-pronunciation-input'), '트렌드');
  });

  // 한쪽만 빈칸뿐일 때(정리 잡 반복 889). 위 테스트는 둘 다 빈칸이라 `&&`의 한쪽
  // `.trim()`만 빼도 판단이 같았다. 한쪽을 적어 두면 다른 쪽 빈칸이 '찼다'로
  // 보이는지 갈린다.
  for (final (blank, filled, filledText) in [
    ('edit-word-meaning-input', 'edit-word-pronunciation-input', '트렌드'),
    ('edit-word-pronunciation-input', 'edit-word-meaning-input', '경향'),
  ]) {
    testWidgets('한쪽이 빈칸뿐이면 아직 채울 수 있다($blank)', (tester) async {
      final word = await _addWord();
      final assist = _CountingAssist();
      await _open(tester, word, assist);

      await tester.enterText(find.byKey(ValueKey(filled)), filledText);
      await tester.enterText(find.byKey(ValueKey(blank)), '   ');
      await tester.pumpAndSettle();
      expect(_hint(tester), isNull);

      await tester.tap(find.byKey(const ValueKey('edit-word-fill')));
      await tester.pumpAndSettle();
      expect(assist.calls, 1);
    });
  }

  testWidgets('손으로 적어 넣어도 단추가 꺼진다', (tester) async {
    final word = await _addWord(meaning: '경향');
    await _open(tester, word, _CountingAssist());

    await tester.enterText(
        find.byKey(const ValueKey('edit-word-pronunciation-input')), '트렌드');
    await tester.pumpAndSettle();

    expect(_hint(tester), wordFillBasicsDoneHint);
  });
}
