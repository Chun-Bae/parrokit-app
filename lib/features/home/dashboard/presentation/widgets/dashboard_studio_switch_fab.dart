import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_tab_names.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';

class DashboardStudioSwitchFab extends StatefulWidget {
  const DashboardStudioSwitchFab({
    super.key,
    required this.selectedIndex,
    required this.onSelectedIndexChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelectedIndexChanged;

  @override
  State<DashboardStudioSwitchFab> createState() =>
      _DashboardStudioSwitchFabState();
}

class _DashboardStudioSwitchFabState extends State<DashboardStudioSwitchFab> {
  static const _animationDuration = Duration(milliseconds: 240);

  /// 지금 보이는 칸 수. 영상 탭은 꺼져 있을 수 있다.
  int get _tabCount => kVideoStudioEnabled ? 3 : 2;

  void _handleTap(int index) {
    widget.onSelectedIndexChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface =
        isDark ? context.tokens.surfaceContainer : context.tokens.surface;
    final border = context.tokens.dividerSubtle;
    // 앱 메인 탭바와 같은 선택 표시를 쓴다. 자리와 역할이 같아서다.
    final selectedBg = context.tokens.primary
        .withValues(alpha: AppTheme.bottomNavSelectionOpacity);
    final selectedText = context.tokens.primary;
    final unselectedText = context.tokens.textSecondary;

    return AnimatedContainer(
      duration: _animationDuration,
      curve: Curves.easeInOutCubic,
      height: 64,
      // 넓으면 312, 자리가 모자라면 줄어든다. 전에는 늘 312라, 옆에 챗봇 단추가
      // 붙는 음성 만들기 화면에서 너비 360dp 폰이면 한 줄이 화면보다 넓어져
      // 챗봇 단추가 오른쪽 밖으로 잘렸다(손님 눈 목록 13 '기', 12-24 에뮬레이터).
      constraints: const BoxConstraints(maxWidth: studioSwitchMaxWidth),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.10),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            AnimatedAlign(
              // 칸 수를 세서 자리를 잡는다. 전에는 늘 세 칸으로 보고 1/3
              // 너비에 세 칸 위치를 썼다. 영상 탭을 숨기면 칸은 둘인데
              // 선택 표시만 가운데 빈 곳에 떠 있었다(5차).
              alignment: Alignment(
                  studioSwitchIndicatorX(
                      count: _tabCount, index: widget.selectedIndex),
                  0),
              duration: _animationDuration,
              curve: Curves.easeInOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / _tabCount,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Container(
                    decoration: BoxDecoration(
                      color: selectedBg,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                _StudioSwitchItem(
                  // 열리는 화면 제목과 같은 말로(5차).
                  title: studioClipTabName,
                  icon: Icons.subtitles_rounded,
                  isSelected: widget.selectedIndex == studioClipTab,
                  selectedText: selectedText,
                  unselectedText: unselectedText,
                  onTap: () => _handleTap(studioClipTab),
                ),
                _StudioSwitchItem(
                  title: studioVoiceTabName,
                  icon: Icons.graphic_eq_rounded,
                  isSelected: widget.selectedIndex == studioVoiceTab,
                  selectedText: selectedText,
                  unselectedText: unselectedText,
                  onTap: () => _handleTap(studioVoiceTab),
                ),
                if (kVideoStudioEnabled)
                  _StudioSwitchItem(
                    // 옆 칸처럼 한글로(5차). 예전 'Video'.
                    title: studioVideoTabName,
                    icon: Icons.movie_creation_rounded,
                    isSelected: widget.selectedIndex == studioVideoTab,
                    selectedText: selectedText,
                    unselectedText: unselectedText,
                    onTap: () => _handleTap(studioVideoTab),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioSwitchItem extends StatelessWidget {
  const _StudioSwitchItem({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.selectedText,
    required this.unselectedText,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool isSelected;
  final Color selectedText;
  final Color unselectedText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
          button: true,
          selected: isSelected,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: Center(
              child: AnimatedScale(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeInOut,
                scale: isSelected ? 1.04 : 1.0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: isSelected ? 1 : 0.78,
                  // 칸이 좁아지면 이름을 꺾거나 넘치게 두지 않고 줄인다.
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 18,
                            color: isSelected ? selectedText : unselectedText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            title,
                            style: context.texts.labelMedium.copyWith(
                                color:
                                    isSelected ? selectedText : unselectedText,
                                letterSpacing: 0.1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )),
    );
  }
}

/// 바꾸개의 가장 넓은 너비. 자리가 넉넉하면 이 너비다.
const double studioSwitchMaxWidth = 312;

/// 선택 표시를 둘 가로 위치(-1 왼쪽 끝 ~ 1 오른쪽 끝).
///
/// 칸이 하나뿐이면 가운데, 그 밖에는 칸 수에 맞춰 고르게 나눈다.
double studioSwitchIndicatorX({required int count, required int index}) {
  if (count <= 1) return 0;
  final clamped = index.clamp(0, count - 1);
  return -1 + clamped * (2 / (count - 1));
}
