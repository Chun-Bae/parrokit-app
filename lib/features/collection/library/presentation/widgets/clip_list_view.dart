import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/clip_backup_action.dart';
import 'storage_state_label.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/data/local/app_database.dart' show Tag;
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:provider/provider.dart';
import 'episode_thumbnail.dart';
import 'lazy_clip_thumbnail.dart';
import 'swipe_action_tile.dart';
import 'mini_chip.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';

class ClipListView extends StatelessWidget {
  const ClipListView({
    super.key,
    required this.items,
    required this.onOpen,
    this.selectionMode = false,
    this.selectedClipIds = const <int>{},
    this.onToggleSelection,
    this.resolveThumb,
    this.showHeader = true,
    this.folderGoneWith,
    this.onAddClip,
  });

  /// 이 클립을 지우면 비어서 함께 사라지는 폴더의 이름. 없으면 null.
  final String? Function(ClipItem item)? folderGoneWith;

  /// 빈 목록에 '클립 추가' 단추를 둘 때 부른다. 전에는 "오른쪽 위 + 단추로…"라는
  /// 글이 다른 곳의 단추를 가리켰고, 거기서는 두 번 눌러야 했다(12-28).
  final VoidCallback? onAddClip;

  /// 위에 '클립' 제목을 붙일지. 새 클립 화면은 자기 제목이 있어 끈다.
  final bool showHeader;

  final List<ClipItem> items;
  final ValueChanged<ClipItem> onOpen;
  final bool selectionMode;
  final Set<int> selectedClipIds;
  final ValueChanged<ClipItem>? onToggleSelection;
  final ImageProvider<Object>? Function(ClipItem item)? resolveThumb;

  /// 저장 상태. 위치 이름 대신 '이 기기에만 / 백업됨 / 서버에만'으로 적는다(5차).
  Widget? _buildStorageChip(BuildContext context, ClipItem item) {
    final storageMode = item.clip.storageMode;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final label = storageStateLabel(storageMode, onDevice: item.onDevice);

    if (label == null) return null;

    final isCloud = storageMode == ClipStorageConstants.storageModeGoogleDrive;

    final background = switch (storageMode) {
      ClipStorageConstants.storageModeLocal =>
        cs.secondaryContainer.withValues(alpha: 0.55),
      ClipStorageConstants.storageModeServer =>
        cs.tertiaryContainer.withValues(alpha: 0.55),
      _ when isCloud => cs.primaryContainer.withValues(alpha: 0.55),
      _ => cs.secondaryContainer.withValues(alpha: 0.55),
    };

    final foreground = switch (storageMode) {
      ClipStorageConstants.storageModeLocal =>
        cs.onSecondaryContainer.withValues(alpha: 0.9),
      ClipStorageConstants.storageModeServer =>
        cs.onTertiaryContainer.withValues(alpha: 0.9),
      _ when isCloud => cs.onPrimaryContainer.withValues(alpha: 0.9),
      _ => cs.onSecondaryContainer.withValues(alpha: 0.9),
    };

    // 글자만 든 네모였는데, 줄마다 떠 있어 눈에 거슬렸다. 아이콘을 붙이고
    // 면을 낮춰 상태 표시로 읽히게 한다(5차 565, 사용자 요청).
    final icon = switch (storageMode) {
      ClipStorageConstants.storageModeLocal => Icons.phone_iphone_rounded,
      ClipStorageConstants.storageModeServer =>
        item.onDevice ? Icons.cloud_done_rounded : Icons.cloud_outlined,
      _ when isCloud => Icons.cloud_rounded,
      _ => Icons.phone_iphone_rounded,
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshClipListAfterStorageChange(
    ClipProvider provider,
  ) async {
    await provider.selectCollection(provider.selectedCollectionId);
  }

  Future<bool> _moveToServer(
    ClipProvider provider,
    ClipItem item,
  ) async {
    final success = await provider.moveClipToServer(item.clip.id);
    if (!success) return false;

    await _refreshClipListAfterStorageChange(provider);
    return true;
  }

  /// 저장 위치는 구독이 정한다(5차 5단계). 구독자는 누르면 서버에 백업하고,
  /// 아니면 까닭과 구독 화면으로 가는 길을 알린다.
  Future<void> _backUpClip(
    BuildContext context,
    ClipItem item, {
    required VoidCallback onApplied,
  }) async {
    onApplied();
    if (isBackedUp(item.clip.storageMode)) {
      showAlreadyBackedUp();
      return;
    }
    if (!ensureBackupAllowed(context)) return;
    final provider = context.read<ClipProvider>();
    final success = await _moveToServer(provider, item);
    if (!success) return;
    showToast(backupDoneMessage(1));
  }

  Widget _buildSwipeAction({
    required Color color,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: double.infinity,
            color: color,
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: AppTextScale.labelSmall.copyWith(color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteClip(BuildContext context, ClipItem item) async {
    final folder = folderGoneWith?.call(item);
    final backedUp = isBackedUp(item.clip.storageMode);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg)),
        title: Text(
          '클립을 지울까요?',
          style: Theme.of(dialogContext)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        // 되돌릴 수 없는 것인데 전에는 '지울까요?'와 제목뿐이라, 영상까지
        // 사라지는지 알 수 없었다(12-26).
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.clip.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                      color: context.tokens.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                [
                  backedUp
                      ? '서버에 백업한 것까지 영상과 자막이 모두 사라져요.'
                      : '영상과 자막이 함께 사라져요.',
                  if (folder != null) "'$folder' 폴더도 비어서 함께 사라져요.",
                  cannotUndoMessage,
                ].join('\n'),
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                      color: context.tokens.textPrimary,
                    ),
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(
              foregroundColor: context.tokens.textSecondary,
              textStyle: const TextStyle(fontWeight: FontWeight.w600),
            ),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.danger,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: const Text('지우기'),
          ),
        ],
      ),
    );

