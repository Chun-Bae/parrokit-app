import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/community/notification/domain/entities/community_notification_item.dart';
import 'package:parrokit/features/community/notification/presentation/utils/notification_text.dart';
import 'package:parrokit/data/models/post.dart';

class CommunityNotificationTile extends StatelessWidget {
  final CommunityNotificationItem item;
  final VoidCallback onTap;

  /// 이 알림 하나를 지운다. 없으면 단추를 그리지 않는다.
  final VoidCallback? onDelete;

  const CommunityNotificationTile({
    super.key,
    required this.item,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color: item.isRead
          ? colorScheme.surface
          : colorScheme.primary.withValues(alpha: 0.04),
      child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding:
                  EdgeInsets.fromLTRB(16, 16, onDelete == null ? 12 : 0, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildLeadingIcon(colorScheme),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title.isEmpty
                                    ? '새 알림'
                                    : displayNotificationTitle(
                                        item.title, item.boardType),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: item.isRead
                                      ? FontWeight.w500
                                      : FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _UnreadDot(isRead: item.isRead),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          displayNotificationBody(item.body, item.boardType),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        // 여기 있던 '게시판'·'질문'·'투표' 칩은 왼쪽 그림과 같은
                        // 말이라 뺐다(12-29).
                        Text(
                          _formatRelativeTime(item.createdAt),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 하나만 지우려면 줄을 옆으로 밀어야만 했다(손님 눈 목록 32 '으2').
                  if (onDelete != null)
                    IconButton(
                      key: ValueKey('delete-notification-${item.id}'),
                      tooltip: '이 알림 지우기',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      color: colorScheme.onSurfaceVariant,
                      onPressed: onDelete,
                    ),
                ],
              ),
            ),
          )),
    );
  }

  Widget _buildLeadingIcon(ColorScheme colorScheme) {
    final iconData = _iconForBoardType(item.boardType);
    final backgroundColor =
        _backgroundColorForBoardType(colorScheme, item.boardType);
    final foregroundColor =
        _foregroundColorForBoardType(colorScheme, item.boardType);

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
      ),
      child: Icon(iconData,
          size: 20,
          color: foregroundColor,
          semanticLabel: _boardName(item.boardType)),
    );
  }

  /// 화면 읽기에 그림 대신 들려주는 게시판 이름. 커뮤니티 탭 이름과 같다.
  String _boardName(String boardType) => switch (boardType) {
        questionPostType => '질문',
        votePostType => '투표',
        _ => '게시판',
      };

  IconData _iconForBoardType(String boardType) {
    switch (boardType) {
      case questionPostType:
        return Icons.quiz_rounded;
      case votePostType:
        return Icons.how_to_vote_rounded;
      default:
        return Icons.forum_rounded;
    }
  }

  Color _backgroundColorForBoardType(
      ColorScheme colorScheme, String boardType) {
    switch (boardType) {
      case questionPostType:
        return colorScheme.secondaryContainer.withValues(alpha: 0.55);
      case votePostType:
        return colorScheme.tertiaryContainer.withValues(alpha: 0.45);
      default:
        return colorScheme.primaryContainer.withValues(alpha: 0.45);
    }
  }

  Color _foregroundColorForBoardType(
      ColorScheme colorScheme, String boardType) {
    switch (boardType) {
      case questionPostType:
        return colorScheme.onSecondaryContainer;
      case votePostType:
        return colorScheme.onTertiaryContainer;
      default:
        return colorScheme.onPrimaryContainer;
    }
  }

  /// 글·댓글과 같은 함수로 시각을 적는다(5차).
  ///
  /// 전에는 여기서 따로 셈해서, 글 목록은 기기 시간대로 바꿔 적는데
  /// (toLocal) 알림만 그대로 적었다. 시각이 UTC로 오면 날짜가 하루
  /// 어긋날 수 있었다.
  String _formatRelativeTime(DateTime createdAt) =>
      formatCommunityTimeAgo(createdAt);
}

class _UnreadDot extends StatelessWidget {
  final bool isRead;

  const _UnreadDot({required this.isRead});

  @override
  Widget build(BuildContext context) {
    if (isRead) {
      return const SizedBox(width: 8);
    }

    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      label: unreadNotificationMark,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: colorScheme.primary,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
