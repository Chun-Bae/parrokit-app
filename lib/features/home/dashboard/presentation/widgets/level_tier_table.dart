import 'package:flutter/material.dart';

import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_badge.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_tier.dart';

/// 도움말의 레벨 표(사용자 요청 2026-12-02: "레벨 몇까지 있는지 상세 표시").
///
/// 구간마다 배지 견본·이름·레벨 범위·그 구간에 닿는 누적 XP를 적고, 맨 아래에
/// 최고 레벨을 적는다. 누적 XP는 [cumulativeXpFor]로 계산한다 - 곡선을 바꿔도
/// 표가 따라온다.
class LevelTierTable extends StatelessWidget {
  const LevelTierTable({super.key, required this.level});

  /// 지금 레벨. 그 구간 줄에 '지금'을 붙인다.
  final int level;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final current = levelTierFor(level);
    return Column(
      key: const ValueKey('level-tier-table'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final tier in levelTiers)
          Padding(
            key: ValueKey('level-tier-${tier.from}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              // 견본 칸 너비를 맞춰 이름이 한 줄로 서게 한다. 배지가 칸보다
              // 넓으면(글자 크기를 키운 기기) 줄여서 넣는다.
              SizedBox(
                  width: 72,
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: LevelBadge(
                          level: tier.from, color: palette.primary))),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${tier.name} ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  // 구간과 '지금'은 줄이 바뀌어도 한 덩어리로 둔다. 글씨를 키운 작은
                  // 폰에서 'Lv.10–'과 '19', '지'와 '금'으로 갈라졌다(손님 눈 목록 7
                  // '코', 12-24 에뮬레이터).
                  _whole(tier.rangeLabel, TextStyle(color: palette.muted)),
                  if (identical(tier, current))
                    _whole(
                        ' · 지금',
                        TextStyle(
                            color: palette.primary,
                            fontWeight: FontWeight.w700)),
                ])),
              ),
              Text(
                  tier.from == 1
                      ? '처음'
                      : '${formatXp(cumulativeXpFor(tier.from))} XP',
                  style: TextStyle(color: palette.muted, fontSize: 12)),
            ]),
          ),
        const SizedBox(height: 6),
        Text(
          '최고 레벨은 Lv.$maxParrotLevel이에요 '
          '(누적 ${formatXp(cumulativeXpFor(maxParrotLevel))} XP). '
          '오른쪽 숫자는 그 구간에 닿는 데 드는 누적 XP예요.',
          style: TextStyle(color: palette.muted, fontSize: 12, height: 1.4),
        ),
      ],
    );
  }
}

/// 12495 → '12,495'.
String formatXp(int value) {
  final digits = value.abs().toString();
  final out = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// 줄 안에서 갈라지지 않는 글 한 덩어리.
///
/// 글 안에 끼운 위젯은 바깥 글이 글씨 배율만큼 알아서 키운다. 안의 글이 또
/// 키우면 두 번 커져(1.3배가 1.69배) 옆 글보다 커 보인다 — 안에서는 안 키운다.
InlineSpan _whole(String text, TextStyle style) => WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Text(text,
          softWrap: false, textScaler: TextScaler.noScaling, style: style),
    );
