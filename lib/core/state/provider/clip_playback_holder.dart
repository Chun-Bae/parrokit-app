// 새 플레이어를 화면 밖에서 들고 있는 곳(5차 4단계).
//
// 플레이어가 화면과 함께 죽으면, 나갈 때마다 소리 전용 플레이어로 넘겨야
// 하고 그 사이가 끊긴다. 플레이어를 앱이 들고 있으면 화면을 나가도 같은
// 플레이어가 그대로 돈다. 다시 들어오면 멈추지 않고 그 자리에서 영상이
// 다시 보인다.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'package:parrokit/core/content/clip_places.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/native_clip_player_engine.dart';

class ClipPlaybackHolder extends ChangeNotifier {
  ClipPlaybackHolder({NativeClipPlayerEngine Function()? engineOf})
      : _engineOf = engineOf ?? NativeClipPlayerEngine.new {
    // 쇼츠나 문장 소리가 날 때 듣던 것을 멈춘다(5차).
    AudioFocus.instance.registerBackground(_stopForOtherSound);
  }

  /// 다른 소리가 날 때 불린다. 듣는 중이 아니면 아무것도 하지 않는다.
  Future<void> _stopForOtherSound() async {
    if (_engine == null) return;
    await stop();
  }

  final NativeClipPlayerEngine Function() _engineOf;

  NativeClipPlayerEngine? _engine;
  int? _clipId;
  String _title = '';
  bool _disposed = false;

  /// 지금 들고 있는 클립. 없으면 null.
  int? get clipId => _clipId;

  /// 줄에 보일 이름. 플레이어가 읽어 둔 이름을 먼저 쓴다.
  String get title {
    final fromEngine = _engine?.title ?? '';
    return fromEngine.isNotEmpty ? fromEngine : _title;
  }

  /// 한 번이라도 소리가 났는지. 열어만 두고 안 튼 클립에는 줄을 띄우지
  /// 않는다(플레이어를 열기만 해도 줄이 떴다. 5차 4단계).
  bool _everPlayed = false;

  /// 아래에 '듣는 중' 줄을 띄울 만큼 재생이 살아 있는지.
  bool get isActive => _engine != null && _clipId != null && _everPlayed;

  bool get isPlaying => _engine?.isPlaying ?? false;

  NativeClipPlayerEngine? get engine => _engine;

  /// [clipId]를 틀 플레이어를 준다. 이미 그 클립을 들고 있으면 그대로 쓴다.
  ///
  /// 돌려주는 값의 `loaded`가 참이면 영상을 다시 읽을 필요가 없다는 뜻이다.
  ({NativeClipPlayerEngine engine, bool loaded}) engineFor({
    required int clipId,
    required String title,
  }) {
    final same = _clipId == clipId && _engine != null;
    if (same) {
      _title = title;
      return (engine: _engine!, loaded: _engine!.isReady);
    }
    // 다른 클립이면 쓰던 것은 놓는다. 둘이 같이 울리지 않게.
    if (isPlaying) _rememberPlace();
    _engine?.dispose();
    final engine = _engineOf();
    _engine = engine;
    _everPlayed = false;
    _wasPlaying = false;
    _clipId = clipId;
    _title = title;
    engine.addListener(_onEngineChanged);
    _notify();
    return (engine: engine, loaded: false);
  }

  bool _wasPlaying = false;

  void _onEngineChanged() {
    if (_engine?.isPlaying == true) _everPlayed = true;
    if (_wasPlaying && !isPlaying) _rememberPlace();
    _wasPlaying = isPlaying;
    _notify();
  }

  /// 화면을 나간 뒤에 들은 자리를 적는다. 나중에 다시 열면 거기서 잇는다.
  void _rememberPlace() {
    final engine = _engine;
    final clipId = _clipId;
    if (engine == null || clipId == null || !_everPlayed) return;
    if (engine.isReady) unawaited(ClipPlaces.save(clipId, engine.position));
  }

  Future<void> pause() async => _engine?.pause();

  Future<void> resume() async => _engine?.play();

  /// 재생을 멈추고 플레이어를 놓는다('듣는 중' 줄의 닫기).
  Future<void> stop() async {
    if (isPlaying) _rememberPlace();
    final engine = _engine;
    _engine = null;
    _clipId = null;
    _everPlayed = false;
    _wasPlaying = false;
    _title = '';
    if (engine != null) {
      engine.removeListener(_onEngineChanged);
      await engine.dispose();
    }
    _notify();
  }

  /// 알린다. 그리는 중이면 그 프레임이 끝난 뒤에 알린다.
  ///
  /// ClipPlayerScreen.build가 [engineFor]를 부른다(5차 565). 그 자리에서
  /// 바로 notifyListeners를 하면 이 Provider를 듣고 있는 위젯에
  /// markNeedsBuild가 걸려 'setState() or markNeedsBuild() called during
  /// build'가 난다. 클립을 열 때마다 났다. 엔진 쪽 알림도 그리는 중에
  /// 올 수 있어 같은 길로 보낸다.
  void _notify() {
    if (_disposed) return;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    AudioFocus.instance.unregisterBackground(_stopForOtherSound);
    _engine?.removeListener(_onEngineChanged);
    _engine?.dispose();
    _engine = null;
    super.dispose();
  }
}
