import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/features/community/shell/domain/data/community_filters.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/features/community/shell/presentation/community_shell_screen.dart';

/// 거르는 줄의 종류. 게시판(칩)·질문(상태+정렬)·투표(세그먼트) 셋이다.
enum CommunityFilterRow { board, question, vote }

/// 커뮤니티 탭에 맞는 거르는 줄(정리 잡 반복 287).
///
/// 전에는 이 줄이 탭 번호를 따로 셈했다(게시판 0·질문 1·그 밖 투표). 화면은
/// '문장 탭이 가운데 끼었으니 1을 뺀다'로 맞춰 넘겼다 — 같은 차례를 두 곳에서
/// 손으로 맞춘 것이라, 탭을 하나 더 끼우면 엉뚱한 줄이 뜬다. 이제 탭 이름으로
/// 고른다. 문장 탭은 거르는 줄이 화면 안에 있어 여기까지 오지 않지만, 전처럼
/// 게시판 줄로 둔다.
CommunityFilterRow filterRowForTab(int tab) => switch (tab) {
      CommunityShellScreen.questionTab => CommunityFilterRow.question,
      CommunityShellScreen.voteTab => CommunityFilterRow.vote,
      _ => CommunityFilterRow.board,
    };

/// 게시판 칩 줄 높이. 가로 스크롤이라 바깥에서 높이를 정해 줘야 한다.
///
/// 44로 둔다. 전에는 36이어서 손가락으로 누를 영역이 권장 최소치(44pt)보다
/// 작았다. SizedBox가 ListView를 가두니 칩 안에서 영역을 더 줄 수도 없었다.
/// 질문·투표 탭의 세그먼트 컨트롤도 44를 넘기므로 세 탭 높이가 맞는다.
const double _boardChipHeight = 44;

class CommunityShellFiltersSection extends StatelessWidget {
  const CommunityShellFiltersSection({
    super.key,
    required this.row,
    required this.selectedBoardFilter,
    required this.selectedQuestionStatus,
    required this.selectedQuestionSort,
    required this.selectedVoteFilter,
    required this.onBoardFilterSelected,
    required this.onQuestionStatusSelected,
    required this.onQuestionSortSelected,
    required this.onVoteFilterSelected,
  });

  final CommunityFilterRow row;
  final String selectedBoardFilter;
  final String selectedQuestionStatus;
  final String selectedQuestionSort;
  final String selectedVoteFilter;
  final ValueChanged<String> onBoardFilterSelected;
  final ValueChanged<String> onQuestionStatusSelected;
  final ValueChanged<String> onQuestionSortSelected;
  final ValueChanged<String> onVoteFilterSelected;

  @override
  Widget build(BuildContext context) {
    if (row == CommunityFilterRow.board) {
      // 가로 스크롤 목록이라 높이를 정해 줘야 한다. 세그먼트는 내용에 맞춰 늘어난다.
      return SizedBox(
        height: _boardChipHeight,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          itemCount: CommunityFilters.board.length,
          itemBuilder: (context, index) {
            final filter = CommunityFilters.board[index];
            return Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _BoardChip(
                label: filter,
                isSelected: selectedBoardFilter == filter,
                onTap: () => onBoardFilterSelected(filter),
              ),
            );
          },
        ),
      );
    }

    if (row == CommunityFilterRow.question) {
      // 거르기와 정렬을 한 줄에 같이 두되 따로 고른다. 전에는 다섯 칸을
      // 한 세그먼트에 넣어 '답변 대기'를 보면서 '공감 순'으로 볼 수 없었다
      // (5차).
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: LayoutBuilder(builder: (context, box) {
          final compactSort = questionSortIsCompact(
              box.maxWidth, MediaQuery.textScalerOf(context).scale(14) / 14);
          return Row(
            children: [
              Expanded(
                child: AppSegmentedTabs(
                  selectedIndex: CommunityFilters.questionStatus
                      .indexOf(selectedQuestionStatus)
                      .clamp(0, CommunityFilters.questionStatus.length - 1),
                  onChanged: (index) => onQuestionStatusSelected(
                      CommunityFilters.questionStatus[index]),
                  segments: [
                    for (final filter in CommunityFilters.questionStatus)
                      AppSegment(label: filter),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _QuestionSortButton(
                selected: selectedQuestionSort,
                onSelected: onQuestionSortSelected,
                compact: compactSort,
              ),
            ],
          );
        }),
      );
    }

    // '랜덤 보기'는 예전 이름이라 목록의 첫 항목으로 맞춰 읽는다.
    final voteFilter = selectedVoteFilter == '랜덤 보기'
        ? CommunityFilters.vote[0]
        : selectedVoteFilter;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: AppSegmentedTabs(
        selectedIndex: CommunityFilters.vote
            .indexOf(voteFilter)
            .clamp(0, CommunityFilters.vote.length - 1),
        onChanged: (index) =>
            onVoteFilterSelected(CommunityFilters.vote[index]),
        segments: [
          for (var i = 0; i < CommunityFilters.vote.length; i++)
            AppSegment(label: CommunityFilters.vote[i], icon: _voteIcon(i)),
        ],
      ),
    );
  }

  static IconData _voteIcon(int index) => switch (index) {
        0 => Icons.style_rounded,
        1 => Icons.menu,
        2 => Icons.how_to_vote_rounded,
        _ => Icons.timer_off_rounded,
      };
}

