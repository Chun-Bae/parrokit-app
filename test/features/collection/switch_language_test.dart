// 배우는 언어를 잘못 고른 채 담은 사람(12-26, 손님 눈 목록 33 '트2').
//
// 영어를 고른 채 일본어를 적어도 아무 말이 없어, 영어 목소리로 읽고 영어 복습에
// 섞였다. 적은 글이 고른 언어와 다르면 그 언어로 바꾸는 단추를 띄운다.
//
// 실행: flutter test test/features/collection/switch_language_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'word_collection_test.dart' show FakeAssist;

/// 어느 언어로 물었는지 적어 둔다.
class _AsksLanguage extends FakeAssist {
  String? asked;

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async {
    asked = language;
    return const SentenceComplete(pronunciation: '미즈');
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
  });

  group('likelyLanguages', () {
    test('고른 언어와 맞으면 비어 있다', () {
      expect(likelyLanguages('See you at noon.', language: '영어'), isEmpty);
      expect(likelyLanguages('水をください。', language: '일본어'), isEmpty);
      expect(likelyLanguages('请给我水。', language: '중국어'), isEmpty);
      expect(likelyLanguages('', language: '영어'), isEmpty);
      expect(likelyLanguages('123 😀', language: '일본어'), isEmpty);
    });

    test('다르면 그 언어를 준다', () {
      expect(likelyLanguages('水をください。', language: '영어'), ['일본어']);
      expect(likelyLanguages('水をください。', language: '중국어'), ['일본어']);
      expect(likelyLanguages('See you at noon.', language: '일본어'), ['영어']);
      expect(likelyLanguages('apple', language: '중국어'), ['영어']);
    });

    test('한자만 있으면 둘 다 주고, 이미 고른 것은 의심하지 않는다', () {
      expect(likelyLanguages('了解', language: '영어'), ['중국어', '일본어']);
      expect(likelyLanguages('了解', language: '일본어'), isEmpty);
      expect(likelyLanguages('了解', language: '중국어'), isEmpty);
      // 중국어에만 쓰는 글자가 있으면 고민할 것이 없다(하3, 12-27).
      expect(likelyLanguages('请给我水', language: '일본어'), ['중국어']);
      expect(likelyLanguages('你好', language: '영어'), ['중국어']);
      // 약자는 일본어에서도 쓴다.
      expect(likelyLanguages('国会', language: '일본어'), isEmpty);
    });

    test('다른 글자가 조금 섞였거나 뜻을 적는 중이면 그대로 둔다', () {
      expect(likelyLanguages('LINEで連絡してください。', language: '일본어'), isEmpty);
      expect(likelyLanguages('He said "ありがとう" and left early.', language: '영어'),
          isEmpty);
      expect(likelyLanguages('물 좀 주세요', language: '일본어'), isEmpty);
      expect(likelyLanguages('OK', language: '일본어'), isEmpty);
    });
  });

  test('파일은 줄마다 가리고, 한자만 있는 줄은 다른 줄을 보고 정한다', () {
    expect(guessLanguages(['水をください。', '了解', 'Hello there'], language: '영어'),
        ['일본어', '일본어', '영어']);
    expect(
        guessLanguages(['你好', 'Hello there'], language: '영어'), ['중국어', '영어']);
    expect(guessLanguages(['123'], language: '일본어'), ['일본어']);
  });

  // 배우는 언어와 다른 언어의 영상에서 단어를 담는 사람(손님 눈 목록 40 '카3').
  group('한자만 있는 줄은 다른 줄들을 보고 정한다', () {
    test('중국어를 고른 채 일본어 영상을 보면 일본어로', () {
      expect(guessLanguages(['今日は何をしますか。', '大丈夫？'], language: '중국어'),
          ['일본어', '일본어']);
    });

    test('일본어를 고른 채 중국어 영상을 보면 중국어로', () {
      const lines = ['我想明天去北京看朋友。', '你能帮我一下吗？', '他在图书馆学习汉语。'];
      expect(guessLanguages(lines, language: '일본어'), ['중국어', '중국어', '중국어']);
    });

    test('짧은 한자 낱말 목록은 고른 언어 그대로', () {
      final words = [
        for (var i = 0; i < 20; i++) ['学校', '先生', '電話', '一期一会'][i % 4]
      ];
      expect(guessLanguages(words, language: '일본어').toSet(), {'일본어'});
      expect(guessLanguages(words, language: '중국어').toSet(), {'중국어'});
      expect(guessLanguages(['了解'], language: '일본어'), ['일본어']);
      // 짧은 목록이어도 중국어에만 쓰는 글자가 하나 있으면 함께 중국어다.
      expect(guessLanguages(['谢谢', '了解'], language: '일본어').toSet(), {'중국어'});
    });

    test('중국어 파일에 일본어가 조금 섞였으면 한자 줄은 중국어 그대로', () {
      expect(guessLanguages(['你好', '谢谢', 'ありがとう'], language: '중국어'),
          ['중국어', '중국어', '일본어']);
    });
  });

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder chip(String language) =>
      find.byKey(ValueKey('switch-language-$language'));

  testWidgets('문장 추가: 단추를 누르면 그 언어로 바뀌고 단추는 사라진다', (tester) async {
    AddedSentence? added;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => added = await Navigator.of(context)
              .push<AddedSentence>(MaterialPageRoute(
                  builder: (_) =>
                      const Scaffold(body: AddSentenceScreen(language: '영어')))),
          child: const Text('열기'),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), 'See you.');
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), '水をください。');
    await tester.pumpAndSettle();
    expect(find.text('일본어로 바꾸기'), findsOneWidget);
    await tapVisible(tester, chip('일본어'));
    expect(chip('일본어'), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('sentence-translation')), '물 주세요.');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.widgetWithText(FilledButton, '추가'));
    expect(added?.language, '일본어');
    expect(added?.text, '水をください。');
  });

  testWidgets('단어 추가: 한자만 적으면 중국어와 일본어를 묻고 고른 쪽에 담는다', (tester) async {
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    unawaited(addWordFlow(page, accountId: 'guest', language: '영어'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('word-input')), '了解');
    await tester.pumpAndSettle();
    expect(chip('중국어'), findsOneWidget);
    await tapVisible(tester, chip('일본어'));
    expect(chip('중국어'), findsNothing);
    await tapVisible(tester, find.byKey(const ValueKey('save-word')));
    final word = (await MyWordStore.load('guest')).single;
    expect((word.word, word.language), ('了解', '일본어'));
    expect(find.text('일본어 단어에 저장했어요.'), findsOneWidget);
  });

  group('이미 담은 것', () {
    Widget list({Future<Uint8List> Function(Uri)? fetcher}) => MaterialApp(
          home: Scaffold(
            body: SentenceCollectionPreview(
              repository: FirestoreSharedSentenceRepository(
                  firestore: FakeFirebaseFirestore()),
              urlFetcher: fetcher,
            ),
          ),
        );

    testWidgets('문장 고치기에서 옮기면 어디로 갔는지 말하고 같은 id로 남는다', (tester) async {
      await MySentenceStore.add('guest',
          language: '영어', text: '水をください。', translation: '물 주세요.');
      final before = (await MySentenceStore.load('guest')).single;
      await tester.pumpWidget(list());
      await tester.pumpAndSettle();
      await tester.tap(find.text('水をください。'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('edit-sentence')));
      await tapVisible(tester, chip('일본어'));
      await tapVisible(
          tester, find.byKey(const ValueKey('save-sentence-edit')));
      expect(find.text('일본어로 옮겼어요.'), findsOneWidget);
      expect(find.text('문장을 고쳤어요.'), findsNothing);
      final after = (await MySentenceStore.load('guest')).single;
      expect((after.id, after.language), (before.id, '일본어'));
    });

    testWidgets('고치는 창의 생성은 바꾼 언어로 묻는다', (tester) async {
      await MySentenceStore.add('guest',
          language: '영어', text: '水', translation: '물');
      final assist = _AsksLanguage();
      final sentence = (await MySentenceStore.load('guest')).single;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceEditDialog(sentence: sentence, assist: assist)),
      ));
      await tester.pumpAndSettle();
      await tapVisible(tester, chip('일본어'));
      await tapVisible(
          tester, find.byKey(const ValueKey('edit-sentence-fill')));
      expect(assist.asked, '일본어');
    });

    testWidgets('단어 고치기에도 같은 단추가 있다', (tester) async {
      await MyWordStore.add('guest', language: '일본어', word: 'apple');
      final word = (await MyWordStore.load('guest')).single;
      late BuildContext page;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (context) {
          page = context;
          return const SizedBox.expand();
        })),
      ));
      unawaited(showWordDetails(page, word: word, accountId: 'guest'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('edit-word')));
      await tapVisible(tester, chip('영어'));
      await tapVisible(tester, find.byKey(const ValueKey('edit-word-save')));
      expect((await MyWordStore.load('guest')).single.language, '영어');
      expect(find.text('영어로 옮겼어요.'), findsOneWidget);

      // 고친 뒤 지우고 되돌리면 고친 것으로 돌아온다.
      await tapVisible(tester, find.text('단어 지우기'));
      await tapVisible(tester, find.byKey(const ValueKey('delete-word-ok')));
      await tapVisible(tester, find.text('되돌리기'));
      expect((await MyWordStore.load('guest')).single.language, '영어');
    });

    testWidgets('언어 칸이 없는 파일은 글자를 보고 담는다', (tester) async {
      await tester.pumpWidget(list(
        fetcher: (_) async => Uint8List.fromList(
            utf8.encode('문장,뜻\n水をください。,물 주세요\nSee you soon,곧 봐요\n')),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('문장 관리'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('문장 가져오기'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('url-import-input')),
          'https://example.com/sentences.csv');
      await tester.tap(find.byKey(const ValueKey('url-import-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pumpAndSettle();
      final saved = await MySentenceStore.load('guest');
      expect({for (final s in saved) s.text: s.language},
          {'水をください。': '일본어', 'See you soon': '영어'});
    });
  });
}
