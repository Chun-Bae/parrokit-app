import 'dart:async';

import 'package:flutter/material.dart';

/// 이만큼 기다려도 안 끝나면 기다리는 표시를 보인다. 금방 끝나는 일에 번쩍이지
/// 않게 조금 둔다.
const Duration waitSignDelay = Duration(milliseconds: 400);

/// [work]가 끝나기를 기다린다. 길어지면 빙글이를 띄우고, 빙글이 밖을 누르거나 뒤로
/// 가면 그만 기다리고 null을 돌려준다.
///
/// 누르고 몇 초 걸리는 일에 쓴다. 표시가 없으면 안 눌린 줄 알고 또 누르거나 다른
/// 곳으로 갔다가, 잊을 만할 때 창이 뜬다(12-29).
Future<T?> waitOrGiveUp<T>(BuildContext context, Future<T> work) async {
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  if (navigator == null) return work;
  final gaveUp = Completer<T?>();
  DialogRoute<void>? sign;
  final timer = Timer(waitSignDelay, () {
    if (!navigator.mounted) return;
    final route = sign = DialogRoute<void>(
      context: navigator.context,
      barrierLabel: '그만두기',
      builder: (_) => const Center(
        child: CircularProgressIndicator(
          key: ValueKey('wait-sign'),
          semanticsLabel: '기다리는 중',
        ),
      ),
    );
    unawaited(navigator.push(route).whenComplete(() {
      if (!gaveUp.isCompleted) gaveUp.complete();
    }));
  });
  try {
    return await Future.any<T?>([work, gaveUp.future]);
  } finally {
    timer.cancel();
    if (sign case final route? when route.isActive) {
      navigator.removeRoute(route);
    }
  }
}
