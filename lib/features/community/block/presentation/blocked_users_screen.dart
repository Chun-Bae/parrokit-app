import 'package:flutter/material.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_avatar.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_block_text.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final TextEditingController _identifierController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<BlockProvider>().loadBlockedUsers();
    });
  }

  @override
  void dispose() {
    _identifierController.dispose();
    super.dispose();
  }

  Future<void> _handleBlock() async {
    final identifier = _identifierController.text.trim();
    if (identifier.isEmpty) return;

    final currentUser = context.read<UserProvider>().currentUser;
    final currentDisplayName = currentUser?.displayName?.trim();
    if (currentDisplayName != null &&
        currentDisplayName.isNotEmpty &&
        currentDisplayName == identifier) {
      showToast(blockSelfMessage);
      return;
    }

    final blockProvider = context.read<BlockProvider>();
    final success = await blockProvider.blockUserByDisplayName(identifier);
    if (!mounted) return;

    if (!success) {
      showToast(blockProvider.errorMessage ?? blockFailedMessage);
      return;
    }

    await context.read<CommunityProvider>().fetchPosts(refresh: true);
    if (!mounted) return;

    _identifierController.clear();
    showToast(blockedMessage);
  }

  Future<void> _handleUnblock(String blockedUserId) async {
    final blockProvider = context.read<BlockProvider>();
    final success = await blockProvider.unblockUser(blockedUserId);
    if (!mounted) return;

    if (!success) {
      showToast(blockProvider.errorMessage ?? unblockFailedMessage);
      return;
    }

    await context.read<CommunityProvider>().fetchPosts(refresh: true);
    if (!mounted) return;

    // 풀면 이름이 목록에서 사라져, 잘못 눌렀을 때 누구였는지 알 길이 없었다.
    final communityProvider = context.read<CommunityProvider>();
    showUndoToast(
      ScaffoldMessenger.of(context),
      unblockedMessage,
      onUndo: () async {
        if (!await blockProvider.blockUserByUid(blockedUserId)) {
          throw StateError('block rejected');
        }
        await communityProvider.fetchPosts(refresh: true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final blockProvider = context.watch<BlockProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text(blockedUsersTitle),
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // '닉네임을 적어 차단할 수 있어요.'라는 글은 뺐다. 칸 이름이 그 말을
            // 한다(12-28).
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _identifierController,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: '차단할 닉네임',
                    ),
                    onSubmitted: (_) => _handleBlock(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                // 빈 칸에서 눌러도 아무 반응이 없었다(5차). 닉네임을 넣어야 켜진다.
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _identifierController,
                  builder: (context, value, _) => FilledButton(
                    key: const ValueKey('block-submit'),
                    onPressed:
                        blockProvider.isLoading || value.text.trim().isEmpty
                            ? null
                            : _handleBlock,
                    child: blockProvider.isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('차단'),
                  ),
                ),
              ],
            ),
            // '차단 목록' 머리는 뺐다. 화면 이름('차단한 사용자')이 같은 말이다.
            const SizedBox(height: AppSpacing.lg),
            Expanded(
              child: blockProvider.isLoading &&
                      blockProvider.blockedUsers.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : blockProvider.blockedUsers.isEmpty
                      ? (blockProvider.loadFailed
                          ? LoadFailedState(
                              offline: blockProvider.loadFailedOffline,
                              onRetry: () => context
                                  .read<BlockProvider>()
                                  .loadBlockedUsers(),
                            )
                          // 다른 목록 화면과 같은 빈 화면 모양을 쓴다. 차단하면
                          // 무엇이 가려지는지는 차단할 때 묻는 창이 말한다.
                          : const AppEmptyState(
                              icon: Icons.block_rounded,
                              title: '아직 차단한 사용자가 없어요.',
                            ))
                      : RefreshIndicator(
                          onRefresh: () =>
                              context.read<BlockProvider>().loadBlockedUsers(),
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: blockProvider.blockedUsers.length,
                            separatorBuilder: (context, index) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final user = blockProvider.blockedUsers[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CommunityAvatar(
                                  photoUrl: user.photoUrl,
                                  backgroundColor:
                                      colorScheme.surfaceContainerHighest,
                                ),
                                title: Text(
                                    shownName(user.displayName,
                                        commentUnknownNickname),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                trailing: TextButton(
                                  onPressed: blockProvider.isLoading
                                      ? null
                                      : () => _handleUnblock(user.id),
                                  child: const Text(unblockLabel),
                                ),
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
