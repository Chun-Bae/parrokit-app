import 'dart:async';

import 'package:flutter/material.dart';

/// 창 위에 띄우는 알림.
///
/// 알림(SnackBar)은 화면의 Scaffold가 그린다. 아래에서 올라온 창은 그 화면을
/// 덮으므로, 창 안에서 누른 일의 답이 창 뒤에 깔려 아무 일도 없는 것처럼 보였다.
/// 창마다 따로 고쳐 왔는데 새 창이 생길 때마다 또 빠졌다. 창이 떠 있으면
/// `showToast`가 그 창 위에 그린다(12-29).
final List<NavigatorState> _sheetNavigators = [];

/// [sheet]가 닫힐 때까지 [navigator]에 창이 떠 있다고 적어 둔다.
Future<T?> trackOpenSheet<T>(NavigatorState navigator, Future<T?> sheet) {
  _sheetNavigators.add(navigator);
  return sheet.whenComplete(() => _sheetNavigators.remove(navigator));
}

/// 맨 위에 뜬 창이 얹힌 곳. 창이 없으면 null이다.
OverlayState? get openSheetOverlay {
  for (final navigator in _sheetNavigators.reversed) {
    if (navigator.mounted) return navigator.overlay;
  }
  return null;
}

OverlayEntry? _shown;

/// 창 위에 띄운 알림을 거둔다. 없으면 아무 일도 없다.
void hideToastOverSheet() {
  final entry = _shown;
  _shown = null;
  if (entry == null) return;
  if (entry.mounted) entry.remove();
}

/// [overlay] 맨 위에 [message]를 [duration] 동안 띄운다. 앞서 띄운 것은 거둔다.
void showToastOverSheet(
  OverlayState overlay,
  String message, {
  required Duration duration,
  ({String label, VoidCallback onPressed})? action,
}) {
  hideToastOverSheet();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _ToastOverSheet(
      message: message,
      duration: duration,
      action: action,
      onDone: () {
        if (identical(_shown, entry)) hideToastOverSheet();
      },
    ),
  );
  _shown = entry;
  overlay.insert(entry);
}

/// 알림(SnackBar)과 같은 색·글씨·모양으로 그린다.
class _ToastOverSheet extends StatefulWidget {
  const _ToastOverSheet({
    required this.message,
    required this.duration,
    required this.action,
    required this.onDone,
  });

  final String message;
  final Duration duration;
  final ({String label, VoidCallback onPressed})? action;
  final VoidCallback onDone;

  @override
  State<_ToastOverSheet> createState() => _ToastOverSheetState();
}

class _ToastOverSheetState extends State<_ToastOverSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 180));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fade.forward();
    _timer = Timer(widget.duration, () async {
      await _fade.reverse().orCancel.catchError((_) {});
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).snackBarTheme;
    final cs = Theme.of(context).colorScheme;
    final action = widget.action;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Positioned(
      left: 32,
      right: 32,
      // 자판이 올라와 있으면 그 위에 띄운다.
      bottom: keyboard > 0 ? keyboard + 16 : 80,
      // 단추가 없으면 손가락을 그대로 지나 보낸다. 알림에 가린 창의 단추도 눌린다.
      child: IgnorePointer(
        ignoring: action == null,
        child: FadeTransition(
          opacity: _fade,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Material(
                  key: const ValueKey('toast-over-sheet'),
                  color: theme.backgroundColor ?? cs.inverseSurface,
                  elevation: theme.elevation ?? 6,
                  shape: theme.shape,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, action == null ? 14 : 4,
                        action == null ? 16 : 8, action == null ? 14 : 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(widget.message,
                              style: theme.contentTextStyle ??
                                  TextStyle(color: cs.onInverseSurface)),
                        ),
                        if (action != null)
                          TextButton(
                            style: TextButton.styleFrom(
                                foregroundColor: theme.actionTextColor),
                            onPressed: () {
                              widget.onDone();
                              action.onPressed();
                            },
                            child: Text(action.label),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
