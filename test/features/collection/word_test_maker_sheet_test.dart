// 단어 시험지 만들기 시트(2026-12-09). 테스트로 띄운 적이 없었다(2026-12-20).
//
// 고른 조건으로 몇 문제·몇 장이 나오는지 아래 줄에 미리 적고, 맞는 단어가 없으면
// 만들기 단추를 끈다. 숫자가 어긋나면 인쇄해 보고서야 알게 된다.
//
// 실행: flutter test test/features/collection/word_test_maker_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_test_maker_sheet.dart';

MyWord _word(String id, String language, String word, String meaning) =>
    MyWord(id: id, language: language, word: word, meaning: meaning);

Future<void> _pump(WidgetTester tester, List<MyWord> words,
    {String language = '영어'}) async {
  tester.view.physicalSize = const Size(440, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: WordTestMakerSheet(
        words: words,
        reviews: const {},
        initialLanguage: language,
      ),
    ),
  ));
  await tester.pump();
}

String _summary(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('word-test-summary'))).data!;

void main() {
  final words = [
    _word('a', '영어', 'apple', '사과'),
    _word('b', '영어', 'book', '책'),
    _word('c', '영어', 'cup', '컵'),
    _word('d', '영어', 'desk', ''),
    _word('e', '일본어', '猫', '고양이'),
  ];

  testWidgets('고른 언어의 뜻 있는 단어만 세고, 문제 수는 단어 수를 넘지 않는다', (tester) async {
    await _pump(tester, words);

    expect(_summary(tester), '3문제 · 시험지 1장 + 정답 1장 (맞는 단어 3개)');
    expect(find.text('뜻이 비어 있는 단어 1개는 뺐어요'), findsOneWidget);
  });

  // 제목 아래의 한 줄, '어떤 단어로' 아래의 풀이, 정답지 스위치 아래의 한 줄이
  // 있었다. 제목·단추·맨 아래 줄이 이미 하는 말이라 뺐다(군더더기 덜기, 12-28).
  testWidgets('풀이 글은 조건을 골랐을 때의 한마디만 둔다', (tester) async {
    await _pump(tester, words);
    expect(find.textContaining('A4 시험지를 만들어'), findsNothing);
    expect(find.textContaining('고르지 않으면'), findsNothing);
    expect(find.textContaining('정답 페이지를 따로'), findsNothing);
    expect(find.text('고른 조건에 모두 맞는 단어만 넣어요.'), findsNothing);

    await tester.tap(find.text('직접 넣은 단어'));
    await tester.pump();
    expect(find.text('고른 조건에 모두 맞는 단어만 넣어요.'), findsOneWidget);
  });

  testWidgets('정답지를 끄면 정답 장수가 빠진다', (tester) async {
    await _pump(tester, words);
    await tester
        .ensureVisible(find.byKey(const ValueKey('word-test-answer-key')));
    await tester.tap(find.byKey(const ValueKey('word-test-answer-key')));
    await tester.pump();

    expect(_summary(tester), '3문제 · 시험지 1장 (맞는 단어 3개)');
  });

  testWidgets('맞는 단어가 없으면 그렇다고 적고 만들기 단추를 끈다', (tester) async {
    await _pump(tester, words, language: '중국어');

    expect(_summary(tester), '조건에 맞는 단어가 없어요');
    expect(
        find.byKey(const ValueKey('word-test-without-meaning')), findsNothing);
    for (final key in ['word-test-share', 'word-test-print']) {
      final button =
          tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key)));
      expect(button.onPressed, isNull, reason: key);
    }
  });
}
