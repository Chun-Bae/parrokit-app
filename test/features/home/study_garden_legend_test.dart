// 학습 캘린더 색 눈금 설명(5차).
//
// 범례가 '적게 … 완료'라 무엇의 눈금인지 알기 어려웠다. 지금은 눈금 옆에 무엇을
// 센 것인지와 그달에 한 양을 적고, 마지막 칸에는 목표를 채운 날의 체크를 단다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/study_garden_preview.dart';

void main() {
  testWidgets('눈금 옆에 무엇을 센 것인지 적고, 마지막 칸에 체크를 단다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: StudyGardenPreview(
            practiceCounts: {},
            practiceGoals: {},
            dailyGoal: 5,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('따라 말하기 0번'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });
}
