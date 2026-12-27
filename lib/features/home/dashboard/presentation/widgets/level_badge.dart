import 'package:flutter/material.dart';

import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_tier.dart';

/// 홈 머리의 레벨 배지(사용자 요청 2026-12-02: "레벨 표시도 이쁘게").
///
/// 전에는 파란 글자 `Lv.2` 한 줄이었다. 이제 작은 별을 단 **알약 꼴 배지**다.
/// 경험치 막대(`xp_progress_bar.dart`)와 같은 색으로 번져서 둘이 한 묶음으로
/// 읽힌다.
///
/// 10레벨마다 색이 바뀐다(`level_tier.dart`, 같은 날 요청). 첫 구간(새싹)은
/// 초록이다. [color]는 구간에 색이 없을 때만 쓴다. 최고 레벨이면 별 대신
/// 왕관 꼴 아이콘이다.
///
/// 글자는 `Lv.$level` **한 덩어리**로 둔다 - 화면 읽기와 테스트가 그 글자로
/// 찾는다.
class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.level, required this.color});

  /// 아직 모르면 null. 'Lv.1'이라고 하면 쓰던 사람은 레벨이 사라진 줄 안다.
  final int? level;

  /// 구간에 정한 색이 없을 때 쓰는 색.
  final Color color;

  /// 이 배지가 그리는 두 색(왼쪽 → 오른쪽). 테스트가 구간 색을 확인한다.
  (Color, Color) get colors =>
      levelTierFor(level ?? 1).colors ??
      (color, Color.lerp(color, Colors.white, 0.3)!);

  @override
  Widget build(BuildContext context) {
    final (start, end) = colors;
    return Container(
      key: const ValueKey('home-level-badge'),
      padding: const EdgeInsets.fromLTRB(8, 4, 11, 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [start, end]),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: start.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
              isMaxParrotLevel(level ?? 1)
                  ? Icons.workspace_premium_rounded
                  : Icons.star_rounded,
              size: 15,
              color: Colors.white),
          const SizedBox(width: 3),
          Text(
            'Lv.${level ?? '–'}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              height: 1.1,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
