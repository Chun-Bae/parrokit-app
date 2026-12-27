import 'dart:async';

import 'package:flutter/widgets.dart';

/// 지금. 테스트에서 시간을 넘길 때만 바꾼다(`refresh_after_away.dart`도 쓴다).
DateTime Function() newDayClock = DateTime.now;

/// 지금 이 기기의 시간대. 테스트에서 옮길 때만 바꾼다.
Duration Function() newDayZone = () => DateTime.now().timeZoneOffset;

/// 날짜가 바뀌면 [onNewDay]를 부른다. 앱으로 돌아왔을 때 보고, 켜 둔 채 자정이
/// 지나면 그때도 본다.
///
/// 앱을 끄지 않고 다음 날 다시 열면 화면은 어제 그린 그대로다. 홈의 '오늘
/// 목표'가 어제 채운 5/5로, 캘린더의 '오늘'이 어제로, '오늘 복습'이 어제 센
/// 수로 남았다(안드로이드 점검 199번, 아이폰도 같다). 밤 11시 55분에 따라
/// 말하기 시작한 사람은 앱을 내리지 않아서, 자정이 지나도 '5/5 오늘 목표 완료'
/// 그대로였다(손님 눈 목록 31 '르2', 12-26).
mixin NewDayOnResume<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;
  late DateTime _day;
  late Duration _zone;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _day = _today();
    _zone = newDayZone();
    _lifecycle = AppLifecycleListener(onResume: _check);
    _waitForMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// 하루가 바뀌는 자리(UTC와의 차이). 비우면 이 기기의 자정이다. 한국 자정에
  /// 돌아오는 것을 보여 주는 화면은 한국 시차를 준다.
  Duration? get dayOffset => null;

  DateTime _today() {
    final offset = dayOffset;
    final now =
        offset == null ? newDayClock() : newDayClock().toUtc().add(offset);
    return DateTime(now.year, now.month, now.day);
  }

  /// 다음 자정에 깨어난다. 잠든 동안에는 타이머가 서지만, 그때는 돌아올 때 본다.
  void _waitForMidnight() {
    final now = newDayClock();
    final day = _today();
    final offset = dayOffset;
    final next = offset == null
        ? DateTime(day.year, day.month, day.day + 1)
        : DateTime.utc(day.year, day.month, day.day + 1).subtract(offset);
    _midnight?.cancel();
    // 1초 늦게 깨어나, 시계가 조금 어긋나도 새 날이 되어 있게 한다.
    _midnight =
        Timer(next.difference(now) + const Duration(seconds: 1), _check);
  }

  void _check() {
    _waitForMidnight();
    final before = _day;
    final today = _today();
    final zoneMoved = newDayZone() != _zone;
    _zone = newDayZone();
    if (today == before) {
      if (zoneMoved) onZoneMoved();
      return;
    }
    _day = today;
    onNewDay(before);
  }

  /// 날짜는 그대로인데 시간대만 바뀌었을 때(여행). 화면이 세는 '오늘'은 같다.
  void onZoneMoved() {}

  /// [before]는 마지막으로 보던 날. 기본은 다시 그리기만 한다.
  void onNewDay(DateTime before) => setState(() {});
}
