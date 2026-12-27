import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 전화가 울리거나 통화하는 중인지(안드로이드만).
///
/// 전화를 팝업으로 받으면 앱이 앞에 그대로 있다. 그러면 혼자 말하는 홈의
/// 앵무새가 벨소리와 통화 위로 계속 말하고, 따라 말하기는 통화를 들으려 했다
/// (손님 눈 목록 24 '머2', 12-25). 아이폰은 전화가 오면 시스템이 소리를 멈춘다.
///
/// 클립은 소리 차례를 잡고 있어 시스템이 알아서 멈추고 이어 준다. 여기는 다른
/// 앱의 음악과 겹쳐 나도록 차례를 잡지 않는 소리(앵무새, 쇼츠)만 쓴다.
class CallState {
  CallState._();

  static const _channel = MethodChannel('parrokit/call_state');

  static const _ringing = 1;
  static const _inCall = 2;

  /// 카카오톡 같은 앱의 통화.
  static const _inAppCall = 3;

  static final ValueNotifier<bool> busy = ValueNotifier(false);

  static bool _started = false;

  /// 통화가 아닌 때를 한 번이라도 봤는지. 다른 앱이 통화 상태를 켜 놓고 안 끄는
  /// 폰이 있다. 앱을 켤 때부터 그랬으면 통화로 보지 않는다 - 앵무새가 영영 말을
  /// 안 하게 된다.
  static bool _sawQuiet = false;

  static Timer? _recheck;

  /// 이 폰이 바뀌는 순간을 알려 주는지. 안드로이드 11까지는 안 알려 준다.
  static bool _tells = true;
  static DateTime? _glanced;

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static void start() {
    if (_started || !_android) return;
    _started = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'mode') take(call.arguments as int);
    });
    unawaited(refresh());
    unawaited(_channel.invokeMethod<bool>('tells').then((v) {
      _tells = v ?? true;
    }).catchError((Object _) {/* 모르면 알려 주는 것으로 본다. */}));
  }

  /// 소리를 내는 동안 자주 부른다. 바뀌는 순간을 안 알려 주는 폰에서만 2초에 한
  /// 번 묻는다.
  static void glance() {
    if (_tells) return;
    final now = DateTime.now();
    final last = _glanced;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return;
    }
    _glanced = now;
    unawaited(refresh());
  }

  /// 지금 상태를 다시 묻는다. 안드로이드 11까지는 바뀌는 순간을 알려 주지 않는다.
  static Future<void> refresh() async {
    if (!_android) return;
    try {
      final mode = await _channel.invokeMethod<int>('mode');
      if (mode != null) take(mode);
    } catch (_) {/* 모르면 통화가 아닌 것으로 본다. */}
  }

  @visibleForTesting
  static void take(int mode) {
    final now = mode == _ringing ||
        mode == _inCall ||
        (mode == _inAppCall && _sawQuiet);
    if (mode == 0) _sawQuiet = true;
    _recheck?.cancel();
    _recheck = null;
    // 끝났다는 알림을 놓쳐도 조용한 채로 남지 않게 한다.
    if (now) _recheck = Timer(const Duration(seconds: 2), refresh);
    busy.value = now;
  }

  @visibleForTesting
  static void reset() {
    _recheck?.cancel();
    _recheck = null;
    _started = false;
    _sawQuiet = false;
    _tells = true;
    _glanced = null;
    busy.value = false;
  }
}
