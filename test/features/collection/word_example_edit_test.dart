// 이미 만든 단어도 예문을 더하거나 고칠 수 있다(5차 338, 사용자 요청).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('예문을 고치면 그 자리만 바뀐다', () async {
    await MyWordStore.add('guest',
        language: '영어', word: 'huge', example: '첫 예문');
    final word = (await MyWordStore.loadFor('guest', '영어')).single;
    await MyWordStore.addExample(
        'guest', word.id, const WordExample(text: '둘째 예문'));

    final ok = await MyWordStore.updateExample('guest', word.id, 0,
        const WordExample(text: '고친 예문', translation: '뜻'));
    expect(ok, isTrue);

    final after = (await MyWordStore.loadFor('guest', '영어')).single;
    expect(after.examples.map((e) => e.text), ['고친 예문', '둘째 예문']);
    expect(after.examples.first.translation, '뜻');
  });

  test('빈 예문이나 없는 자리는 고치지 않는다', () async {
    await MyWordStore.add('guest',
        language: '영어', word: 'huge', example: '첫 예문');
    final word = (await MyWordStore.loadFor('guest', '영어')).single;

    expect(
        await MyWordStore.updateExample(
            'guest', word.id, 0, const WordExample(text: '   ')),
        isFalse);
    expect(
        await MyWordStore.updateExample(
            'guest', word.id, 3, const WordExample(text: '밖')),
        isFalse);
    expect(
        await MyWordStore.updateExample(
            'guest', '없는-단어', 0, const WordExample(text: '밖')),
        isFalse);

    final after = (await MyWordStore.loadFor('guest', '영어')).single;
    expect(after.examples.single.text, '첫 예문');
  });

  test('예문을 더하고 고치는 길은 고치기 한 창에 있다(5차 469)', () {
    // 전에는 상세에 '예문 넣기'와 예문마다 고치기·빼기가 따로 있었다.
    // 뜻·발음·유의어까지 한 창에서 손보게 되면서 그 창으로 모았다.
    final detail = File(
            'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    expect(detail, contains("ValueKey('edit-word')"));
    expect(detail, contains("ValueKey('edit-word-example-\$index')"));

    final sheet = File(
            'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    for (final key in [
      "ValueKey('edit-word-meaning-input')",
      "ValueKey('edit-word-pronunciation-input')",
      "ValueKey('edit-word-synonym-add')",
      "ValueKey('edit-word-example-add')",
      "ValueKey('edit-word-save')",
    ]) {
      expect(sheet, contains(key), reason: key);
    }
    expect(sheet, contains('MyWordStore.saveEdits('));
  });

  testWidgets('단어를 처음 만들 때도 예문 뜻을 적을 수 있다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AddWordSheet(
          accountId: 'guest',
          language: '영어',
          assist: _SilentAssist(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('word-input')), 'huge');
    // 칸이 바닥의 저장 줄 아래에 깔리면 enterText가 앞 칸에 적는다.
    await tester
        .ensureVisible(find.byKey(const ValueKey('word-example-meaning-0')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('word-example-0')), 'It is huge.');
    await tester.enterText(
        find.byKey(const ValueKey('word-example-meaning-0')), '엄청 커요.');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('save-word')));
    await tester.tap(find.byKey(const ValueKey('save-word')));
    await tester.pumpAndSettle();

    final saved = (await MyWordStore.loadFor('guest', '영어')).single;
    expect(saved.examples.single.text, 'It is huge.');
    expect(saved.examples.single.translation, '엄청 커요.');
  });

  // 예문 칸의 ×는 묻지 않고 바로 지운다. 잘못 누르면 자동으로 받은 예문이
  // 사라졌고 다시 받으려면 오늘 몫이 또 줄었다(12-29).
  group('지운 예문 되돌리기', () {
    final undo = find.byKey(const ValueKey('undo-remove-example'));

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    String text(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    testWidgets('단어 고치기: 지운 자리로 뜻과 문장 연결까지 돌아온다', (tester) async {
      await MyWordStore.add('guest', language: '영어', word: 'huge');
      final id = (await MyWordStore.loadFor('guest', '영어')).single.id;
      for (final example in const [
        WordExample(text: '하나', translation: '뜻1', sourceSentenceId: 's1'),
        WordExample(text: '둘', translation: '뜻2', sourceSentenceId: 's2'),
        WordExample(text: '셋', translation: '뜻3'),
      ]) {
        await MyWordStore.addExample('guest', id, example);
      }
      final word = (await MyWordStore.loadFor('guest', '영어')).single;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WordEditSheet(
                word: word, accountId: 'guest', assist: _SilentAssist()),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(undo, findsNothing);

      await tap(
          tester, find.byKey(const ValueKey('edit-word-example-remove-1')));
      expect(text(tester, 'edit-word-example-1'), '셋');
      // 지운 자리, 곧 첫 예문과 셋째 예문 사이에 있다.
      double y(Finder f) => tester.getCenter(f).dy;
      expect(y(undo),
          greaterThan(y(find.byKey(const ValueKey('edit-word-example-0')))));
      expect(y(undo),
          lessThan(y(find.byKey(const ValueKey('edit-word-example-1')))));

      await tap(tester, undo);
      expect(undo, findsNothing);
      expect([for (var i = 0; i < 3; i++) text(tester, 'edit-word-example-$i')],
          ['하나', '둘', '셋']);
      expect(text(tester, 'edit-word-example-meaning-1'), '뜻2');

      await tester.enterText(
          find.byKey(const ValueKey('edit-word-meaning-input')), '큰');
      await tap(tester, find.byKey(const ValueKey('edit-word-save')));
      final after = (await MyWordStore.loadFor('guest', '영어')).single;
      expect(after.examples.map((e) => e.sourceSentenceId), ['s1', 's2', '']);
    });

    testWidgets('단어 추가: 적은 예문만 되돌리고, 빈 칸을 지우면 줄을 두지 않는다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AddWordSheet(
              accountId: 'guest', language: '영어', assist: _SilentAssist()),
        ),
      ));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('add-word-example')));
      await tap(tester, find.byKey(const ValueKey('remove-word-example-1')));
      expect(undo, findsNothing);

      await tap(tester, find.byKey(const ValueKey('add-word-example')));
      await tester.ensureVisible(find.byKey(const ValueKey('word-example-0')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('word-example-0')), 'It is huge.');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('remove-word-example-0')));
      expect(text(tester, 'word-example-0'), '');

      await tap(tester, undo);
      expect(text(tester, 'word-example-0'), 'It is huge.');
      expect(text(tester, 'word-example-1'), '');
      expect(undo, findsNothing);
    });
  });
}

/// 뜻 채우기를 부르지 않는 가짜(이 테스트는 서버를 쓰지 않는다).
class _SilentAssist implements SentenceAssist {
  @override
  int? get remainingToday => 0;
  @override
  int? get dailyLimit => 0;

  @override
  int? get examplesRemainingToday => null;

  @override
  int? get exampleDailyLimit => null;

  @override
  int? get maxExamplesPerWord => null;

  @override
  int? get exampleCredits => null;

  @override
  int? get assistCredits => null;
  @override
  Future<void> refreshUsage() async {}
  @override
  Future<SentenceSuggestion> suggest(
          {required String language, required String text}) async =>
      const SentenceSuggestion(translation: '', pronunciation: '');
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
  }) async =>
      const WordSuggestion();
}
