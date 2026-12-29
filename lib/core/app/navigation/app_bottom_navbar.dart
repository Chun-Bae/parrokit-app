// ============================================================================
// lib/core/navigation/app_bottom_navbar.dart
// ============================================================================
//
// [역할]
// 앱 하단 네비게이션 바 위젯.
// 쇼츠, 커뮤니티, 홈, 보관함, 더보기 탭. iOS 26은 시스템의 유리 막대를 쓰고,
// 그 밖(iOS 26 아래 아이폰, 안드로이드, 태블릿)은 여기서 직접 그린다.
//
// [레이어]
// Core Layer > Navigation
// 앱 전체 네비게이션 쉘 컴포넌트.
// ============================================================================

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:native_glass_navbar/native_glass_navbar.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

/// 태블릿으로 보는 가장 짧은 변(논리 픽셀). 아이패드 미니(744)부터 태블릿이고
/// 가장 큰 아이폰(440)은 아니다.
const double tabletShortestSide = 600;

/// 넓은 화면에서 직접 그린 탭 바의 최대 폭.
const double tabletNavBarMaxWidth = 520;

/// 직접 그린 탭 바를 쓸 크기인지.
bool usesDrawnNavBar(Size screen) => screen.shortestSide >= tabletShortestSide;

/// 태블릿 기기인지. 앱 창이 아니라 기기 화면으로 본다 - 아이패드에서 창을 폰
/// 폭으로 줄여도 태블릿이다.
bool onTablet(BuildContext context) {
  final display = View.of(context).display;
  return usesDrawnNavBar(display.size / display.devicePixelRatio);
}

class AppBottomNavBar extends StatelessWidget {
  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// 쇼츠 탭. 화면이 검은 영상이라 직접 그리는 막대도 어두운 색으로 그린다.
  static const shortsTab = 0;

  /// 직접 그리는 막대. 쇼츠 탭에서는 앱이 밝은 화면이어도 어두운 막대다 - 흰
  /// 캡슐이 검은 영상 위에서 혼자 떠 보였다(에뮬레이터에서 봄, 12-28).
  Widget _drawn() {
    final bar = _GlassFallbackNavBar(currentIndex: currentIndex, onTap: onTap);
    return currentIndex == shortsTab
        ? Theme(data: AppTheme.dark, child: bar)
        : bar;
  }

  @override
  Widget build(BuildContext context) {
    // 아이패드처럼 넓은 화면에서는 iOS 기본 탭 바가 이름만 그린다(시스템이
    // 정한 모양이라 플러그인에서 바꿀 길이 없다). 아이콘이 보이도록 직접 그린
    // 바를 쓰고, 화면을 가로로 다 차지하지 않게 폭을 묶어 가운데 둔다
    // (2026-12-09, 사용자 요청).
    //
    // 창을 폰 폭으로 줄여도 그대로 쓴다. 아이패드의 기본 탭 바는 제 칸보다 13쯤
    // 위로 솟아서, 창이 뜰 때 그 부분만 어두워지지 않고 '글쓰기' 단추가 막대에
    // 닿았다(12-29 아이패드 시뮬레이터).
    if (usesDrawnNavBar(MediaQuery.sizeOf(context)) || onTablet(context)) {
      return _boundedDrawn();
    }
    return NativeGlassNavBar(
      currentIndex: currentIndex,
      onTap: onTap,
      tintColor: CupertinoColors.systemBlue.resolveFrom(context),
      tabs: const [
        NativeGlassNavBarItem(label: '쇼츠', symbol: 'play.rectangle.fill'),
        NativeGlassNavBarItem(label: '커뮤니티', symbol: 'person.2.fill'),
        NativeGlassNavBarItem(label: '홈', symbol: 'house.fill'),
        NativeGlassNavBarItem(label: '보관함', symbol: 'archivebox.fill'),
        NativeGlassNavBarItem(label: '더보기', symbol: 'ellipsis'),
      ],
      // 직접 그리는 막대는 폰에서도 폭을 묶는다. 세로로 든 폰은 그보다 좁아
      // 달라지는 것이 없고, 눕힌 폰에서는 막대가 화면 너비(900dp쯤)를 다 덮어
      // 아래 내용을 가렸다(에뮬레이터에서 봄, 12-28).
      fallback: _boundedDrawn(),
    );
  }

  /// 폭을 [tabletNavBarMaxWidth]로 묶어 가운데 둔 직접 그린 막대.
  Widget _boundedDrawn() => Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: tabletNavBarMaxWidth),
          child: _drawn(),
        ),
      );
}

/// 직접 그리는 탭 막대. 불투명한 캡슐에 옅은 그림자를 두고, 고른 칸은 그림 뒤의
/// 작은 알약과 채운 그림·굵은 글씨로 알린다(사용자 요청 2026-12-28).
class _GlassFallbackNavBar extends StatelessWidget {
  const _GlassFallbackNavBar({
    required this.currentIndex, // 현재 선택된 탭 인덱스
    required this.onTap, // 탭 선택 콜백
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  // 안 고른 칸은 테두리 그림, 고른 칸은 채운 그림.
  static const _destinations = [
    (Icons.play_circle_outline_rounded, Icons.play_circle_rounded, '쇼츠'),
    (Icons.people_outline_rounded, Icons.people_rounded, '커뮤니티'),
    (Icons.home_outlined, Icons.home_rounded, '홈'),
    (Icons.inventory_2_outlined, Icons.inventory_2_rounded, '보관함'),
    (Icons.more_horiz_rounded, Icons.more_horiz_rounded, '더보기'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(AppTheme.bottomNavRadius);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppTheme.bottomNavAnimation;

    return SafeArea(
      top: false,
      child: Padding(
        padding: AppTheme.bottomNavMargin,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: radius,
            border: Border.all(
              color: colors.outlineVariant
                  .withValues(alpha: AppTheme.bottomNavBorderOpacity),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.32 : 0.08),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: AppTheme.bottomNavPadding,
            child: SizedBox(
              height: AppTheme.bottomNavHeight,
              // 폰 글씨를 아주 키워도 이름이 막대 밖으로 넘치지 않게 묶는다.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Row(
                  children: List.generate(_destinations.length, (index) {
                    final (icon, filled, label) = _destinations[index];
                    final selected = currentIndex == index;
                    final color = selected
                        ? context.tokens.primary
                        : colors.onSurfaceVariant;

                    return Expanded(
                      child: Semantics(
                        selected: selected,
                        button: true,
                        label: label,
                        // 아래 것을 다 가리면 누르기까지 사라진다. 화면 읽기에
                        // '단추'라고만 읽히고 눌리지 않았다(손님 눈 목록 3 '머').
                        onTap: () => onTap(index),
                        excludeSemantics: true,
                        child: KeyboardFocusRing(
                          borderRadius: radius,
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              borderRadius: radius,
                              onTap: () => onTap(index),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedContainer(
                                      duration: duration,
                                      width: AppTheme.bottomNavPillSize.width,
                                      height: AppTheme.bottomNavPillSize.height,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                            AppTheme.bottomNavPillSize.height /
                                                2),
                                        color: colors.primary.withValues(
                                          alpha: selected
                                              ? AppTheme
                                                  .bottomNavSelectionOpacity
                                              : 0,
                                        ),
                                      ),
                                      child: Icon(selected ? filled : icon,
                                          size: AppTheme.bottomNavIconSize,
                                          color: color),
                                    ),
                                    const SizedBox(
                                        height: AppTheme.bottomNavLabelGap),
                                    Text(label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                                color: color,
                                                fontWeight: selected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
