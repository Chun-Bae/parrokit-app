import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:shimmer/shimmer.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';

class BoardPostAuthorRow extends StatelessWidget {
  const BoardPostAuthorRow({
    super.key,
    required this.post,
    required this.currentUser,
    required this.cachedAuthor,
    required this.isMe,
    required this.timeAgoText,
  });

  final Post post;
  final AppUser? currentUser;
  final AppUser? cachedAuthor;
  final bool isMe;
  final String timeAgoText;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final author = liveCommunityAuthor(
      isMine: isMe,
      currentUser: currentUser,
      cached: cachedAuthor,
      storedName: post.authorNickname,
      storedPhotoUrl: post.authorAvatarUrl,
    );
    final photoUrl = author.photoUrl;
    final displayName = author.name;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.surfaceContainerHigh,
            ),
            child: ClipOval(
              child: (photoUrl != null && photoUrl.isNotEmpty)
                  ? CachedNetworkImage(
                      imageUrl: photoUrl,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Shimmer.fromColors(
                        baseColor: colorScheme.surfaceContainerHigh,
                        highlightColor: colorScheme.surfaceContainer,
                        child: Container(color: colorScheme.surface),
                      ),
                      errorWidget: (context, url, error) => Icon(Icons.person,
                          size: 30, color: colorScheme.onSurfaceVariant),
                    )
                  : Icon(Icons.person,
                      size: 30, color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 10),
          // 이름이 길면 화면 밖으로 잘렸다(손님 눈 목록 31 '느2').
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  timeAgoText,
                  style: context.texts.bodyLarge
                      .copyWith(color: context.tokens.textTertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
