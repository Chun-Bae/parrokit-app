// 영어와 일본어를 번갈아 배우는 사람이 단어·문장을 담을 때(손님 눈 목록 25
// '커2', 12-25).
//
// 단어 추가는 어느 언어에 담는지 보이지 않아, 일본어를 보던 채 적은 영어 단어가
// 일본어에 들어갔다. 문장은 다른 언어를 골라 담아도 '내 문장에 저장했어요'라고만
// 하고 목록은 그대로였다.
//
// 실행: flutter test test/features/collection/add_word_language_test.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'word_collection_test.dart' show FakeAssist;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  final picker = find.byKey(const ValueKey('add-word-language'));

  Future<BuildContext> page(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    return page;
  }

  Future<void> pick(WidgetTester tester, String language) async {
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text(language).last);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, String word) async {
    await tester.enterText(find.byKey(const ValueKey('word-input')), word);
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('save-word'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('단어 추가에서 언어를 보고 바꿔 담는다', (tester) async {
    final context = await page(tester);
    unawaited(addWordFlow(context, accountId: 'guest', language: '일본어'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: picker, matching: find.text('일본어')),
        findsOneWidget);
    await pick(tester, '영어');
    await save(tester, 'apple');
    final words = await MyWordStore.load('guest');
    expect([for (final w in words) (w.word, w.language)], [('apple', '영어')]);
    expect(find.text('영어 단어에 저장했어요.'), findsOneWidget,
        reason: '보던 목록에는 안 보이니 어디 갔는지 말한다');
  });

  // 목록 맨 위에 바로 보이므로 말하지 않는다(군더더기 덜기, 12-29).
  testWidgets('보던 언어에 담으면 말없이 목록에 들었다고만 넘긴다', (tester) async {
    final context = await page(tester);
    var listed = 0;
    unawaited(addWordFlow(context,
        accountId: 'guest', language: '일본어', onListed: () => listed++));
    await tester.pumpAndSettle();
    await save(tester, 'ringo');
    expect((await MyWordStore.load('guest')).single.language, '일본어');
    expect(listed, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  // '문장에서'나 뜻 없는 단어를 보다가 담으면, 저장했다는데 목록에는 없었다.
  for (final (from, to) in [
    ('문장에서', allSentenceTopics),
    (wordNoMeaningLabel, allSentenceTopics),
    (wordAddedByHandChip, wordAddedByHandChip),
    (allSentenceTopics, allSentenceTopics),
  ]) {
    testWidgets("'$from'을 보다 담으면 '$to'에서 보인다", (tester) async {
      final context = await page(tester);
      final chip = ValueNotifier(from);
      addTearDown(chip.dispose);
      unawaited(
          addWordFlow(context, accountId: 'guest', language: '영어', chip: chip));
      await tester.pumpAndSettle();
      await save(tester, 'apple');
      expect(chip.value, to);
    });
  }

  testWidgets('같은 단어는 고른 언어에서 찾는다', (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'pan', meaning: '팬');
    final context = await page(tester);
    unawaited(addWordFlow(context, accountId: 'guest', language: '일본어'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'pan');
    await tester.tap(find.byKey(const ValueKey('word-meaning')));
    await tester.pumpAndSettle();
    expect(find.text('이미 있는 단어예요. 불러오시겠어요?'), findsNothing, reason: '일본어에는 없다');
    await pick(tester, '영어');
    final button = find.byKey(const ValueKey('save-word'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: '영어에 이미 있어 새로 저장할지 묻는다');
  });

  testWidgets('적다 만 단어는 고른 언어까지 되살아난다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'write_draft.word.일본어': jsonEncode({
        'accountId': 'guest',
        'draft': {
          'opened': '/',
          'language': '영어',
          'loadedId': null,
          'word': 'apple',
          'meaning': '',
          'pronunciation': '',
          'synonyms': <String>[],
          'examples': [
            {'text': '', 'translation': '', 'source': ''}
          ],
        },
      }),
    });
    final context = await page(tester);
    unawaited(addWordFlow(context, accountId: 'guest', language: '일본어'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(of: picker, matching: find.text('영어')), findsOneWidget);
    await save(tester, 'apple');
    expect((await MyWordStore.load('guest')).single.language, '영어');
    expect(find.text('영어 단어에 저장했어요.'), findsOneWidget);
  });

  testWidgets('문장에서 연 단어는 그 문장의 언어라 고르지 않는다', (tester) async {
    await page(tester);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: AddWordSheet(
          accountId: 'guest',
          language: '일본어',
          initialWord: '駅',
          example: '駅はどこですか?',
          sourceSentenceId: 's1',
          assist: FakeAssist(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('단어 추가'), findsOneWidget);
    expect(picker, findsNothing);
  });

  test('문장을 다른 언어로 담으면 어느 언어인지 말한다', () {
    String message(bool added, String language) =>
        sentenceAddedMessage(added: added, language: language, current: '일본어');
    expect(message(true, '일본어'), sentenceSavedToMineMessage);
    expect(message(false, '일본어'), sentenceAlreadySavedMessage);
    expect(message(true, '영어'), '영어 문장에 저장했어요.');
    expect(message(false, '영어'), '영어 문장에 이미 있어요.');
  });
}
