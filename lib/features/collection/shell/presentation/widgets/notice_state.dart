import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

/// 알림 옆에 두는 단추.
typedef NoticeAction = ({String label, VoidCallback onTap});

/// 시트 안에 잠시 띄우는 알림을 다루는 몫(정리 잡 반복 105).
///
/// 토스트·스낵바는 **시트 뒤에 깔려 보이지 않는다**(5차 390·392). 그래서
/// 문장 상세와 낱말 상세가 시트 안에 제 알림을 그려 띄운다.
///
/// 전에는 이 넷이 **두 시트에 똑같이** 있었다 — 칸 둘(`notice`·`noticeTimer`),
/// 띄우기, 누르면 지우기, 떠날 때 타이머 끄기. 낱말 쪽 주석에
/// "문장 상세와 같다(390)"라고 적혀 있었을 만큼 **같은 것을 두 벌 들고
/// 있었다.** 한쪽의 시간을 고치면 다른 쪽은 4초로 남는다.
mixin NoticeState<T extends StatefulWidget> on State<T> {
  /// 지금 띄운 알림. 없으면 null.
  String? notice;

  /// 그 알림에 달린 단추. 없으면 null.
  NoticeAction? noticeAction;

  /// 스스로 사라지게 하는 타이머.
  Timer? noticeTimer;

  /// 알림이 스스로 사라지기까지.
  static const Duration noticeDuration = Duration(seconds: 4);

  /// 알림을 띄운다. 잠시 뒤 스스로 사라진다.
  void showNotice(String message, {NoticeAction? action}) {
    if (!mounted) return;
    setState(() {
      notice = message;
      noticeAction = action;
    });
    noticeTimer?.cancel();
    // 누를 단추('음성 받기')가 달린 알림은 누를 만큼 더 둔다.
    final duration = message == ttsNoVoiceHint || action != null
        ? undoToastDuration
        : noticeDuration;
    noticeTimer = Timer(duration, () {
      if (mounted) setState(() => notice = null);
    });
  }

  /// 눌러서 바로 지운다.
  void hideNotice() {
    noticeTimer?.cancel();
    setState(() => notice = null);
  }

  /// 떠날 때 타이머를 끈다.
  ///
  /// `dispose`를 가로채지 않고 부르는 쪽이 짚어 부른다. 두 시트의 `dispose`는
  /// 끄는 차례가 저마다 있다(문장 쪽은 메모 저장이 섞여 있다) — 가로채면
  /// 그 차례가 바뀐다.
  void disposeNotice() {
    noticeTimer?.cancel();
  }
}

/// 알림 띠 오른쪽의 단추. [action]이 없으면 자리를 차지하지 않는다.
class NoticeActionButton extends StatelessWidget {
  const NoticeActionButton(this.action, {super.key, required this.onTap});

  final NoticeAction? action;

  /// 누르면 알림을 거둔다.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => switch (action) {
        null => const SizedBox.shrink(),
        final action => TextButton(
            key: const ValueKey('notice-action'),
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.inversePrimary),
            onPressed: () {
              onTap();
              action.onTap();
            },
            child: Text(action.label),
          ),
      };
}
