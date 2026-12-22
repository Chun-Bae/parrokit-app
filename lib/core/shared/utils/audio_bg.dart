// audio_bg.dart
import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// 백그라운드 소리 핸들러를 얻는 길(정리 잡 반복 331).
///
/// 클립 플레이어는 [BgAudio]를 곧바로 부르지 않고 이것을 받아 쓴다. 그래서
/// 테스트는 audio_service 없이 가짜 핸들러를 넘겨 백그라운드 재생·멈춤과
/// 시크를 돌려 볼 수 있다.
typedef BgAudioHandlerOf = Future<AudioHandler> Function();

/// 앱의 백그라운드 소리 핸들러가 [AudioHandler] 위에 더 가진 것(정리 잡 반복 450).
///
/// 전에는 부르는 곳 다섯이 `(handler as dynamic).loadSourceLocal(...)`처럼
/// 불렀다. 이름이나 이름 붙은 인자를 틀려도 컴파일이 못 잡고, 실행 중에 난
/// NoSuchMethodError는 부르는 곳의 넓은 catch에 묻혀 **조용히 안 들렸다.**
/// 이제 이 타입으로 캐스팅해 부른다. 테스트의 가짜 핸들러도 이것을 따른다.
abstract interface class LocalSourceAudioHandler implements AudioHandler {
  /// 소리 없이 미리 읽어만 둔다. 알림은 띄우지 않는다.
  Future<void> prepareSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
  });

  /// 기기 파일을 읽고 알림(지금 듣는 것)을 띄운다.
  Future<void> loadSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
    String? title,
    String? subtitle,
    Uri? artUri,
    bool sourceReady = false,
  });

  /// 지금 재생 위치.
  Duration get position;
}

/// 백그라운드 재생 설정. 테스트가 값을 볼 수 있게 밖에 둔다.
const bgAudioServiceConfig = AudioServiceConfig(
  androidNotificationChannelId: 'parrokit.audio',
  // 안드로이드 설정 > 알림에 보이는 이름. 앱 글처럼 한국어로(12-20).
  androidNotificationChannelName: '재생',
  // 작은 아이콘은 흰 실루엣이어야 한다. 기본값(런처 아이콘)은 바탕이 꽉 차서
  // 알림에 파란 동그라미만 보였다(안드로이드 점검 12-20).
  androidNotificationIcon: 'drawable/ic_stat_parrokit',
  androidNotificationOngoing: true,
  androidStopForegroundOnPause: true,
  // 재생을 끝낸 뒤 이어폰 단추로 '이어 듣기'를 하지 않는다. 켜 두면(기본값) 끝난
  // 뒤에도 안드로이드가 이어폰 단추를 이 앱으로 보내, 알림 단추 수신기(안드로이드
  // 점검 165)가 앱을 화면 없이 깨운다. 이 앱은 끝난 클립을 이어 틀 길이 없어
  // 깨어나도 할 일이 없다. 끄면 멈출 때 재생 알림도 떼어 남기지 않고 지운다.
  // 재생 중의 알림 단추·이어폰 단추는 그대로 먹는다.
  androidResumeOnClick: false,
);

/// 백그라운드 오디오를 위한 싱글톤 래퍼
class BgAudio {
  BgAudio._();
  static final BgAudio instance = BgAudio._();

  AudioHandler? _handler;
  Future<AudioHandler>? _booting;

  /// 항상 같은 AudioHandler 인스턴스를 돌려주는 보장된 엔트리 포인트
  Future<AudioHandler> ensureAudioHandler() {
    // 이미 완성된 instance 있으면 즉시 반환
    if (_handler != null) return Future.value(_handler);

    // init 중이면 그 Future 반환 (race 방지)
    if (_booting != null) return _booting!;

    // 처음 딱 한 번만 init
    return _booting = _init();
  }

  Future<AudioHandler> _init() async {
    try {
      final handler = await AudioService.init(
        builder: () => _BgAudioHandler.instance,
        config: bgAudioServiceConfig,
      );
      _handler = handler;
      return handler;
    } catch (_) {
      // 실패한 Future를 _booting에 그대로 들고 있으면, 그 뒤의 모든 호출이
      // 같은 실패를 돌려받는다. 한 번 넘어지면 앱이 꺼질 때까지 백그라운드
      // 오디오가 영영 안 살아난다. 비워 두고 다음에 다시 해 보게 한다.
      _booting = null;
      rethrow;
    }
  }
}

