// 'give up', 'by the way' 같은 숙어를 모으는 사람(12-27, 손님 눈 목록 47 '투3').
//
// 문장에서는 낱말 하나만 담을 수 있었다. 숙어는 '직접 추가'를 눌러 손으로 적어야
// 했고, 담은 뒤에도 그 문장에 표시가 없었다.
//
// 실행: flutter test test/features/collection/pick_phrase_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_words.dart';
import 'package:parrokit/core/content/word_game.dart' show blankOutWord;
import 'package:parrokit/core/content/word_split.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/line_words_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  Future<void> save(String word) => MyWordStore.add('guest',
      language: '영어', word: word, meaning: '뜻', examples: const []);

  Future<void> open(WidgetTester tester, String text) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: LineWordsSheet(
            accountId: 'guest', language: '영어', text: text, translation: ''),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String what) async {
    await tester.tap(key(what));
    await tester.pumpAndSettle();
  }

  bool isOn(WidgetTester tester, int at) =>
      tester.widget<FilterChip>(key('word-pick-join-$at')).selected;

  group('고른 낱말 잇기', () {
    String join(String text, List<int> at) => joinPickedWords(
        text, sentenceWords(text, limit: 60, repeats: true), at.toSet());

    test('사이에 낀 말은 뺀다', () {
      expect(join('He gave up smoking.', [1, 2]), 'gave up');
      expect(join('Turn the lights off, please.', [0, 3]), 'Turn off');
      expect(join('Oh, by the way, hi', [1, 2, 3]), 'by the way');
    });

    test('같은 낱말이 두 번 나와도 묶는다', () {
      expect(join('Take it step by step.', [2, 3, 4]), 'step by step');
      expect(
          sentenceWords('Take it step by step.'), ['Take', 'it', 'step', 'by'],
          reason: '바깥 칩은 한 번만');
    });

    test('일본어·중국어는 이웃한 낱말 사이의 조사를 남긴다', () {
      expect(joinPickedWords('車に気をつけて。', ['車', '気', 'つけて'], {1, 2}), '気をつけて');
      expect(joinPickedWords('我们见过面。', ['我们', '见', '过', '面'], {1, 3}), '见面');
      expect(joinPickedWords('はい、行きます。', ['はい', '行きます'], {0, 1}), 'はい行きます');
    });
  });

  group('비슷한 단어', () {
    Future<List<String>> related(String word) async => [
          for (final w in await MyWordStore.findRelatedWords('guest',
              language: '영어', word: word))
            w.word
        ];

    test('숙어는 낱말의 꼴이 바뀌어도 찾는다', () async {
      for (final word in ['give up', 'look after sb', 'give in']) {
        await save(word);
      }
      expect(await related('gave up'), ['give up']);
      expect(await related('giving up'), ['give up']);
      expect(await related('looked after'), ['look after sb']);
      expect(await related('gave'), isEmpty);
      expect(await related('up'), isEmpty);
    });

    test('꼴이 바뀐 채 담은 숙어도 찾는다', () async {
      await save('gave up');
      expect(await related('give up'), ['gave up']);
      expect(await related('giving up'), ['gave up']);
    });

    test('불규칙한 낱말 하나도 찾는다', () async {
      await save('drive');
      expect(await related('drove'), ['drive']);
      expect(await related('driven'), ['drive']);
    });
  });

  testWidgets('낱말을 이어 골라 숙어로 담고, 문장에 표시가 남는다', (tester) async {
    await open(tester, 'He gave up smoking.');
    await tap(tester, 'pick-word-gave');
    expect(find.text("'gave' 어디에 넣을까요?"), findsOneWidget);
    expect([for (var i = 0; i < 4; i++) isOn(tester, i)],
        [false, true, false, false]);

    await tap(tester, 'word-pick-join-2');
    expect(find.text("'gave up' 어디에 넣을까요?"), findsOneWidget);
    await tap(tester, 'same-word-add-new');
    expect(find.widgetWithText(TextField, 'gave up'), findsOneWidget);
    await tester.enterText(key('word-meaning'), '그만두다');
    await tester.pump();
    await tester.ensureVisible(key('save-word'));
    await tap(tester, 'save-word');

    final word = (await MyWordStore.load('guest')).single;
    expect(word.word, 'gave up');
    expect(word.examples.single.text, 'He gave up smoking.');
    expect(blankOutWord('He gave up smoking.', word.word, language: '영어'),
        isNotNull,
        reason: '게임의 예문 빈칸');
    expect(key('pick-word-saved-gave up'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('이미 모은 숙어가 추천에 뜨고, 다른 꼴로 나와도 표시한다', (tester) async {
    await save('give up');
    await open(tester, 'She never gives up.');
    expect(key('pick-word-saved-give up'), findsOneWidget);

    await tap(tester, 'pick-word-gives');
    expect(key('word-pick-no-suggestion'), findsOneWidget);
    await tap(tester, 'word-pick-join-3');
    expect(key('word-pick-no-suggestion'), findsNothing);
    final saved = (await MyWordStore.load('guest')).single;
    await tap(tester, 'same-word-pick-${saved.id}');
    expect(find.text("'give up'에 예문을 더했어요."), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('담은 숙어를 누르면 그대로 찾고, 낱말 줄은 없다', (tester) async {
    await save('give up');
    await open(tester, 'She never gives up.');
    await tap(tester, 'pick-word-give up');
    expect(find.text("'give up' 어디에 넣을까요?"), findsOneWidget);
    expect(key('word-pick-join'), findsNothing);
    expect(key('word-pick-no-suggestion'), findsNothing);
  });

  testWidgets('하나는 남고, 직접 추가로 열면 처음부터 고른다', (tester) async {
    await open(tester, 'He gave up smoking.');
    await tap(tester, 'pick-word-gave');
    await tap(tester, 'word-pick-join-1');
    expect(isOn(tester, 1), isTrue, reason: '마지막 하나');
    await tap(tester, 'word-pick-join-2');
    await tap(tester, 'word-pick-join-1');
    expect(find.text("'up' 어디에 넣을까요?"), findsOneWidget);
    Navigator.of(tester.element(key('same-word-dialog'))).pop();
    await tester.pumpAndSettle();

    await tap(tester, 'pick-word-custom');
    expect(find.text('어느 단어에 넣을까요?'), findsOneWidget);
    await tap(tester, 'word-pick-join-1');
    await tap(tester, 'word-pick-join-2');
    expect(find.text("'gave up' 어디에 넣을까요?"), findsOneWidget);
    await tap(tester, 'word-pick-join-2');
    await tap(tester, 'word-pick-join-1');
    expect(find.text('어느 단어에 넣을까요?'), findsOneWidget);
  });

  testWidgets('긴 자막도 고른 낱말이 보이는 자리로 밀려 있다', (tester) async {
    await open(
        tester,
        'I told them again and again that nobody in this whole building should '
        'ever give up before the evening train finally leaves.');
    await tap(tester, 'pick-word-give');
    final at = tester.getRect(find.descendant(
        of: key('word-pick-join'),
        matching: find.widgetWithText(FilterChip, 'give')));
    expect(at.left, greaterThan(20));
    expect(at.right, lessThan(391));
  });

  testWidgets('작은 폰에서 자판이 떠도 찾은 단어가 보이고, 내리면 고른 것이 그대로다', (tester) async {
    await save('give up');
    await open(tester, 'He gave up smoking.');
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpAndSettle();
    await tap(tester, 'pick-word-gave');
    await tap(tester, 'word-pick-join-2');

    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.enterText(key('word-pick-search'), 'give');
    await tester.pumpAndSettle();
    expect(key('word-pick-join'), findsNothing);
    final id = (await MyWordStore.load('guest')).single.id;
    expect(tester.getRect(key('same-word-pick-$id')).bottom,
        lessThan(tester.getRect(key('same-word-add-new')).top));

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.text("'gave up' 어디에 넣을까요?"), findsOneWidget);
    expect([isOn(tester, 1), isOn(tester, 2)], [true, true]);
  });

  testWidgets('한 낱말뿐인 글에는 이을 것이 없다', (tester) async {
    await open(tester, 'Wait!');
    await tap(tester, 'pick-word-Wait');
    expect(key('word-pick-join'), findsNothing);
  });
}
