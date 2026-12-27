// audio_bg.dart
import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';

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
  ///
  /// [lines]는 알림·이어폰의 '이전/다음'이 옮겨 다닐 자막 줄이다.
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
    List<ClipLine> lines = const [],
  });

  /// 지금 재생 위치. **영상 파일 안의 시각**이다.
  ///
  /// 한 줄만 틀 때 플레이어가 아는 자리는 그 줄의 처음이 0이다. 그 값을 그대로
  /// 주고받아서, 둘째 줄부터는 앱을 내리면 소리가 아예 안 나거나(반복 끔) 줄
  /// 처음부터 다시 나왔다(손님 눈 목록 27 '조2', 12-26 에뮬레이터).
  Duration get position;

  /// 영상 파일 안의 시각으로 옮긴다. [seek]은 알림의 막대가 부르는 것이라 틀고
  /// 있는 줄의 처음이 0이다.
  Future<void> seekInFile(Duration position);

  /// 한 줄만 틀고 있으면 그 줄이 시작하는 시각. 전체를 틀면 null. 알림에서 다음
  /// 줄로 넘겼으면 넘어간 줄이다.
  Duration? get clipBegin;
}

/// 짧은 소리 묶음을 하나씩 대 주는 쪽. 묶음 하나가 앵무새가 말하는 문장 하나다
/// (손님 눈 목록 47 '푸3', 12-27).
abstract interface class PieceFeeder {
  /// 묶음의 [index]번째 소리가 나기 시작했다.
  void onPiece(int index);

  /// 묶음을 다 틀었다. 다음 묶음을 [PiecesAudioHandler.playPieces]로 준다.
  void onPiecesEnd();

  /// 재생 카드나 이어폰에서 이전(-1)·다음(1)을 눌렀다.
  void onPieceSkip(int step);

  /// 재생 카드에서 껐거나 다른 소리가 자리를 가져갔다.
  void onPiecesClosed();
}

/// 묶음을 이어 트는 핸들러. 묶음 사이가 비어도 재생 중으로 둔다. 멈춘 것으로
/// 알리면 안드로이드가 앱을 재워서 다음 문장이 안 나온다.
abstract interface class PiecesAudioHandler implements AudioHandler {
  /// 재생 카드를 띄우고 차례를 잡는다. 소리는 [playPieces]부터 난다. 앱을 내린
  /// 직후에만 카드를 띄울 수 있어, 소리를 만들기 전에 먼저 부른다.
  void openPieces(
    PieceFeeder feeder, {
    required bool canSkip,
    required String title,
    String? subtitle,
  });

  Future<void> playPieces(
    List<AudioSource> pieces, {
    required String title,
    String? subtitle,
  });
}

/// 재생 알림과 잠금 화면의 단추. 글은 화면 읽기가 읽는다. [unit]은 한 번에 넘기는
/// 것의 이름이다.
@visibleForTesting
List<MediaControl> bgAudioControls({
  required bool playing,
  required bool canSkip,
  String unit = '구간',
}) =>
    [
      if (canSkip)
        MediaControl(
          androidIcon: 'drawable/audio_service_skip_previous',
          label: '이전 $unit',
          action: MediaAction.skipToPrevious,
        ),
      playing
          ? const MediaControl(
              androidIcon: 'drawable/audio_service_pause',
              label: '일시정지',
              action: MediaAction.pause,
            )
          : const MediaControl(
              androidIcon: 'drawable/audio_service_play_arrow',
              label: '재생',
              action: MediaAction.play,
            ),
      if (canSkip)
        MediaControl(
          androidIcon: 'drawable/audio_service_skip_next',
          label: '다음 $unit',
          action: MediaAction.skipToNext,
        ),
      const MediaControl(
        androidIcon: 'drawable/ic_media_off',
        label: '끄기',
        action: MediaAction.stop,
      ),
    ];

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

/// 진짜 핸들러를 새로 하나 만든다. 앱은 [BgAudio]가 만든 하나만 쓴다.
@visibleForTesting
BaseAudioHandler newBgAudioHandler() => _BgAudioHandler._internal();