class _BgAudioHandler extends BaseAudioHandler
    with SeekHandler
    implements LocalSourceAudioHandler {
  // 싱글톤 인스턴스
  static final _BgAudioHandler instance = _BgAudioHandler._internal();

  final _player = AudioPlayer();

  // 로컬만 쓸 거라 파일 경로(절대경로)만 기억
  String? _currentPath;
  Duration? _clipStart;
  Duration? _clipEnd;

  _BgAudioHandler._internal() {
    _player.playbackEventStream.listen((e) {
      playbackState.add(
        playbackState.value.copyWith(
          controls: [
            MediaControl.skipToPrevious,
            _player.playing ? MediaControl.pause : MediaControl.play,
            MediaControl.stop,
            MediaControl.skipToNext,
          ],
          processingState: switch (_player.processingState) {
            ProcessingState.idle => AudioProcessingState.idle,
            ProcessingState.loading => AudioProcessingState.loading,
            ProcessingState.buffering => AudioProcessingState.buffering,
            ProcessingState.ready => AudioProcessingState.ready,
            ProcessingState.completed => AudioProcessingState.completed,
          },
          playing: _player.playing,
          updatePosition: _player.position,
          bufferedPosition: _player.bufferedPosition,
          speed: _player.speed,
        ),
      );
    });
  }

  AudioSource _buildSource() {
    final base = AudioSource.uri(Uri.file(_currentPath!));
    if (_clipStart != null || _clipEnd != null) {
      return ClippingAudioSource(
        start: _clipStart,
        end: _clipEnd,
        child: base,
      );
    }
    return base;
  }

  /// 소리를 실제로 읽어 올리는 곳. 읽는 데 시간이 걸린다.
  Future<void> _applySource({
    required String absolutePath,
    required double speed,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
  }) async {
    _currentPath = absolutePath;
    _clipStart = clipBegin;
    _clipEnd = clipEnd;
    await _player.setAudioSource(_buildSource(), preload: true);
    await _player.setSpeed(speed);
    await _player.setLoopMode(loop ? LoopMode.one : LoopMode.off);
  }

  /// 소리 없이 미리 읽어만 둔다(5차, 사용자 신고).
  ///
  /// 플레이어를 나가는 순간에야 읽기 시작하면 소리가 이어지기까지 한 템포
  /// 쉰다. 화면을 보고 있는 동안 미리 읽어 두면 나갈 때는 틀기만 하면 된다.
  /// 알림(지금 듣는 것)은 아직 띄우지 않는다. 틀지도 않았는데 잠금 화면에
  /// 뜨면 안 된다.
  @override
  Future<void> prepareSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
  }) async {
    assert(absolutePath.startsWith('/'), 'absolute path required');
    await _applySource(
      absolutePath: absolutePath,
      speed: speed,
      clipBegin: clipBegin,
      clipEnd: clipEnd,
      loop: loop,
    );
  }

  // 로컬 전용 로더
  @override
  Future<void> loadSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
    String? title,
    String? subtitle,
    Uri? artUri,
    bool sourceReady = false,
  }) async {
    // 안전장치: 반드시 절대경로
    assert(absolutePath.startsWith('/'), 'absolute path required');

    final item = MediaItem(
      id: absolutePath,
      title: title ?? '클립',
      artist: subtitle,
      artUri: artUri,
      duration:
          clipBegin != null && clipEnd != null ? clipEnd - clipBegin : null,
    );
    mediaItem.add(item);

    // 미리 읽어 둔 그대로면 다시 읽지 않는다.
    if (sourceReady) return;
    await _applySource(
      absolutePath: absolutePath,
      speed: speed,
      clipBegin: clipBegin,
      clipEnd: clipEnd,
      loop: loop,
    );
  }

  @override
  Future<void> setSpeed(double s) => _player.setSpeed(s);

  // just_audio의 play()가 주는 Future는 '재생이 끝날 때'까지 끝나지 않는다.
  // 그래서 await 하면 그 뒤 코드가 영영 안 돌았다. 플레이어를 나가서 소리를
  // 넘길 때, 소리는 났지만 '듣는 중' 줄을 띄우는 코드까지 못 가서 첫 진입에는
  // 줄이 안 뜨고, 다음에 들어가 멈출 때에야 뒤늦게 떴다(5차, 사용자 신고).
  // 시작만 시키고 끝은 기다리지 않는다.
  @override
  Future<void> play() async {
    unawaited(_player.play().catchError((_) {}));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    // '멈춤'을 먼저 알린다. 재생 중인 채로 끝(idle)을 알리면 audio_service가
    // 알림을 지우려 할 때 아직 포그라운드 서비스라 안드로이드가 무시하고, 그
    // 뒤에 서비스만 내려가 밀어도 안 지워지는 재생 알림이 남았다(안드로이드
    // 점검 44번, 12-21). 멈춤을 먼저 보내면 포그라운드에서 내려온 뒤에 지운다.
    await _player.pause();
    playbackState.add(playbackState.value.copyWith(playing: false));
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Duration get position => _player.position;

  bool get playing => _player.playing;
}
