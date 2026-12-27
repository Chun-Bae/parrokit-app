// 뜻이 여럿인 단어(run, take)를 모으는 사람(12-27, 손님 눈 목록 47 '쿠3').
//
// 'run · 달리다'를 모은 뒤 다른 뜻으로 쓰인 문장을 만나면 예문만 붙었다. 새 뜻은
// 단어 탭에서 그 단어를 찾아 고쳐야 넣을 수 있었다.
//
// 실행: flutter test test/features/collection/add_meaning_to_saved_word_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/line_words_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder key(String value) => find.byKey(ValueKey(value));

final input =
    find.descendant(of: key('add-meaning'), matching: find.byType(TextField));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  Future<MyWord> run() async =>
      (await MyWordStore.load('guest')).singleWhere((w) => w.word == 'run');

  Future<void> seed(String meaning, {int examples = 0}) => MyWordStore.add(
        'guest',
        language: '영어',
        word: 'run',
        meaning: meaning,
        examples: [
          for (var i = 0; i < examples; i++) WordExample(text: 'I run $i.'),
        ],
      );

  /// 자막 줄 'She runs a cafe.'에서 'run'을 고른다.
  Future<void> pickRun(WidgetTester tester) async {
    if (find.byType(LineWordsSheet).evaluate().isEmpty) {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: LineWordsSheet(
            accountId: 'guest',
            language: '영어',
            text: 'She runs a cafe.',
            translation: '그 사람은 카페를 운영해요.',
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }
    await tester.tap(key('pick-word-runs'));
    await tester.pumpAndSettle();
    await tester.tap(key('same-word-pick-${(await run()).id}'));
    await tester.pumpAndSettle();
  }

  test('새 뜻은 뒤에 잇고, 이미 있는 뜻은 다시 안 넣는다', () {
    expect(joinMeanings('달리다', '운영하다'), '달리다, 운영하다');
    expect(joinMeanings('달리다', ' 운영하다, 달리다 / 흐르다 '), '달리다, 운영하다, 흐르다');
    expect(joinMeanings('달리다', '달리 다'), '달리다');
    expect(joinMeanings('', '운영하다'), '운영하다');
    expect(joinMeanings('달리다,', '운영하다'), '달리다, 운영하다');
    expect(joinMeanings('달리다', ' , '), '달리다');
    expect(meaningParts(joinMeanings('1. 달리다 2. 뛰다', '1. 운영하다 2. 흐르다')),
        {'달리다', '뛰다', '운영하다', '흐르다'});
  });

  testWidgets('예문을 더한 알림에서 새 뜻도 더하고, 게임은 그 뜻도 맞게 한다', (tester) async {
    await seed('달리다');
    await pickRun(tester);
    expect(find.text("'run'에 예문을 더했어요."), findsOneWidget);
    await tester.tap(find.text('뜻 더하기'));
    await tester.pumpAndSettle();
    // 지금 뜻과 이 문장을 보면서 적는다.
    expect(find.text('run · 달리다'), findsOneWidget);
    expect(find.text('그 사람은 카페를 운영해요.'), findsWidgets);
    expect(tester.widget<FilledButton>(key('add-meaning-save')).enabled, false);
    await tester.enterText(input, '운영하다');
    await tester.pump();
    await tester.tap(key('add-meaning-save'));
    await tester.pumpAndSettle();
    expect(find.text('run · 달리다, 운영하다'), findsOneWidget);
    expect(find.text('뜻 더하기'), findsNothing);

    final word = await run();
    expect(word.meaning, '달리다, 운영하다');
    expect(word.examples.single.text, 'She runs a cafe.');
    expect(typedMeaningPartFits('운영하다', word.meaning), isTrue);
  });

  testWidgets('알림을 놓쳤으면 같은 단어를 다시 골라 더한다', (tester) async {
    await seed('달리다');
    await pickRun(tester);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('뜻 더하기'), findsNothing);
    await pickRun(tester);
    expect(find.text('이미 같은 예문이 있어요.'), findsOneWidget);
    expect(find.text('뜻 더하기'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('예문이 다 찬 단어는 그렇다고 말하고 뜻은 더할 수 있다', (tester) async {
    await seed('달리다', examples: examplesMaxCount);
    await pickRun(tester);
    expect(find.text('예문은 10개까지 넣을 수 있어요.'), findsOneWidget);
    expect(find.text('뜻 더하기'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('뜻 칸이 다 찬 단어에는 단추가 없다', (tester) async {
    await seed('가' * meaningMaxLength);
    await pickRun(tester);
    expect(find.text("'run'에 예문을 더했어요."), findsOneWidget);
    expect(find.text('뜻 더하기'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('눕힌 폰에서 자판이 떠도 칸과 단추가 보이고, 돌려도 적던 글이 남는다', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(411, 914);
    addTearDown(tester.view.reset);
    await seed('달리다');
    await pickRun(tester);
    await tester.tap(find.text('뜻 더하기'));
    await tester.pumpAndSettle();
    await tester.enterText(input, '운영하다');

    tester.view.physicalSize = const Size(914, 411);
    tester.view.viewInsets = const FakeViewPadding(bottom: 268);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    expect(find.text('운영하다'), findsOneWidget);
    for (final it in [input, key('add-meaning-save')]) {
      final box = tester.getRect(it);
      expect(box.top, greaterThanOrEqualTo(24));
      expect(box.bottom, lessThanOrEqualTo(411 - 268));
    }
    expect(focusOf(tester).hasFocus, isTrue);
    await tester.tap(key('add-meaning-save'));
    await tester.pumpAndSettle();
    expect((await run()).meaning, '달리다, 운영하다');
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });
}

FocusNode focusOf(WidgetTester tester) => tester
    .widget<EditableText>(
        find.descendant(of: input, matching: find.byType(EditableText)))
    .focusNode;
