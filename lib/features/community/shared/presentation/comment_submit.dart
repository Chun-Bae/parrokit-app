import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/comment_list_scroll.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_action_taps.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';

/// 댓글(답변·답글)을 보내는 몫(정리 잡 반복 363).
///
/// 전에는 이 스물몇 줄이 **게시판·질문·투표 글 보기 셋에 저마다** 있었다
/// (`_submitComment` 둘, `_submitReply` 하나). 그래서 하나만 어긋나는 일이
/// 되풀이됐다 — 투표만 이름 없이 올리고, 화면마다 실패 안내가 다르고
/// ('댓글 등록 실패' 같은 내부 말까지), 실패하면 쓴 글이 사라졌다(5차 398).
///
/// 하는 일은 차례까지 그대로 옮겼다.
/// 1. 빈칸을 걷고, 비었으면 나서지 않는다
/// 2. 로그인하지 않았으면 안내만 하고 돌아선다 — **칸은 아직 안 비운다**
///    거를 말이 있거나 커뮤니티 약속에 동의하지 않아도 같다(2026-12-15)
/// 3. 칸을 비우고 포커스를 푼다(빨라 보이려고 미리 한다)
/// 4. 보낸다
/// 5. 됐으면 목록을 맨 아래로, 안 됐으면 **쓴 글을 돌려주고** 알린다
mixin CommentSubmit<T extends StatefulWidget> on CommentListScroll<T> {
  /// [controller]에 적힌 글을 [postId]의 댓글로 보낸다.
  ///
  /// 못 올렸을 때의 말은 답글을 쓰는 중이었는지에 따라 '답글'·'댓글'로
  /// 가린다. [failedAsReply]를 주면 그 값으로 고정한다 — 질문 화면은 답변이든
  /// 답글이든 늘 '답글'이라 한다(지금 동작, 반복 361).
  Future<void> submitComment({
    required String postId,
    required TextEditingController controller,
    required FocusNode focusNode,
    bool? failedAsReply,
  }) async {
    final text = controller.text.trim();
    if (text.isEmpty) return;

    final user = signedInUserOrNotify(context);
    if (user == null) return;

    // 거를 말과 커뮤니티 약속 동의(애플 1.2). 칸은 아직 안 비운다 - 막히면
    // 쓴 글을 고쳐 다시 보내야 한다.
    if (!await passCommunityWriteGate(context, uid: user.id, texts: [text]) ||
        !mounted) {
      return;
    }

    controller.clear();
    focusNode.unfocus();

    final provider = context.read<CommunityProvider>();
    final notifications = context.read<CommunityNotificationProvider?>();
    // 답글을 쓰는 중이었는지는 보내기 전에 잡아 둔다. 성공하면 provider가
    // 지운다. 입력칸·툴팁은 '답글'이라 하면서 실패 안내만 '댓글'이었다(5차 398).
    final replying = failedAsReply ?? provider.replyingToIn(postId) != null;
    final success = await provider.addComment(
      postId,
      text,
      authorId: user.id,
      authorNickname: user.displayName ?? commentUnknownNickname,
      authorAvatarUrl: user.photoUrl,
    );

    if (success) {
      scrollToBottom();
      unawaited(notifications?.askAfterWrite());
    } else if (mounted) {
      // 미리 비우는 건 반응이 빨라 보이려는 것이지, 실패했을 때 사용자가
      // 다시 타이핑해야 한다는 뜻은 아니다. 쓴 글을 돌려준다.
      controller.text = text;
      showToast(
          provider.errorMessage ?? commentSendFailedText(replying: replying));
    }
  }
}
