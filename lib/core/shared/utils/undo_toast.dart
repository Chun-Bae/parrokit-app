import 'package:flutter/material.dart';

/// 되돌리기 단추가 떠 있는 시간. 읽고 놀라서 누를 만큼은 둔다.
const Duration undoToastDuration = Duration(seconds: 6);

/// 되돌렸을 때와 못 되돌렸을 때.
const String undoneMessage = '되돌렸어요.';
const String undoFailedMessage = '되돌리지 못했어요. 다시 시도해 주세요.';

/// 단추가 달린 띠를 시간이 지나도 둘지. [SnackBar.persist]를 적지 않으면 늘
/// 남아 목록을 가린다. 화면 읽기를 쓰면 시간 안에 단추까지 가기 어려워 남겨 둔다.
bool actionToastPersists(BuildContext context) =>
    MediaQuery.maybeAccessibleNavigationOf(context) ?? false;

/// 지웠다고 알리면서 '되돌리기'를 함께 띄운다.
///
/// 화면이 닫히거나 탭을 옮긴 뒤에도 눌리므로 [BuildContext] 대신
/// [ScaffoldMessengerState]를 받는다. [onUndo]가 던지면 못 되돌렸다고 알린다.
void showUndoToast(
  ScaffoldMessengerState messenger,
  String message, {
  required Future<void> Function() onUndo,
  String undone = undoneMessage,
}) {
  void say(String text) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: undoToastDuration,
      persist: actionToastPersists(messenger.context),
      action: SnackBarAction(
        label: '되돌리기',
        onPressed: () async {
          try {
            await onUndo();
          } catch (_) {
            say(undoFailedMessage);
            return;
          }
          say(undone);
        },
      ),
    ));
}

/// 할 일이 하나 있는 말을 단추와 함께 띄운다(막힌 것을 풀러 가기 같은 것).
void showActionToast(
  ScaffoldMessengerState messenger,
  String message, {
  required String label,
  required VoidCallback onPressed,
}) {
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: undoToastDuration,
      persist: actionToastPersists(messenger.context),
      action: SnackBarAction(label: label, onPressed: onPressed),
    ));
}
