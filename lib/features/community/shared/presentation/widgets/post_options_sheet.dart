// 글(투표·질문) 옵션 시트. 셋이 **같은 것을 쓴다**(6차 반복 94).
//
// 댓글 옵션과 같은 까닭이다(반복 92·93). 셋이 같은 네 가지(수정·지우기·
// 차단·신고)를 저마다 적어 두면, 하나만 빠뜨렸을 때 그 화면에서만 안 된다.
// 지우기 확인이 게시판에만 있던 것이 5차 400이고, 같은 꼴로 세 번 더 겪었다.
//
// 셋이 다른 것은 **부르는 이름 하나**뿐이다 - '글'·'투표'·'질문'.
// 제목도 그 이름에서 나온다('$kind 옵션').

import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/board/presentation/board_write_screen.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_confirm.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_block_actions.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_report_actions.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

/// 글 더보기(⋮)를 눌렀을 때.
///
/// [kind]는 화면이 그 글을 부르는 이름이다 - '글'·'투표'·'질문'. 제목과
/// 확인 창과 지운 뒤 알림이 모두 이 말을 쓴다. 셋이 같은 말을 쓰도록
/// **한 곳에서 받는다**(5차 400에서 확인 창 말을 맞춘 것과 같은 결).
///
/// 내 글인지는 **여기서 센다.** 부르는 쪽이 저마다 세면 한 화면만 다르게
/// 셀 수 있다.
Future<void> showPostOptionsSheet({
  required BuildContext context,
  required Post post,
  required String kind,
}) async {
  final currentUser = context.read<UserProvider>().currentUser;
  final isMyPost = currentUser != null && post.authorId == currentUser.id;

  await showCommunityOptionsSheet(
    context: context,
    title: '$kind 옵션',
    actions: [
      if (isMyPost)
        CommunityOptionAction(
          label: '고치기',
          onTap: () => _editPost(context, post),
        ),
      if (isMyPost)
        CommunityOptionAction(
          label: '지우기',
          isDestructive: true,
          onTap: () => _deletePost(context, post, kind),
        ),
      if (!isMyPost)
        buildCommunityBlockAction(
          context: context,
          targetUid: post.authorId,
          targetDisplayName: post.authorNickname,
        ),
      if (!isMyPost)
        buildCommunityReportAction(
          context: context,
          postId: post.id,
          targetAuthorId: post.authorId,
        ),
    ],
  );
}

/// 글쓰기 화면을 고치기로 연다. 셋 다 같은 화면을 쓴다.
Future<void> _editPost(BuildContext context, Post post) async {
  if (!context.mounted) return;
  await pushAppScreen(context, BoardWriteScreen(editPost: post));
}

/// 되돌릴 수 없으니 한 번 묻는다. 게시판만 묻고 있었다(5차 400).
///
/// 지운 뒤에는 그 글 화면을 닫는다 - 지워진 글을 보고 있을 까닭이 없다.
Future<void> _deletePost(
  BuildContext context,
  Post post,
  String kind,
) async {
  final provider = context.read<CommunityProvider>();
  final navigator = Navigator.of(context);
  if (!await confirmDeletePost(context, kind: kind) || !context.mounted) {
    return;
  }
  final deleted = await provider.deletePost(post.id);
  if (!context.mounted) return;
  if (!deleted) {
    showToast(deleteFailedMessage);
    return;
  }
  showToast(postDeletedMessage(kind));
  navigator.maybePop();
}