/// 질문 정렬 고르기. 칸을 적게 쓰려고 세그먼트 대신 눌러서 고르는 메뉴로 둔다.
/// 질문 줄이 좁아 정렬 단추를 그림만으로 줄여야 하는지.
///
/// 화면·글씨를 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서는 '최신 순' 단추가
/// 자리를 차지해 상태 세 칸의 글자가 절반으로 줄고 서로 붙었다(손님 눈 목록 11
/// '르', 12-24 에뮬레이터). 세 칸과 정렬 단추가 제 크기로 들어가는 데는 글씨
/// 1배에서 280쯤이 든다. 그보다 좁으면 정렬은 그림만 둔다 - 무엇으로 정렬하는지는
/// 길게 누르면 뜨는 말과 화면 읽기가 알려 준다.
bool questionSortIsCompact(double width, double textScale) =>
    width < 280 * textScale;

class _QuestionSortButton extends StatelessWidget {
  const _QuestionSortButton({
    required this.selected,
    required this.onSelected,
    this.compact = false,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  /// 좁을 때 이름을 빼고 그림만 둔다.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 단추가 제 바탕색을 칠해서 초점 덮개가 그 밑에 깔렸다 — Tab이 여기 서도 아무
    // 표시가 없었다(손님 눈 목록 14 '미', 12-24 에뮬레이터). 띠를 두른다.
    return KeyboardFocusRing(
      color: cs.onSurface,
      borderRadius: BorderRadius.circular(AppRadius.full),
      child: PopupMenuButton<String>(
        key: const ValueKey('question-sort'),
        tooltip: compact ? '정렬: $selected' : '정렬',
        initialValue: selected,
        onSelected: onSelected,
        itemBuilder: (context) => [
          for (final sort in CommunityFilters.questionSort)
            PopupMenuItem<String>(value: sort, child: Text(sort)),
        ],
        child: Semantics(
          button: true,
          child: Container(
            height: _boardChipHeight,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            child: compact
                ? Icon(Icons.sort_rounded, size: 20, color: cs.onSurface)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(selected,
                          style: context.texts.bodyMedium
                              .copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 2),
                      Icon(Icons.keyboard_arrow_down,
                          size: 18, color: cs.onSurface),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _BoardChip extends StatelessWidget {
  const _BoardChip(
      {required this.label, required this.isSelected, required this.onTap});

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDropdown = label == '최신';

    // 고른 갈래는 색으로만 보였다. 화면 읽기에 '고름'과 단추임을 알린다
    // (손님 눈 목록 5 '허', 12-24).
    //
    // 전에는 `GestureDetector`라 자판 초점을 받지 못했다 — Tab이 위 탭에서 첫 글로
    // 건너뛰어, 자판으로는 갈래를 고를 수 없었다(손님 눈 목록 13 '디', 12-24
    // 에뮬레이터). 손가락으로 누를 때의 모습은 그대로 두고(물결·덮개 없음), 자판
    // 초점은 띠로 보인다.
    return Semantics(
      button: true,
      selected: isSelected,
      child: KeyboardFocusRing(
        color: cs.onSurface,
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: isSelected ? cs.primary : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: context.texts.bodyMedium.copyWith(
                      color: isSelected ? cs.onPrimary : cs.onSurface,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w600),
                ),
                if (isDropdown) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.keyboard_arrow_down,
                      color: isSelected ? cs.onPrimary : cs.onSurface,
                      size: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
