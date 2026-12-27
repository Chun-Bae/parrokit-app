// 같은 문장을 두 번 담는 사람(12-26, 손님 눈 목록 33 '프2').
//
// 전에는 뜻까지 적고 '추가'를 눌러야 '이미 있는 문장이에요'가 떴고, 새로 적은 뜻은
// 버려졌다. 홈에서는 그 말조차 없었다. 끝의 마침표나 대문자 하나만 달라도 따로
// 담겨 연습 기록이 갈라졌다. 단어 추가처럼 저장해 둔 것을 불러올지 묻는다.
//
// 실행: flutter test test/features/home/add_sentence_duplicate_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../collection/word_collection_test.dart' show FakeAssist;

class _CountingAssist extends FakeAssist {
  int asked = 0;

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async {
    asked++;
    return const SentenceComplete(translation: '생성한 뜻', pronunciation: '생성');
  }
}

typedef _Result = ({AddedSentence sentence, bool added, bool updated});

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    await MySentenceStore.add('guest',
        language: '영어',
        text: 'See you at noon',
        translation: '정오에 봐요',
        pronunciation: '씨 유');
  });

  final textField = find.byKey(const ValueKey('sentence-text'));
  final meaning = find.byKey(const ValueKey('sentence-translation'));
  final ask = find.byKey(const ValueKey('load-existing-sentence'));
  final replace = find.byKey(const ValueKey('replace-saved-sentence'));
  final duplicate = find.byKey(const ValueKey('save-duplicate-sentence'));
  final ok = find.byKey(const ValueKey('saved-sentence-ok'));

  _Result? result;
  Object? failure;

  /// 창을 열고 닫히면 [addSentenceFlow]와 같은 일을 한다.
  Future<void> open(WidgetTester tester,
      {String initialText = '', SentenceAssist? assist}) async {
    result = null;
    failure = null;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              try {
                final sentence = await showAppSheet<AddedSentence>(
                  context: context,
                  builder: (_) => AddSentenceScreen(
                    accountId: 'guest',
                    language: '영어',
                    initialText: initialText,
                    assist: assist ?? const UnavailableSentenceAssist(),
                  ),
                );
                if (sentence == null) return;
                result = await saveAddedSentence('guest', sentence);
              } catch (e) {
                failure = e;
              }
            },
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('save-sentence')));
    await tester.pumpAndSettle();
  }

  testWidgets('원문 칸을 떠나면 불러올지 묻고, 불러오면 그 문장을 고친다', (tester) async {
    final before = (await MySentenceStore.load('guest')).single;
    await open(tester);
    await tester.enterText(textField, 'see you at noon.');
    await tester.tap(meaning);
    await tester.pumpAndSettle();
    expect(ask, findsOneWidget, reason: '대소문자와 끝의 마침표만 다르다');
    expect(find.text('정오에 봐요'), findsOneWidget);
    await tester.tap(ok);
    await tester.pumpAndSettle();
    expect(find.text(sentenceLoadedNote), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '저장'), findsOneWidget);
    await tester.enterText(meaning, '정오에 만나요');
    await tester.pumpAndSettle();
    await save(tester);
    expect(failure, isNull);
    expect(result!.updated, isTrue);
    final after = (await MySentenceStore.load('guest')).single;
    expect((after.id, after.text, after.translation, after.pronunciation),
        (before.id, 'See you at noon', '정오에 만나요', '씨 유'));
  });

  testWidgets('공유로 받은 글이면 창이 열리자마자 묻고, 같은 글로는 또 묻지 않는다', (tester) async {
    await open(tester, initialText: 'See you at noon');
    expect(ask, findsOneWidget);
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    await tester.tap(textField);
    await tester.pumpAndSettle();
    await tester.tap(meaning);
    await tester.pumpAndSettle();
    expect(ask, findsNothing);
  });

  testWidgets('안 불러오고 똑같은 글을 추가하면 뜻을 바꿀지 묻는다', (tester) async {
    await open(tester, initialText: 'See you at noon');
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    await tester.enterText(meaning, '낮 열두 시에 봐');
    await tester.pumpAndSettle();
    await save(tester);
    expect(replace, findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.text('낮 열두 시에 봐'), findsOneWidget, reason: '적은 뜻이 남아 있다');
    await save(tester);
    await tester.tap(ok);
    await tester.pumpAndSettle();
    final after = (await MySentenceStore.load('guest')).single;
    expect((after.translation, after.pronunciation), ('낮 열두 시에 봐', '씨 유'),
        reason: '발음을 안 적었다고 지우지 않는다');
  });

  testWidgets('똑같이 적었으면 묻지 않고 이미 있다고만 한다', (tester) async {
    await open(tester, initialText: 'See you at noon');
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    await tester.enterText(meaning, '정오에 봐요');
    await tester.pumpAndSettle();
    await save(tester);
    expect(replace, findsNothing);
    expect((result!.added, result!.updated), (false, false));
    expect(await MySentenceStore.load('guest'), hasLength(1));
  });

  testWidgets('조금 다른 글은 그래도 새로 저장할 수 있다', (tester) async {
    await open(tester, initialText: 'See you at noon.');
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    await tester.enterText(meaning, '정오에 봐요');
    await tester.pumpAndSettle();
    await save(tester);
    expect(duplicate, findsOneWidget);
    await tester.tap(ok);
    await tester.pumpAndSettle();
    expect(result!.added, isTrue);
    expect(await MySentenceStore.load('guest'), hasLength(2));
  });

  testWidgets('이미 있는 문장이면 생성 횟수를 쓰기 전에 묻는다', (tester) async {
    final assist = _CountingAssist();
    await open(tester, assist: assist);
    await tester.enterText(textField, 'See you at noon');
    await tester.pumpAndSettle();
    final fill = find.byKey(const ValueKey('auto-fill-now'));
    await tester.ensureVisible(fill);
    await tester.pumpAndSettle();
    await tester.tap(fill);
    await tester.pumpAndSettle();
    expect(ask, findsOneWidget);
    expect(assist.asked, 0);
    await tester.tap(ok);
    await tester.pumpAndSettle();
    expect(assist.asked, 0, reason: '불러왔으면 만들 것이 없다');
    expect(find.text('정오에 봐요'), findsOneWidget);
  });

  testWidgets('불러온 문장에 발음만 없으면 그것만 생성할 수 있다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'Good job', translation: '잘했어');
    final assist = _CountingAssist();
    await open(tester, initialText: 'Good job', assist: assist);
    await tester.tap(ok);
    await tester.pumpAndSettle();
    final fill = find.byKey(const ValueKey('auto-fill-now'));
    await tester.ensureVisible(fill);
    await tester.pumpAndSettle();
    await tester.tap(fill);
    await tester.pumpAndSettle();
    expect(assist.asked, 1);
    expect(find.text('잘했어'), findsOneWidget, reason: '저장해 둔 뜻을 덮지 않는다');
    expect(find.text('생성'), findsOneWidget);
  });

  testWidgets('없는 문장은 묻지 않고, 언어가 다르면 따로 본다', (tester) async {
    await open(tester);
    await tester.enterText(textField, 'See you at noon?');
    await tester.tap(meaning);
    await tester.pumpAndSettle();
    expect(ask, findsNothing, reason: '물음표는 다른 말투다');
    expect(
        await MySentenceStore.findSame('guest',
            language: '일본어', text: 'See you at noon'),
        isNull);
  });

  test('고쳤을 때는 새로 저장했다고 하지 않는다', () {
    expect(
        sentenceAddedMessage(
            added: false, updated: true, language: '일본어', current: '영어'),
        '저장해 둔 문장을 고쳤어요.');
    expect(sentenceAddedMessage(added: false, language: '영어', current: '영어'),
        '이미 있는 문장이에요.');
  });
}
