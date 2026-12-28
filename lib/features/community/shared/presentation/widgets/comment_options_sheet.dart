// 댓글(답변) 옵션 시트. 게시판·투표·질문이 **같은 것을 쓴다**(6차 반복 92).
//
// 전에는 셋이 같은 다섯 가지(수정·지우기·차단·신고)를 저마다 적어 두었다.
// 게시판만 제 핸들러로 빼 두고(반복 96에 지웠다), 투표와 질문은 화면 안에 글자까지
// 똑같이 베껴 두었다.
//
// 그 베낌이 6차에서 결함 셋을 만들었다.
// - 지우기 확인이 게시판에만 있었다(5차 399·400)
// - 댓글 수정이 아예 없었다. 셋에 따로 붙여야 했다(반복 75)
// - 투표만 댓글에 박힌 옛 이름·사진을 썼다(반복 80)
//
// 한 군데로 모으면 **다음 비대칭이 생길 자리가 없다.**

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/features/community/shared/presentation/comment_edit_dialog.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_confirm.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_block_actions.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_report_actions.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

/// 댓글을 길게 누르거나 더보기(⋮)를 눌렀을 때.
///
/// **지운 댓글에는 아무것도 열지 않는다.** 고치면 '삭제된 댓글입니다' 자리에
/// 글이 되살아나고, 신고·차단도 뜻이 없다(5차 399).
///
/// 내 댓글인지는 **여기서 센다.** 부르는 쪽이 저마다 세면 한 화면만 다르게
/// 셀 수 있다.
Future<void> showCommentOptionsSheet({
  required BuildContext context,
  required String postId,
  required Comment comment,
}) async {
  if (comment.isDeleted) return;

  final currentUser = context.read<UserProvider>().currentUser;
  final isMyComment = currentUser != null && comment.authorId == currentUser.id;

  await showCommunityOptionsSheet(
    context: context,
    title: '댓글 옵션',
    actions: [
      // 글 옵션과 같은 차례다 - 고치기, 지우기(반복 75).
      if (isMyComment)
        CommunityOptionAction(
          label: '고치기',
          onTap: () => _editComment(context, postId, comment),
        ),
      if (isMyComment)
        CommunityOptionAction(
          label: '지우기',
          isDestructive: true,
          onTap: () => _deleteComment(context, postId, comment),
        ),
      if (!isMyComment)
        buildCommunityBlockAction(
          context: context,
          targetUid: comment.authorId,
          targetDisplayName: comment.authorNickname,
          // 읽던 글에 그대로 둔다. 그 댓글 자리가 '차단한 사람의 댓글이에요.'로
          // 바뀌어 말도 따로 하지 않는다. 전에는 댓글 하나를 차단해도 읽던 글을
          // 닫고 커뮤니티 첫 화면으로 보냈다. 글쓴이를 차단했을 때는 그 글이
          // 가려지므로 첫 화면으로 간다.
          onBlocked: _wrotePost(context, postId, comment.authorId)
              ? null
              : () async {},
        ),
      if (!isMyComment)
        buildCommunityReportAction(
          context: context,
          postId: postId,
          commentId: comment.id,
          targetAuthorId: comment.authorId,
        ),
    ],
  );
}

/// [authorId]가 [postId] 글을 쓴 사람인지.
bool _wrotePost(BuildContext context, String postId, String authorId) => context
    .read<CommunityProvider>()
    .posts
    .any((post) => post.id == postId && post.authorId == authorId);

/// 글을 고친다. 지우고 다시 쓰면 '삭제된 댓글입니다'가 남고 좋아요도 잃는다
/// (반복 75).
Future<void> _editComment(
  BuildContext context,
  String postId,
  Comment comment,
) async {
  final provider = context.read<CommunityProvider>();
  final next = await showCommentEditDialog(
    context,
    content: comment.content,
    reply: comment.parentId != null,
  );
  if (next == null || !context.mounted) return;
  // 고친 글도 남에게 보인다. 올릴 때와 같은 문을 지난다(애플 1.2).
  if (!await passCommunityWriteGate(context,
          uid: comment.authorId, texts: [next]) ||
      !context.mounted) {
    return;
  }
  final edited = await provider.updateComment(postId, comment.id, next);
  // 고친 글이 그 자리에 바로 보인다. 못 고쳤을 때만 말한다.
  if (!context.mounted || edited) return;
  showToast(commentEditFailedMessage);
}

/// 되돌릴 수 없으니 한 번 묻는다. 게시판만 묻고 있었다(5차 399).
Future<void> _deleteComment(
  BuildContext context,
  String postId,
  Comment comment,
) async {
  final provider = context.read<CommunityProvider>();
  if (!await confirmDeleteComment(context) || !context.mounted) return;
  final deleted = await provider.deleteComment(postId, comment.id);
  // 그 자리가 '지운 댓글이에요.'로 바뀐다. 못 지웠을 때만 말한다.
  if (!context.mounted || deleted) return;
  showToast(deleteFailedMessage);
}
