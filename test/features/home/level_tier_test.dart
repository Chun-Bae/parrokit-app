// 레벨 상한(Lv.50)·10레벨마다 바뀌는 배지 색·도움말 레벨 표(사용자 요청 2026-12-02).
//
// 실행: flutter test test/features/home/level_tier_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_badge.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_tier.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_tier_table.dart';

void main() {
  group('레벨 상한', () {
    test('Lv.50에서 멈춘다', () {
      expect(maxParrotLevel, 50);
      expect(levelForXp(cumulativeXpFor(50) - 1), 49);
      expect(levelForXp(cumulativeXpFor(50)), 50);
      expect(levelForXp(cumulativeXpFor(60)), 50);
      expect(levelForXp(1 << 30), 50);
    });

    test('최고 레벨에서 막대는 가득 차고, 그 아래는 전과 같다', () {
      final top = cumulativeXpFor(50) + 999;
      expect(xpInLevelOf(top), xpForLevel(50));
      expect(xpInLevelOf(cumulativeXpFor(49) + 3), 3);
      expect(isMaxParrotLevel(49), isFalse);
      expect(isMaxParrotLevel(50), isTrue);
    });

    test('상한 때문에 돈이 달라지지 않는다(하루 보상 상한은 그 전에 이미 멈춘다)', () {
      expect(rewardDailyCapFor(maxParrotLevel), rewardDailyCapFor(16));
    });
  });

  group('구간', () {
    test('1부터 최고 레벨까지 빈틈·겹침 없이 10레벨씩', () {
      expect(levelTiers.first.from, 1);
      expect(levelTiers.last.to, maxParrotLevel);
      for (var i = 1; i < levelTiers.length; i++) {
        expect(levelTiers[i].from, levelTiers[i - 1].to + 1);
        expect(levelTiers[i].from % 10, 0);
      }
    });

    test('경계에서 구간이 바뀐다', () {
      String name(int level) => levelTierFor(level).name;
      expect([name(1), name(9), name(10), name(19), name(20)],
          ['새싹', '새싹', '브론즈', '브론즈', '실버']);
      expect([name(29), name(30), name(39), name(40), name(50)],
          ['실버', '골드', '골드', '다이아', '다이아']);
      expect(name(0), '새싹');
      expect(name(99), '다이아');
      expect(levelTiers.every((t) => t.colors != null), isTrue,
          reason: '새싹도 제 색(초록)이 있다');
      expect(levelTiers.last.rangeLabel, 'Lv.40–50');
    });
  });

  group('배지', () {
    const base = Color(0xFF123456);

    test('새싹은 초록, 그 위는 구간 색, 받은 색은 구간 색이 없을 때만', () {
      final sprout = const LevelBadge(level: 9, color: base).colors;
      expect(sprout, levelTierFor(1).colors);
      expect(sprout.$1.g, greaterThan(sprout.$1.r), reason: '초록 계열');
      expect(sprout.$1, isNot(base));
      expect(const LevelBadge(level: 10, color: base).colors,
          levelTierFor(10).colors);
      expect(const LevelBadge(level: 10, color: base).colors,
          isNot(const LevelBadge(level: 20, color: base).colors));
    });

    testWidgets('최고 레벨이면 왕관 아이콘, 글자는 그대로 Lv.N', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Row(children: [
        LevelBadge(level: 49, color: base),
        LevelBadge(level: 50, color: base),
      ])));
      expect(find.text('Lv.50'), findsOneWidget);
      expect(find.byIcon(Icons.workspace_premium_rounded), findsOneWidget);
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    });
  });

  group('도움말 레벨 표', () {
    Future<void> pump(WidgetTester tester, int level) =>
        tester.pumpWidget(MaterialApp(
            theme: ThemeData(extensions: [HomeTokens.light]),
            home: Scaffold(body: LevelTierTable(level: level))));

    testWidgets('구간마다 한 줄, 누적 XP는 계산한 값, 최고 레벨을 적는다', (tester) async {
      await pump(tester, 12);
      for (final tier in levelTiers) {
        expect(find.byKey(ValueKey('level-tier-${tier.from}')), findsOneWidget);
      }
      expect(find.text('처음'), findsOneWidget);
      expect(find.text('${formatXp(cumulativeXpFor(10))} XP'), findsOneWidget);
      expect(find.text('${formatXp(cumulativeXpFor(40))} XP'), findsOneWidget);
      expect(find.textContaining('최고 레벨은 Lv.50'), findsOneWidget);
      expect(
          find.textContaining(formatXp(cumulativeXpFor(50))), findsOneWidget);
    });

    testWidgets("지금 구간에만 '지금'을 붙인다", (tester) async {
      await pump(tester, 12);
      final bronze = find.byKey(const ValueKey('level-tier-10'));
      expect(find.descendant(of: bronze, matching: find.textContaining('지금')),
          findsOneWidget);
      expect(find.textContaining('· 지금'), findsOneWidget);
    });

    // 가로 360 폰에 글씨 1.3배에서 'Lv.10–'과 '19', '지'와 '금'으로 갈라졌다
    // (손님 눈 목록 7 '코', 12-24 에뮬레이터).
    testWidgets('좁고 글씨가 커도 구간과 지금은 한 덩어리로 줄이 바뀐다', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(extensions: [HomeTokens.light]),
          home: Scaffold(
              body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                      width: 250, child: LevelTierTable(level: 12))))));
      // 옆 글(구간 이름)과 같은 크기의 한 줄 높이. 화면에 그려진 높이로 잰다 -
      // 처음 고쳤을 때 글씨 배율이 두 번 먹어 이 덩어리만 1.69배로 커졌다.
      double oneLine(String text) {
        final style = DefaultTextStyle.of(tester.element(find.text(text)))
            .style
            .merge(tester.widget<Text>(find.text(text)).style);
        return (TextPainter(
                text: TextSpan(text: text, style: style),
                textDirection: TextDirection.ltr,
                textScaler: const TextScaler.linear(1.3))
              ..layout())
            .height;
      }

      for (final text in ['Lv.10–19', ' · 지금']) {
        expect(
            tester.getRect(find.text(text)).height, closeTo(oneLine(text), 1.0),
            reason: "'$text'가 두 줄로 갈라졌거나 옆 글과 크기가 다르다");
      }
      expect(tester.takeException(), isNull);
    });

    test('숫자는 세 자리마다 쉼표', () {
      expect(formatXp(0), '0');
      expect(formatXp(495), '495');
      expect(formatXp(1995), '1,995');
      expect(formatXp(12495), '12,495');
      expect(formatXp(1234567), '1,234,567');
    });
  });
}
