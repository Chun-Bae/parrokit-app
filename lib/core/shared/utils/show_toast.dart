import 'package:flutter/material.dart';
import 'app_logger.dart';
import 'toast_over_sheet.dart';
import 'undo_toast.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// 다 보일 때까지 다음 토스트가 지우지 못하게 잡아 둔 말과 그것이 뜬 곳.
/// 잡아 둔 것이 여럿이면 마지막 것이다(먼저 뜬 것은 저절로 먼저 사라진다).
Object? _held;
ScaffoldMessengerState? _heldBy;

/// [shown]이 스스로 사라질 때까지 다음 [showToast]가 지우지 않고 뒤에 줄 서게
/// 한다. 가끔 뜨는 말(레벨이 올랐다)에만 쓴다. 전에는 홈에서 레벨이 오르면 곧바로
/// 온 '크래커 +3개'가 그 말을 덮어 1초도 안 보였다(12-26).
void holdToast(
  ScaffoldMessengerState messenger,
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> shown,
) {
  _held = shown;
  _heldBy = messenger;
  shown.closed.whenComplete(() {
    if (!identical(_held, shown)) return;
    _held = null;
    _heldBy = null;
  });
}

/// 토스트가 떠 있는 시간. 스무 글자까지는 2.5초, 더 길면 글자마다 0.1초씩 늘려
/// 6초까지.
///
/// 전에는 모두 2.5초였다. '5분 이하 영상만 넣을 수 있어요. 사진 앱에서 쓸 부분만
/// 잘라 주세요.'처럼 두 문장이면 다 읽기 전에 사라졌다(손님 눈 목록 38 '페2',
/// 12-26 에뮬레이터).
Duration toastDuration(String msg) =>
    Duration(milliseconds: (2500 + (msg.length - 20) * 100).clamp(2500, 6000));

/// 토스트 메시지 표시.
///
/// 화면이 아직 없거나(앱 시작 전) 테스트처럼 바인딩이 없는 데서 불러도
/// 터지지 않는다. 알리지 못하면 로그만 남긴다(5차 382).
///
/// 아래에서 올라온 창이 떠 있으면 그 창 위에 띄운다([showToastOverSheet]). 화면
/// 아래의 알림은 창 뒤에 깔려 안 보인다.
///
/// [hold]면 이 말도 다음 토스트가 지우지 못한다([holdToast]). [action]이 있으면
/// 단추를 함께 띄우고, 누를 만큼 더 오래 둔다.
void showToast(
  String msg, {
  bool hold = false,
  ({String label, VoidCallback onPressed})? action,
}) {
  ScaffoldMessengerState? messenger;
  try {
    messenger = scaffoldMessengerKey.currentState;
  } catch (error) {
    AppLogger.w('🍞 Toast (no binding): $msg');
    return;
  }
  if (messenger == null) {
    AppLogger.w('🍞 Toast (no messenger): $msg');
    return;
  }
  final overSheet = openSheetOverlay;
  if (overSheet != null) {
    showToastOverSheet(
      overSheet,
      msg,
      duration: action == null
          ? toastDuration(msg)
          // 화면 읽기로는 시간 안에 단추까지 가기 어렵다.
          : actionToastPersists(overSheet.context)
              ? const Duration(seconds: 30)
              : undoToastDuration,
      action: action,
    );
    AppLogger.d('[🍞] $msg');
    return;
  }
  hideToastOverSheet();
  if (!identical(_heldBy, messenger)) messenger.hideCurrentSnackBar();
  final shown = messenger.showSnackBar(
    SnackBar(
      content: Text(msg),
      duration: action == null ? toastDuration(msg) : undoToastDuration,
      persist: action != null && actionToastPersists(messenger.context),
      action: action == null
          ? null
          : SnackBarAction(label: action.label, onPressed: action.onPressed),
      // margin은 floating일 때만 쓸 수 있다. 테마가 floating이 아닌 곳에서는
      // SnackBar를 만들다 멈춰(assertion) 아무것도 안 보였다(5차).
      // 여기서 직접 정해 테마와 상관없이 뜨게 한다.
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(32, 0, 32, 80),
    ),
  );
  if (hold) holdToast(messenger, shown);

  AppLogger.d('[🍞] $msg');
}
