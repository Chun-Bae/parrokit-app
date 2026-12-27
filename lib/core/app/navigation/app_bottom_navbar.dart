// ============================================================================
// lib/core/navigation/app_bottom_navbar.dart
// ============================================================================
//
// [역할]
// 앱 하단 네비게이션 바 위젯.
// 반투명 캡슐 안에 쇼츠, 커뮤니티, 홈, 콜렉션, 더보기 탭으로 구성.
//
// [레이어]
// Core Layer > Navigation
// 앱 전체 네비게이션 쉘 컴포넌트.
// ============================================================================

import 'dart:ui';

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

/// 직접 그린 탭 바를 쓸 화면인지. 아이패드를 분할 화면으로 좁게 띄우면
/// 가장 짧은 변이 줄어 기본 탭 바(아이콘이 나온다)로 돌아간다.
bool usesDrawnNavBar(Size screen) => screen.shortestSide >= tabletShortestSide;

class AppBottomNavBar extends StatelessWidget {
  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    // 아이패드처럼 넓은 화면에서는 iOS 기본 탭 바가 이름만 그린다(시스템이
    // 정한 모양이라 플러그인에서 바꿀 길이 없다). 아이콘이 보이도록 직접 그린
    // 바를 쓰고, 화면을 가로로 다 차지하지 않게 폭을 묶어 가운데 둔다
    // (2026-12-09, 사용자 요청).
    if (usesDrawnNavBar(MediaQuery.sizeOf(context))) {
      return Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: tabletNavBarMaxWidth),
          child: _GlassFallbackNavBar(
            currentIndex: currentIndex,
            onTap: onTap,
          ),
        ),
      );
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
      fallback: _GlassFallbackNavBar(
        currentIndex: currentIndex,
        onTap: onTap,
      ),
    );
  }
}

class _GlassFallbackNavBar extends StatelessWidget {
  const _GlassFallbackNavBar({
    required this.currentIndex, // 현재 선택된 탭 인덱스
    required this.onTap, // 탭 선택 콜백
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const destinations = [
      (Icons.slow_motion_video, '쇼츠'),
      (Icons.people, '커뮤니티'),
      (Icons.home_rounded, '홈'),
      (Icons.inventory_2_rounded, '보관함'),
      (Icons.more_horiz, '더보기'),
    ];

    final reduceTransparency = MediaQuery.highContrastOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(AppTheme.bottomNavRadius);

    return SafeArea(
      top: false,
      child: Padding(
        padding: AppTheme.bottomNavMargin,
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: reduceTransparency ? 0 : AppTheme.bottomNavBlur,
              sigmaY: reduceTransparency ? 0 : AppTheme.bottomNavBlur,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface.withValues(
                  alpha:
                      reduceTransparency ? 1 : AppTheme.bottomNavSurfaceOpacity,
                ),
                borderRadius: radius,
                border: Border.all(
                  color: colors.outlineVariant.withValues(
                    alpha: AppTheme.bottomNavBorderOpacity,
                  ),
                ),
              ),
              child: Padding(
                padding: AppTheme.bottomNavPadding,
                child: SizedBox(
                  height: AppTheme.bottomNavHeight,
                  child: Row(
                    children: List.generate(destinations.length, (index) {
                      final (icon, label) = destinations[index];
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
                              child: AnimatedContainer(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : AppTheme.bottomNavAnimation,
                                decoration: BoxDecoration(
                                  borderRadius: radius,
                                  color: colors.primary.withValues(
                                    alpha: selected
                                        ? AppTheme.bottomNavSelectionOpacity
                                        : 0,
                                  ),
                                ),
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: InkWell(
                                    borderRadius: radius,
                                    onTap: () => onTap(index),
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(icon,
                                              size: AppTheme.bottomNavIconSize,
                                              color: color),
                                          const SizedBox(
                                              height:
                                                  AppTheme.bottomNavLabelGap),
                                          Text(label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(color: color)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              )),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
