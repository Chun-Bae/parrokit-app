// 댓글 글을 고치는 창(6차 반복 75, 사용자 요청).
//
// 전에는 댓글을 고칠 길이 없었다. 글에는 '수정'이 있는데(BoardWriteScreen),
// 댓글 옵션에는 지우기·차단·신고뿐이었다. 오타를 바로잡으려면 지우고 다시
// 써야 했는데, **댓글 지우기는 흔적을 남긴다**(status만 'deleted'로 바꾸고
// '이 댓글은 삭제된 댓글입니다.'를 넣는다. 규칙도 delete를 막는다). 그래서
// 오타 하나에 그 자리가 영구히 남고 좋아요 수도 잃었다.
//
// 게시판·투표·질문 셋이 같은 창을 쓴다. 셋이 저마다 만들면 또 갈라진다
// (지우기 확인이 게시판에만 있던 것이 5차 399·400이다).

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';

/// 고친 글을 돌려준다. 취소했거나 바뀐 것이 없으면 null.
///
/// 바뀐 것이 없으면 null을 돌려주므로 부르는 쪽이 서버를 부르지 않는다.
/// 글 고치기와 같은 결이다(`noChangesMessage`).
Future<String?> showCommentEditDialog(
  BuildContext context, {
  required String content,
  bool reply = false,
}) =>
    showDialog<String>(
      context: context,
      builder: (ctx) => _CommentEditDialog(
        before: content,
        kind: reply ? '답글' : '댓글',
      ),
    );

class _CommentEditDialog extends StatefulWidget {
  const _CommentEditDialog({required this.before, required this.kind});

  final String before;
  final String kind;

  @override
  State<_CommentEditDialog> createState() => _CommentEditDialogState();
}

class _CommentEditDialogState extends State<_CommentEditDialog> {
  /// **창이 스스로 들고 스스로 버린다.** 밖에서 만들어 넘기고 showDialog가
  /// 끝날 때 버렸더니, 창의 위젯이 아직 살아 있는 사이에 버려져
  /// `_dependents.isEmpty` 단정이 터졌다(이 창을 넣으며 겪었다).
  late final TextEditingController _controller =
      TextEditingController(text: widget.before)..addListener(_onChanged);

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  /// 저장을 막는 까닭. 꺼진 단추만 보고는 왜 안 되는지 알 수 없다(5차 312).
  String? get _blocked {
    final now = _controller.text.trim();
    if (now.isEmpty) return '${widget.kind}을 적어야 고칠 수 있어요.';
    // 글 고치기·프로필과 같은 말을 쓴다(5차 444의 한 곳에서 꺼낸다).
    if (now == widget.before.trim()) return noChangesMessage;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final blocked = _blocked;
    final short = isShortScreen(context);
    return AlertDialog(
      // 가로로 눕힌 폰에서 자판이 뜨면 칸이 다 안 들어간다(12-25). 밀리게 하고,
      // 낮은 화면에서는 칸과 바깥 여백을 줄여 적는 줄이 보이게 한다.
      scrollable: true,
      insetPadding:
          EdgeInsets.symmetric(horizontal: 40, vertical: short ? 8 : 24),
      key: const ValueKey('comment-edit-dialog'),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg)),
      title: Text('${widget.kind} 고치기',
          style: const TextStyle(fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('comment-edit-input'),
            controller: _controller,
            autofocus: true,
            minLines: short ? 1 : 2,
            maxLines: short ? 2 : 6,
            decoration: InputDecoration(
              hintText: commentInputHint(replying: widget.kind == '답글'),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (blocked != null) ...[
            const SizedBox(height: 8),
            Text(blocked,
                key: const ValueKey('comment-edit-blocked'),
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('취소', style: TextStyle(color: colors.onSurfaceVariant)),
        ),
        FilledButton(
          key: const ValueKey('comment-edit-save'),
          onPressed: blocked != null
              ? null
              : () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('저장'),
        ),
      ],
    );
  }
}
