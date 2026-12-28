import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';

void main() {
  // 언어가 셋뿐인데 '언어 검색' 칸과 안내 한 줄이 있었다(12-29 아이폰).
  testWidgets('시트에는 배울 수 있는 언어만 있고, 누르면 바로 바뀐다', (tester) async {
    var selected = '영어';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => LearningLanguagePicker(
              value: selected,
              onChanged: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('영어'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('골라 주세요'), findsNothing);
    expect(find.byType(ListTile),
        findsNWidgets(availableLearningLanguages.length));

    await tester.tap(find.text('중국어'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
    expect(selected, '중국어');
    expect(find.text('중국어'), findsOneWidget);
  });

  // 눕힌 폰, 그리고 좁은 폰에 글자를 두 배로 키웠을 때도 마지막 언어까지 닿는다.
  for (final (screen, scale) in [
    (const Size(780, 360), 1.0),
    (const Size(320, 480), 2.0),
  ]) {
    testWidgets('낮은 화면($screen, 글자 $scale배)에서도 마지막 언어를 고른다', (tester) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selected = '영어';
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: Scaffold(
          body: Center(
              child: LearningLanguagePicker(
                  compact: true,
                  value: selected,
                  onChanged: (value) => selected = value)),
        ),
      ));
      await tester.tap(find.byType(LearningLanguagePicker));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final last = find.text(availableLearningLanguages.last.label);
      await tester.dragUntilVisible(
          last, find.byType(ListView), const Offset(0, -40));
      await tester.pumpAndSettle();
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(selected, availableLearningLanguages.last.label);
    });
  }

  // 좁은 자리(compact)에서는 '학습 언어' 이름표와 사이 띄움을 빼고 국기·언어
  // 이름만 둔다. 넓은 자리에서는 이름표를 둔다(정리 잡 반복 763, 부정 빼기).
  testWidgets('좁은 자리에서는 이름표를 빼고, 넓은 자리에서는 둔다', (tester) async {
    Future<void> pump({required bool compact}) => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: LearningLanguagePicker(
                  value: '영어',
                  compact: compact,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        );

    await pump(compact: false);
    expect(find.text('학습 언어'), findsOneWidget);
    expect(find.text('영어'), findsOneWidget);

    await pump(compact: true);
    expect(find.text('학습 언어'), findsNothing);
    expect(find.text('영어'), findsOneWidget);
  });

  // 화면 읽기(12-25). 작은 꼴에서는 국기와 '영어'만 들리고 버튼이라는 말도
  // 없었다. 어느 꼴이든 무엇의 단추인지와 지금 고른 언어가 한 번에 들린다.
  testWidgets('화면 읽기에는 학습 언어 버튼 하나로 들린다', (tester) async {
    final handle = tester.ensureSemantics();
    for (final compact in [true, false]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: LearningLanguagePicker(
                value: '영어', compact: compact, onChanged: (_) {}),
          ),
        ),
      ));
      expect(
        tester.getSemantics(find.bySemanticsLabel('학습 언어 영어')),
        containsSemantics(
            isButton: true, hasTapAction: true, label: '학습 언어 영어'),
        reason: 'compact: $compact',
      );
    }
    handle.dispose();
  });
}