    if (ok == true) {
      if (!context.mounted) return;
      final ok2 =
          await context.read<ClipProvider>().deleteClipById(item.clip.id);

      if (!context.mounted) return;
      // ✅ showToast 사용
      showToast(ok2 ? '지웠어요.' : '지우지 못했어요. 다시 해 주세요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(slivers: buildSlivers(context));
  }

  /// 다른 스크롤 영역(예: 상위 화면의 [CustomScrollView])에 이어붙일 수
  /// 있도록 슬리버 목록만 뽑아낸 것. [build]도 이 목록을 그대로 사용한다.
  List<Widget> buildSlivers(BuildContext context) {
    // Remove unused cs
    final tick =
        context.select<TagFilterProvider, int>((p) => p.resultsVersion);
    final loading = context.select<TagFilterProvider, bool>((p) => p.isLoading);

    return [
      // ✅ 헤더는 고정 (애니메이션 X)
      if (showHeader)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              '클립',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
        ),

      // ✅ 로딩 시엔 스켈레톤만
      if (loading)
        const _SkeletonSliver()
      else if (items.isEmpty)
        SliverFillRemaining(
          child: AppEmptyState(
            icon: Icons.video_library_outlined,
            title: '아직 클립이 없어요',
            actionLabel: onAddClip == null ? null : '클립 추가',
            onAction: onAddClip,
            compact: true,
          ),
        )
      else
        // ✅ 데이터일 때만 리스트 렌더
        SliverList.separated(
          itemCount: items.length,
          itemBuilder: (ctx, i) {
            final item = items[i];
            final clip = item.clip;
            // 플레이어·구간 목록과 같은 모양으로 보인다. 예전에는
            // '00분 06초'라 6초짜리 클립에 '00분'이 붙었다(5차).
            final dur = clipClock(clip.durationMs);
            final swipeKey = GlobalKey<SwipeActionTileState>();

            ImageProvider? thumbProvider;
            if (item.thumbnail != null) {
              thumbProvider = MemoryImage(item.thumbnail!);
            } else if (resolveThumb != null) {
              thumbProvider = resolveThumb!(item);
            }
            final storageChip = _buildStorageChip(ctx, item);

            // ⬇️ 여기서 아이템만 애니메이션 적용
            return _FadeSlideIn(
              index: i,
              version: tick, // 태그 결과 바뀔 때만 애니 시작
              child: selectionMode
                  ? _SelectableClipTile(
                      imageProvider: thumbProvider,
                      duration: dur,
                      title: clip.title,
                      storageChip: storageChip,
                      tags: item.tags,
                      selected: selectedClipIds.contains(clip.id),
                      onTap: onToggleSelection == null
                          ? null
                          : () => onToggleSelection!(item),
                    )
                  : SwipeActionTile(
                      key: swipeKey,
                      // 칸 수 × 공통 너비(문장·단어 목록과 같은 치수). 300이면
                      // 줄을 거의 다 덮어 어떤 클립을 다루는지 안 보였고,
                      // 그 안에 삭제가 있었다(5차).
                      actionWidth: swipeActionSlotWidth * 3,
                      actions: [
                        _buildSwipeAction(
                          color: context.tokens.info,
                          icon: Icons.edit_rounded,
                          label: '편집',
                          onTap: () async {
                            final clipProvider = context.read<ClipProvider>();
                            // 보던 콜렉션 이름. 고른 것이 없거나 목록에 없으면 null.
                            final collectionName = clipProvider.collections
                                .where((c) =>
                                    c.id == clipProvider.selectedCollectionId)
                                .firstOrNull
                                ?.name;
                            final ok = await context.push<bool>(
                              AppRoutes.clipsEditPathOf(clip.id,
                                  collectionName: collectionName),
                            );
                            if (ok == true && context.mounted) {
                              clipProvider.backToCollections();
                              clipProvider.loadCollections();
                            }
                          },
                        ),
                        if (item.onDevice)
                          _buildSwipeAction(
                            color: context.tokens.warning,
                            icon: Icons.backup_rounded,
                            // 위치를 고르는 것이 아니라 하는 일을 적는다(5차).
                            label: '백업',
                            onTap: () => _backUpClip(
                              context,
                              item,
                              onApplied: () => swipeKey.currentState?.close(),
                            ),
                          )
                        else
                          _buildSwipeAction(
                            color: context.tokens.warning,
                            icon: Icons.download_rounded,
                            label: '받기',
                            onTap: () {
                              swipeKey.currentState?.close();
                              showToast('영상을 받고 있어요.');
                              unawaited(context
                                  .read<ClipProvider>()
                                  .keepOnDevice([clip.id]));
                            },
                          ),
                        _buildSwipeAction(
                          color: context.tokens.danger,
                          icon: Icons.delete_rounded,
                          label: '지우기',
                          onTap: () => _confirmDeleteClip(context, item),
                        ),
                      ],
                      child: InkWell(
                        onTap: () {
                          // 열린 줄은 닫기만 한다(문장·단어 목록과 같다).
                          if (swipeKey.currentState?.isOpen ?? false) {
                            swipeKey.currentState?.close();
                            return;
                          }
                          onOpen(item);
                        },
                        child: Semantics(
                            button: true,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (thumbProvider != null)
                                    EpisodeThumbnail(
                                        imageProvider: thumbProvider,
                                        duration: dur)
                                  else
                                    LazyClipThumbnail(
                                        clip: clip, duration: dur),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          clip.title,
                                          // 한 줄이면 앞이 같은 제목('… 1화',
                                          // '… 2화')을 가릴 수 없다.
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            if (storageChip != null)
                                              storageChip,
                                            ...tagMiniChips(ctx, [
                                              for (final t in item.tags) t.name
                                            ]),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 백업과 지우기는 줄을 옆으로 밀어야만 나왔다.
                                  // 밀기 어려운 사람도 누르면 열린다(손님 눈 목록
                                  // 32 '으2', 12-26).
                                  IconButton(
                                    key: ValueKey('clip-actions-${clip.id}'),
                                    tooltip: '클립 메뉴',
                                    icon: const Icon(Icons.more_vert_rounded),
                                    color: Theme.of(ctx)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    onPressed: () {
                                      final row = swipeKey.currentState;
                                      if (row == null) return;
                                      row.isOpen ? row.close() : row.open();
                                    },
                                  ),
                                ],
                              ),
                            )),
                      ),
                    ),
            );
          },
          separatorBuilder: selectionMode
              ? (_, __) => const SizedBox.shrink()
              : (ctx, __) => Divider(
                    height: 1,
                    color: Theme.of(ctx)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.6),
                  ),
        ),

      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ];
  }
}

