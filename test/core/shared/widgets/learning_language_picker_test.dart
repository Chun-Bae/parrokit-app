import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';

void main() {
  testWidgets('언어 선택 시트에서 검색하고 언어를 변경한다', (tester) async {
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
    expect(find.text('언어 검색'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '中文');
    await tester.pump();
    expect(find.text('중국어'), findsOneWidget);

    await tester.tap(find.text('중국어'));
    await tester.pumpAndSettle();
    expect(selected, '중국어');
    expect(find.text('중국어'), findsOneWidget);
  });

  // 검색어의 대소문자(정리 잡 반복 582). 입력을 소문자로 바꾸는 줄을 빼도
  // 다 통과했다 - 'JAPANESE'나 'Japanese'로 치면 아무 언어도 안 나온다.
  testWidgets('대문자로 쳐도 찾는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LearningLanguagePicker(value: '영어', onChanged: (_) {}),
      ),
    ));
    await tester.tap(find.text('영어'));
    await tester.pumpAndSettle();

    for (final query in ['JAPANESE', 'Japanese']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pump();
      expect(find.text('일본어'), findsOneWidget, reason: query);
      expect(find.text('중국어'), findsNothing, reason: query);
    }
  });

  // 검색어의 앞뒤 빈칸(정리 잡 반복 875). 위 테스트는 빈칸 없는 검색어만 쳐서
  // `.trim()`을 빼도 통과했다 - 그러면 ' japanese '처럼 앞뒤에 빈칸이 들어가면
  // 아무 언어도 안 나오고, 빈칸 하나만 쳐도 목록이 다 사라진다.
  testWidgets('검색어 앞뒤 빈칸은 떼고, 빈칸뿐이면 전부 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LearningLanguagePicker(value: '영어', onChanged: (_) {}),
      ),
    ));
    await tester.tap(find.text('영어'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), ' japanese ');
    await tester.pump();
    expect(find.text('일본어'), findsOneWidget);
    expect(find.text('중국어'), findsNothing);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(find.text('일본어'), findsOneWidget);
    expect(find.text('중국어'), findsOneWidget);
    expect(find.byTooltip('검색어 지우기'), findsNothing, reason: '빈칸뿐이면 지울 것이 없다');
  });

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

  // 전에는 '검색 결과가 없어요.'뿐이라 못 배우는 것인지 알 수 없었다(12-27).
  testWidgets('없는 언어를 찾으면 배울 수 있는 언어를 말한다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LearningLanguagePicker(value: '영어', onChanged: (_) {}),
      ),
    ));
    await tester.tap(find.byType(LearningLanguagePicker));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '프랑스어');
    await tester.pump();
    expect(find.text('영어, 일본어, 중국어를 배울 수 있어요.'), findsOneWidget);
  });
}
