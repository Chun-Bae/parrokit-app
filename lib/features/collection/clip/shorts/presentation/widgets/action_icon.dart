// ============================================================================
// lib/features/_content/shorts/presentation/widgets/action_icon.dart
// ============================================================================
//
// [역할]
// 쇼츠 화면 우측 액션 레일(ActionRail)에 사용되는 원형 아이콘 버튼입니다.
//
// [기능]
// - [icon]: 표시할 아이콘 (IconData)
// - [label]: 아이콘 아래에 표시될 텍스트 라벨
// - [active]: 활성화 상태 여부 (색상 변경)
// - [onTap]: 탭 이벤트 콜백
//
// [레이어]
// Presentation Layer > Widgets
//
// ============================================================================

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';

/// [역할]
/// 쇼츠 우측 패널의 개별 액션 버튼 위젯.
///
/// 원형 배경의 아이콘과 하단 라벨로 구성됩니다.
/// [active] 상태에 따라 아이콘과 라벨의 색상이 변경됩니다.
class ActionIcon extends StatelessWidget {
  const ActionIcon({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.toggle = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool active;

  /// 켜고 끄는 버튼인지. 켜짐을 원 색으로만 보여서, 화면 읽기로는 '자막'이
  /// 지금 켜져 있는지 알 수 없었다(5차).
  final bool toggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // 켜짐을 아이콘 색(주색/검정)으로만 보여서 '자동 넘김'이 켜졌는지 알기
    // 어려웠다(5차). 켜지면 원을 주색으로 채우고, 꺼지면 영상 위 버튼처럼
    // 어두운 반투명 원에 흰 아이콘을 둔다. 테마와 상관없이 영상 위라 같게 둔다.
    return Semantics(
      button: true,
      // 이름은 아래 글이 읽힌다. 여기에도 적으면 '자막 자막'으로 두 번 읽는다
      // (고3, 12-27 아이폰).
      // 켜고 끄는 단추는 적지 않으면 아이폰에서 못 누르는 것으로 읽힌다
      // (`toggle_pill.dart`).
      enabled: true,
      toggled: toggle ? active : null,
      // 전에는 `GestureDetector`라 자판 초점을 받지 못했다 - Tab이 이 단추들을
      // 건너뛰어, 자판으로는 자동 넘김을 끄거나 자막을 켤 수 없었다(손님 눈 목록 17
      // '에', 12-25 에뮬레이터). 손가락으로 누를 때의 모습은 그대로다.
      child: KeyboardFocusRing(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        outset: 4,
        child: InkWell(
          onTap: onTap,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Column(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary
                      : Colors.black.withValues(alpha: 0.38),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active
                        ? scheme.primary
                        : Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Icon(
                    icon,
                    size: 26,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // 쇼츠는 늘 영상 위라 테마 글자색(회색·주색)이 화면에 따라 묻혔다(5차).
              // 영상 위 글자처럼 흰색에 그림자를 준다. 켜짐 여부는 원 색으로 본다.
              Text(
                label,
                style: textTheme.bodySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  shadows: const [
                    Shadow(color: Colors.black87, blurRadius: 4),
                    Shadow(color: Colors.black54, blurRadius: 1),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
