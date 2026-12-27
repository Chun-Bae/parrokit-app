// 문장 탭의 언어·주제 줄(5차 333).
//
// 맨 앞 칸은 학습 언어 고르기, 그 뒤가 주제 칩이다. 고른 주제 하나만
// 켜져 있어야 한다.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_filter_row.dart';

Future<List<String>> pumpRow(WidgetTester tester,
    {String category = '여행'}) async {
  final picked = <String>[];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SentenceFilterRow(
        language: 'ja',
        category: category,
        categories: const ['전체', '일상', '여행'],
        onLanguageChanged: (_) {},
        onCategoryChanged: picked.add,
      ),
    ),
  ));
  return picked;
}

bool selectedOf(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;

void main() {
  testWidgets('맨 앞 칸은 학습 언어, 그 뒤로 주제 칩이 모두 놓인다', (tester) async {
    await pumpRow(tester);

    expect(find.byType(LearningLanguagePicker), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('고른 주제 칩 하나만 켜진다', (tester) async {
    await pumpRow(tester);

    expect(selectedOf(tester, '여행'), isTrue);
    expect(selectedOf(tester, '전체'), isFalse);
    expect(selectedOf(tester, '일상'), isFalse);
  });

  testWidgets('칩을 누르면 그 주제를 알린다', (tester) async {
    final picked = await pumpRow(tester);

    await tester.tap(find.text('일상'));
    expect(picked, ['일상']);
  });

  // 큰 글씨에서는 고른 칩이 줄 밖에 있어, 목록이 왜 짧은지 알 수 없었다
  // (12-27, 손님 눈 목록 44 '보3').
  testWidgets('고른 칩이 줄 밖에 있으면 보이게 밀고, 보이면 그대로 둔다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> show(String category, {double text = 1}) async {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
              size: const Size(360, 640), textScaler: TextScaler.linear(text)),
          child: Scaffold(
            body: SentenceFilterRow(
              language: '영어',
              category: category,
              onLanguageChanged: (_) {},
              onCategoryChanged: (_) {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Rect chip(String name) =>
        tester.getRect(find.widgetWithText(ChoiceChip, name));
    void inside(String name) {
      expect(chip(name).left, greaterThanOrEqualTo(0));
      expect(chip(name).right, lessThanOrEqualTo(360));
    }

    await show('전체');
    final before = chip('전체');
    await show('일상');
    expect(chip('전체'), before, reason: '보이는 칩을 고르면 줄이 안 움직인다');
    expect(chip('학교').left, greaterThan(360));

    await show('학교');
    inside('학교');
    await show('전체');
    inside('전체');

    // 고른 뒤에 글씨를 키워도 따라간다.
    await show('카페');
    await show('카페', text: 1.6);
    inside('카페');
  });
}