class _SelectableClipTile extends StatelessWidget {
  const _SelectableClipTile({
    required this.imageProvider,
    required this.duration,
    required this.title,
    required this.storageChip,
    required this.tags,
    required this.selected,
    required this.onTap,
  });

  final ImageProvider<Object>? imageProvider;
  final String duration;
  final String title;
  final Widget? storageChip;
  final List<Tag> tags;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final toggleSelection = onTap;
    final selectedColor = cs.primaryContainer.withValues(alpha: 0.65);

    return Material(
      color: selected ? selectedColor : cs.surface,
      child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: selected,
                    onChanged: toggleSelection == null
                        ? null
                        : (_) => toggleSelection(),
                  ),
                  const SizedBox(width: 2),
                  EpisodeThumbnail(
                      imageProvider: imageProvider, duration: duration),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (storageChip != null) storageChip!,
                              ...tagMiniChips(
                                  context, [for (final t in tags) t.name]),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )),
    );
  }
}

class _FadeSlideIn extends StatelessWidget {
  const _FadeSlideIn({
    required this.child,
    required this.index,
    required this.version, // 태그 결과 버전 (변경될 때만 애니 트리거)
  });

  final Widget child;
  final int index;
  final int version;

  @override
  Widget build(BuildContext context) {
    // version 이 바뀌면 Key가 달라져서 새 애니메이션 시작
    return TweenAnimationBuilder<double>(
      key: ValueKey('ani_${version}_$index'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 10),
          child: child,
        ),
      ),
    );
  }
}

class _LineSkeleton extends StatelessWidget {
  const _LineSkeleton();
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);
    return Container(
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    );
  }
}

class _SkeletonSliver extends StatelessWidget {
  const _SkeletonSliver();

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: 8,
      itemBuilder: (_, __) => const _LineSkeleton(),
    );
  }
}
