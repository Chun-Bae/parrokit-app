import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// 이어폰 단추를 받아 움직이는 화면(클립 플레이어, 쇼츠).
abstract interface class EarphoneTarget {
  bool get earphonePlaying;

  /// 한 번 누르면 멈추고, 다시 누르면 잇는다.
  void earphoneToggle();

  /// 두 번 누르면 다음(1), 세 번 누르면 이전(-1).
  void earphoneSkip(int step);
}

/// 앱을 보고 있을 때 누른 이어폰 단추와, 이어폰이 빠진 순간을 화면에 전한다
/// (안드로이드만. 손님 눈 목록 27 '조2', 12-26).
///
/// 전에는 영상을 보며 이어폰 단추를 누르면 멈추기만 하고 다시 눌러도 이어지지
/// 않았다. 그 멈춤도 알림용 소리가 차례를 뺏어서 생긴 것이라, 알림에는 '패로킷
/// 실행 중'이라는 빈 재생 카드가 남았다. 이어폰을 빼면 소리가 스피커로 그대로
/// 이어졌다. 아이폰은 시스템 플레이어가 둘 다 알아서 한다.
///
/// 앱을 내린 뒤에는 알림에 띄운 소리가 단추를 직접 받는다(audio_bg.dart).
class EarphoneButtons {
  EarphoneButtons._();

  static const _channel = MethodChannel('parrokit/earphone');

  static final List<EarphoneTarget> _targets = [];

  /// 앱을 내려 화면이 안 보이는지. 이때 화면의 영상을 그대로 틀면 재생 카드도 없이
  /// 소리만 난다(손님 눈 목록 28 '토2', 12-26 에뮬레이터).
  static bool get appAway => switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.paused ||
        AppLifecycleState.hidden ||
        AppLifecycleState.detached =>
          true,
        _ => false,
      };

  /// 이어폰이 빠질 때마다 하나씩 는다. 화면 없이 말하는 소리(홈 앵무새)가 듣는다.
  static final ValueNotifier<int> unplugged = ValueNotifier(0);

  static bool _started = false;

  /// 빠지는 순간을 듣기 시작한다. 여러 번 불러도 된다.
  static void start() {
    if (_started || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _started = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'unplugged') unplug();
    });
  }

  static void add(EarphoneTarget target) {
    start();
    _targets
      ..remove(target)
      ..add(target);
  }

  static void remove(EarphoneTarget target) => _targets.remove(target);

  /// 단추를 받을 화면. 소리를 내고 있는 것이 먼저, 없으면 나중에 연 것.
  static EarphoneTarget? get _current {
    for (final target in _targets.reversed) {
      if (target.earphonePlaying) return target;
    }
    return _targets.isEmpty ? null : _targets.last;
  }

  static void toggle() => _current?.earphoneToggle();

  static void skip(int step) => _current?.earphoneSkip(step);

  /// 이어폰이 빠졌다. 내던 소리를 모두 멈춘다.
  @visibleForTesting
  static void unplug() {
    for (final target in List.of(_targets)) {
      if (target.earphonePlaying) target.earphoneToggle();
    }
    unplugged.value++;
  }

  @visibleForTesting
  static void reset() {
    _targets.clear();
    _started = false;
  }
}
