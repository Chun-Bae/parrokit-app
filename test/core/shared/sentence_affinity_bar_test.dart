// 친밀도 막대의 두 모양(정리 잡 반복 764, 부정 빼기).
// - 좁은 자리(compact): 제목 옆에 '다음 단계까지 N점'을 적고, 아래 설명 줄은 숨긴다.
//   읽는 중(loading)이면 남은 점수도 적지 않는다(아직 모르는 값이다)
// - 넓은 자리: 남은 점수 대신 아래에 설명 줄을 둔다
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_mastery.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/sentence_affinity_bar.dart';

void main() {
  final affinity = affinityOf(const SentenceActivity());
  final hint = affinityHint(affinity);
  final remaining = '다음 단계까지 ${affinity.next! - affinity.points}점';

  Future<void> pump(WidgetTester tester,
          {required bool compact, bool loading = false}) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SentenceAffinityBar(
              affinity: affinity, compact: compact, loading: loading),
        ),
      ));

  testWidgets('좁은 자리는 남은 점수를 적고 설명 줄을 숨긴다', (tester) async {
    await pump(tester, compact: true);
    expect(find.text(remaining), findsOneWidget);
    expect(find.text(hint), findsNothing);
  });

  testWidgets('좁은 자리에서 읽는 중이면 남은 점수도 적지 않는다', (tester) async {
    await pump(tester, compact: true, loading: true);
    expect(find.text(remaining), findsNothing);
  });

  testWidgets('넓은 자리는 설명 줄을 두고 남은 점수는 적지 않는다', (tester) async {
    await pump(tester, compact: false);
    expect(find.text(hint), findsOneWidget);
    expect(find.text(remaining), findsNothing);
  });

  // 목록 줄에는 바탕 없이 적는다. 밝은 바탕에 맞춘 진한 색을 어두운 화면에도
  // 써서 'Lv.1 낯선'이 거의 안 보였다.
  for (final dark in [false, true]) {
    testWidgets('단계 이름은 ${dark ? '어두운' : '밝은'} 화면에서 읽힌다', (tester) async {
      late BuildContext at;
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: Builder(builder: (context) {
          at = context;
          return const SizedBox();
        }),
      ));
      final behind = Theme.of(at).colorScheme.surface.computeLuminance();
      for (var level = 1; level <= SentenceAffinity.maxLevel; level++) {
        final ink = affinityTextColor(at, level).computeLuminance();
        final ratio = (math.max(ink, behind) + 0.05) /
            (math.min(ink, behind) + 0.05);
        expect(ratio, greaterThan(4.5), reason: 'Lv.$level');
      }
    });
  }
}