class _BgAudioHandler extends BaseAudioHandler
    with SeekHandler
    implements LocalSourceAudioHandler, PiecesAudioHandler {
  // 싱글톤 인스턴스
  static final _BgAudioHandler instance = _BgAudioHandler._internal();

  final _player = AudioPlayer();

  // 로컬만 쓸 거라 파일 경로(절대경로)만 기억
  String? _currentPath;
  Duration? _clipStart;
  Duration? _clipEnd;
  List<ClipLine> _lines = const [];

  /// 알림에 띄운 소리가 있는지. 없을 때 온 이어폰 단추는 보고 있는 화면 몫이다.
  bool _onAir = false;

  /// 앱을 내린 직후 소리를 읽고 자리를 맞추는 중인지. 그 사이에 줄을 옮기면 읽던
  /// 것이 끊겨 소리가 아예 안 났다. 이때 누른 이전·다음은 받지 않는다.
  bool _settling = false;

  /// 묶음을 대 주는 쪽. 클립을 트는 동안은 null.
  PieceFeeder? _feeder;
  bool _feederSkips = false;

  /// 묶음을 트는 동안 사람이 듣고 싶어 하는지. 묶음 사이에도 true다.
  bool _wanted = false;

  /// 새 묶음을 읽는 중인지. 그동안 오는 신호는 앞 묶음의 것이다.
  bool _loadingPieces = false;

  _BgAudioHandler._internal() {
    _player.playbackEventStream.listen((_) => _announce());
    // 끝까지 들으면 멈춘 것으로 친다. just_audio는 끝나도 '재생 중'으로 남아,
    // 알림에 멈춤 단추가 그대로 있고 눌러도 아무 소리가 안 났다('조2', 12-26).
    _player.processingStateStream.listen((state) {
      if (state != ProcessingState.completed) return;
      final feeder = _feeder;
      if (feeder == null) {
        unawaited(_player.pause());
      } else if (!_loadingPieces) {
        feeder.onPiecesEnd();
      }
    });
    _player.currentIndexStream.listen((index) {
      if (index != null && !_loadingPieces) _feeder?.onPiece(index);
    });
    // 전화가 오거나 이어폰이 빠지면 플레이어가 스스로 멈추고, 통화가 끝나면 잇는다.
    _player.playingStream.listen((playing) {
      if (_feeder == null || _wanted == playing) return;
      _wanted = playing;
      _announce();
    });
    // 길이를 알아야 알림에 재생 막대가 나온다.
    _player.durationStream.listen(_announceDuration);
  }

  void _announce() {
    if (_feeder != null) return _announcePieces();
    final ended = _player.processingState == ProcessingState.completed;
    final playing = _player.playing && !ended;
    playbackState.add(
      playbackState.value.copyWith(
        controls: bgAudioControls(playing: playing, canSkip: _lines.length > 1),
        // 이것이 있어야 막대를 끌어 옮길 수 있다.
        systemActions: const {MediaAction.seek},
        processingState: switch (_player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }

  void _announcePieces() {
    playbackState.add(
      playbackState.value.copyWith(
        controls: bgAudioControls(
            playing: _wanted, canSkip: _feederSkips, unit: '문장'),
        systemActions: const {},
        // '끝남'이나 '없음'을 알리면 묶음 사이마다 카드가 내려간다.
        processingState: _player.processingState == ProcessingState.ready
            ? AudioProcessingState.ready
            : AudioProcessingState.buffering,
        playing: _wanted,
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        speed: 1,
      ),
    );
  }

  MediaItem _pieceItem(String title, String? subtitle) => MediaItem(
        id: 'pieces',
        title: title,
        artist: subtitle ?? '패로킷',
      );

  @override
  void openPieces(
    PieceFeeder feeder, {
    required bool canSkip,
    required String title,
    String? subtitle,
  }) {
    _feeder = feeder;
    _feederSkips = canSkip;
    _wanted = true;
    // 읽어 둔 클립은 이제 없다.
    _currentPath = null;
    _clipStart = _clipEnd = null;
    _lines = const [];
    _settling = false;
    _loadingPieces = true;
    _onAir = true;
    mediaItem.add(_pieceItem(title, subtitle));
    _announcePieces();
  }

  @override
  Future<void> playPieces(
    List<AudioSource> pieces, {
    required String title,
    String? subtitle,
  }) async {
    final feeder = _feeder;
    if (feeder == null) return;
    _loadingPieces = true;
    mediaItem.add(_pieceItem(title, subtitle));
    try {
      await _player.setSpeed(1);
      await _player.setLoopMode(LoopMode.off);
      await _player.setAudioSources(pieces, preload: true);
    } on PlayerInterruptedException {
      return; // 읽는 사이 또 넘겼다. 나중 것이 튼다.
    }
    if (_feeder != feeder) return;
    _loadingPieces = false;
    if (_wanted && !_player.playing) await play();
  }

  /// 묶음을 그만 튼다.
  void _closePieces() {
    final feeder = _feeder;
    if (feeder == null) return;
    _feeder = null;
    _wanted = false;
    _loadingPieces = false;
    feeder.onPiecesClosed();
  }

  void _announceDuration(Duration? duration) {
    final item = mediaItem.value;
    if (!_onAir || item == null || duration == null) return;
    if (item.duration == duration) return;
    mediaItem.add(item.copyWith(duration: duration));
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
    _closePieces();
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
    List<ClipLine> lines = const [],
  }) async {
    // 안전장치: 반드시 절대경로
    assert(absolutePath.startsWith('/'), 'absolute path required');
    _closePieces();
    _lines = lines;
    _onAir = true;
    _settling = true;

    final item = MediaItem(
      id: absolutePath,
      title: title ?? '클립',
      // 비우면 화면 읽기가 'null'이라고 읽는다.
      artist: subtitle ?? '패로킷',
      artUri: artUri,
      duration:
          clipBegin != null && clipEnd != null ? clipEnd - clipBegin : null,
    );
    mediaItem.add(item);

    // 미리 읽어 둔 그대로면 다시 읽지 않는다. 부르는 쪽 말만 믿지 않는다 - 그
    // 사이 앱을 내렸다 와서 다른 줄을 읽었으면 엉뚱한 줄이 난다('조2', 12-26).
    if (sourceReady &&
        _currentPath == absolutePath &&
        _clipStart == clipBegin &&
        _clipEnd == clipEnd &&
        _player.processingState != ProcessingState.idle) {
      _announceDuration(_player.duration);
      return;
    }
    try {
      await _applySource(
        absolutePath: absolutePath,
        speed: speed,
        clipBegin: clipBegin,
        clipEnd: clipEnd,
        loop: loop,
      );
    } catch (_) {
      _onAir = false;
      rethrow;
    }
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
    // 띄운 소리가 없는데 틀면 소리는 없이 차례만 뺏고 빈 재생 카드가 남는다.
    if (!_onAir) return;
    _settling = false;
    if (_feeder != null && !_wanted) {
      _wanted = true;
      _announce();
    }
    // 아직 소리를 만드는 중이다. 다 되면 playPieces가 튼다.
    if (_loadingPieces) return;
    // 따라 말하기가 세션을 바꿔 놓았을 수 있어 틀 때마다 맞춘다.
    await AppAudioSession.useClip();
    // 끝까지 들은 뒤에 누르면 처음부터.
    if (_feeder == null &&
        _player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    unawaited(_player.play().catchError((_) {}));
  }

  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    if (_onAir) return super.click(button);
    switch (button) {
      case MediaButton.media:
        EarphoneButtons.toggle();
      case MediaButton.next:
        EarphoneButtons.skip(1);
      case MediaButton.previous:
        EarphoneButtons.skip(-1);
    }
  }

  @override
  Future<void> skipToNext() => _skip(1);

  @override
  Future<void> skipToPrevious() => _skip(-1);

  /// 자막 한 줄을 옮긴다. 한 줄만 틀던 중이면 옮긴 줄만 튼다. 멈춰 있었어도 튼다
  /// - 화면을 안 보고 누르는 단추라 소리가 나야 어디인지 안다.
  Future<void> _skip(int step) async {
    if (!_onAir || _settling) return;
    final feeder = _feeder;
    if (feeder != null) {
      if (!_feederSkips) return;
      _wanted = true;
      _announce();
      return feeder.onPieceSkip(step);
    }
    final to = skipTargetLine(_lines, _clipStart ?? position, step);
    if (to == null) return;
    final line = _lines[to];
    if (_clipStart == null) {
      await _player.seek(line.start);
    } else if (_clipStart == line.start) {
      await _player.seek(Duration.zero);
    } else {
      _clipStart = line.start;
      _clipEnd = line.end;
      try {
        await _player.setAudioSource(_buildSource(), preload: true);
      } on PlayerInterruptedException {
        return; // 읽는 사이 또 눌렀다. 나중 것이 튼다.
      }
    }
    await play();
  }

  @override
  Future<void> pause() {
    _settling = false;
    if (_feeder != null) {
      _wanted = false;
      _announce();
    }
    return _player.pause();
  }

  @override
  Future<void> stop() async {
    _onAir = false;
    _closePieces();
    // '멈춤'을 먼저 알린다. 재생 중인 채로 끝(idle)을 알리면 audio_service가
    // 알림을 지우려 할 때 아직 포그라운드 서비스라 안드로이드가 무시하고, 그
    // 뒤에 서비스만 내려가 밀어도 안 지워지는 재생 알림이 남았다(안드로이드
    // 점검 44번, 12-21). 멈춤을 먼저 보내면 포그라운드에서 내려온 뒤에 지운다.
    await _player.pause();
    playbackState.add(playbackState.value.copyWith(playing: false));
    await _player.stop();
    await super.stop();
  }

  /// 최근 앱에서 쓸어 없앴다. 듣고 있으면 음악 앱처럼 이어 가고, 멈춰 둔 것이면
  /// 재생 카드도 같이 치운다.
  @override
  Future<void> onTaskRemoved() async {
    if (_onAir && !(_feeder != null ? _wanted : _player.playing)) await stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> seekInFile(Duration position) {
    final inClip = position - (_clipStart ?? Duration.zero);
    return _player.seek(inClip < Duration.zero ? Duration.zero : inClip);
  }

  @override
  Duration get position => (_clipStart ?? Duration.zero) + _player.position;

  @override
  Duration? get clipBegin => _clipStart;

  bool get playing => _player.playing;
}
