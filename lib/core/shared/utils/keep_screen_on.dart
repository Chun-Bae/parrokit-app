import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// 손을 안 대고 보거나 듣는 동안 화면이 저절로 꺼지지 않게 한다.
///
/// 쇼츠를 '자동 넘김'으로 틀어 두면 손을 대지 않는다. 그래서 폰에 정해 둔
/// 시간(보통 30초)이 지나면 화면이 꺼지고 쇼츠도 거기서 멈췄다. 클립을 되풀이해
/// 볼 때도 같았다(손님 눈 목록 29 '수2', 12-26 에뮬레이터).
///
/// 홈 앵무새의 '듣기'와 '따라 말하기'도 같았다. 소리 내어 따라 말하는 중인데 화면이
/// 꺼지고 앵무새도 마이크도 멈췄다(목록 30 '우2'). 아이폰은 영상이 도는 동안은
/// 시스템이 화면을 켜 두지만, 앵무새 말과 마이크에는 그러지 않는다.
///
/// 자막 영상 만들기·클립 옮기기·백업처럼 몇 분씩 기다리는 일도 같다. 손을 안
/// 대고 진행률만 보는데 화면이 꺼지고, 아이폰은 일도 멈췄다(목록 30 '주2').
///
/// 틀어 둔 채 잠든 사람도 있다. [untouched] 동안 화면을 안 만지면 놓아서 폰이
/// 정한 대로 꺼지게 하고, 다시 만지면 이어서 켜 둔다.
class KeepScreenOn {
  KeepScreenOn._();

  static const _channel = MethodChannel('parrokit/screen_on');

  static const untouched = Duration(minutes: 30);

  static final Set<Object> _owners = {};
  static bool _started = false;
  static bool _leftAlone = false;
  static bool _sent = false;
  static Timer? _alone;

  /// 앱을 켤 때 한 번 부른다. 그 전에는 누가 틀고 있는지만 적어 둔다.
  static void start() {
    if (_started || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    _started = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _touched();
  }

  /// 화면은 안 만졌지만 사람이 있다(소리 내어 따라 말했다).
  static void someoneIsHere() {
    if (_started) _touched();
  }

  /// [owner]가 지금 틀고 있는지 알린다. 같은 말을 여러 번 해도 된다.
  static void set(Object owner, bool playing) {
    if (playing ? _owners.add(owner) : _owners.remove(owner)) _apply();
  }

  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _touched();
  }

  static void _touched() {
    _leftAlone = false;
    _alone?.cancel();
    _alone = Timer(untouched, () {
      _leftAlone = true;
      _apply();
    });
    _apply();
  }

  static void _apply() {
    if (!_started) return;
    final on = _owners.isNotEmpty && !_leftAlone;
    if (on == _sent) return;
    _sent = on;
    unawaited(_channel.invokeMethod<void>('set', on).catchError((Object _) {
      // 못 켜 두면 전처럼 폰이 정한 대로 꺼진다.
    }));
  }

  /// [owner]가 지금 화면을 켜 두라고 했는지.
  @visibleForTesting
  static bool heldBy(Object owner) => _owners.contains(owner);

  @visibleForTesting
  static void reset() {
    if (_started) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    }
    _alone?.cancel();
    _alone = null;
    _owners.clear();
    _started = _leftAlone = _sent = false;
  }
}
