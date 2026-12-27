import 'dart:async';

import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';

/// 목록을 못 불러왔을 때. 비어 있는 것([AppEmptyState])과 다르게 말한다.
///
/// [offline]이면 인터넷이 돌아올 때 스스로 다시 부른다. 지하철 터널을 지나온 사람이
/// 단추를 누르지 않아도 된다(손님 눈 목록 28 '포2', 12-26).
class LoadFailedState extends StatefulWidget {
  const LoadFailedState({
    super.key,
    required this.offline,
    required this.onRetry,
    this.compact = false,
  });

  /// 인터넷이 끊겨서 못 불러왔는지. 다른 까닭이면 되풀이해 부르지 않는다.
  final bool offline;
  final VoidCallback onRetry;

  /// 목록 안에 끼워 넣을 때처럼 자리가 좁으면 true.
  final bool compact;

  static const Duration checkEvery = Duration(seconds: 5);

  /// 처음 몇 번은 자주 본다. 꺼진 앱에서 알림을 눌러 막 켠 때는 인터넷이 되는데도
  /// 서버에 닿기 전이라 실패하고, 몇 초면 된다(손님 눈 목록 28 '호2').
  static const Duration checkSoon = Duration(seconds: 1);
  static const int soonTimes = 5;

  @override
  State<LoadFailedState> createState() => _LoadFailedStateState();
}

class _LoadFailedStateState extends State<LoadFailedState> {
  Timer? _timer;
  int _checks = 0;

  @override
  void initState() {
    super.initState();
    if (widget.offline) _checkLater();
  }

  void _checkLater() => _timer = Timer(
        _checks++ < LoadFailedState.soonTimes
            ? LoadFailedState.checkSoon
            : LoadFailedState.checkEvery,
        () => unawaited(_check()),
      );

  Future<void> _check() async {
    // 앱을 내렸거나 다른 화면에 덮여 있으면 묻지 않는다.
    final state = WidgetsBinding.instance.lifecycleState;
    final shown = (state == null || state == AppLifecycleState.resumed) &&
        TickerMode.of(context);
    final back = shown && await hasInternet();
    if (!mounted) return;
    _checkLater();
    if (back) widget.onRetry();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppEmptyState(
        icon: Icons.cloud_off_rounded,
        title: loadFailedMessage,
        description: widget.offline ? '인터넷 연결을 확인해 주세요.' : '잠시 뒤 다시 해 주세요.',
        actionLabel: '다시 불러오기',
        onAction: widget.onRetry,
        compact: widget.compact,
      );
}
