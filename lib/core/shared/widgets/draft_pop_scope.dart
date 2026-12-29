import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/widgets/swipe_pop_scope.dart';

/// 쓰던 내용을 버리고 나갈지 묻는다. 버리면 true.
Future<bool> confirmDiscardDraft(BuildContext context) async {
  final discard = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      // 전에는 제목 아래에 '지금 나가면 쓴 내용이 사라져요.'가 있었다. 제목과
      // 같은 말이다(12-28).
      title: const Text('쓰던 내용을 버릴까요?'),
      actions: [
        TextButton(
          key: const ValueKey('draft-keep'),
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('계속 쓰기'),
        ),
        TextButton(
          key: const ValueKey('draft-discard'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child:
              Text('버리기', style: TextStyle(color: dialogContext.tokens.danger)),
        ),
      ],
    ),
  );
  return discard ?? false;
}

/// 자동 채우기(뜻·발음·예문 생성)가 도는 중에 나갈지 묻는다. 나가면 true.
///
/// 채우는 동안에는 아직 달라진 칸이 없어 묻지 않고 닫혔다. 하루 횟수나 패롯은
/// 쓰였는데 받은 예문은 닫힌 창과 함께 사라졌다(사용자 제보 2026-12-28).
Future<bool> confirmLeaveWhileFilling(BuildContext context) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('채우는 중이에요'),
      content: const Text('지금 나가면 채운 것을 받지 못해요.'),
      actions: [
        TextButton(
          key: const ValueKey('fill-leave'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child:
              Text('나가기', style: TextStyle(color: dialogContext.tokens.danger)),
        ),
        TextButton(
          key: const ValueKey('fill-wait'),
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('기다리기'),
        ),
      ],
    ),
  );
  return leave ?? false;
}

/// 글쓰기 화면(커뮤니티 게시판·질문·투표, 문장 추가)을 감싼다. 쓰던 내용이 있으면 닫기(X)·
/// 뒤로·밀어서 닫기 때 한 번 묻는다(5차). 예전엔 X 한 번에 쓰던 글이 사라졌다.
///
/// 저장에 성공해 닫을 때는 Navigator.pop을 바로 부른다(이 확인을 거치지 않는다).
class DraftPopScope extends StatelessWidget {
  const DraftPopScope({
    super.key,
    required this.hasDraft,
    this.filling = false,
    this.onDiscard,
    required this.child,
  });

  final bool hasDraft;

  /// 자동 채우기가 도는 중인지. 그동안에는 적은 것이 없어도 닫을 때 묻는다.
  final bool filling;

  /// '버리기'를 골랐다. 화면이 닫히기 전에 부른다.
  final VoidCallback? onDiscard;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SwipePopScope(
      canPop: !hasDraft && !filling,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final ask = filling ? confirmLeaveWhileFilling : confirmDiscardDraft;
        if (!await ask(context)) return;
        onDiscard?.call();
        navigator.pop();
      },
      child: child,
    );
  }
}

/// 댓글·답변 칸처럼 입력 칸 하나만 있는 화면을 감싼다. 칸에 적힌 글이 있으면
/// 뒤로·밀어서 닫기 때 [DraftPopScope]처럼 묻는다.
///
/// 글 상세(게시판·질문·투표)에서 댓글을 적다 뒤로를 누르면 묻지 않고 나가
/// 적은 글이 사라졌다(안드로이드 점검 139 — 글쓰기 화면은 63번부터 묻는다).
/// 칸의 글이 바뀔 때마다 다시 따지므로 화면이 setState를 하지 않아도 된다.
class DraftFieldPopScope extends StatelessWidget {
  const DraftFieldPopScope(
      {super.key, required this.controller, required this.child});

  final TextEditingController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, page) =>
          DraftPopScope(hasDraft: value.text.trim().isNotEmpty, child: page!),
      child: child,
    );
  }
}
