// 앱을 내린 뒤 알림·잠금 화면·이어폰이 만지는 소리(손님 눈 목록 27 '조2', 12-26).
//
// 전에는 이 부분이 테스트에서 한 줄도 돌지 않았다. 소리 플러그인의 플랫폼 층만
// 가짜로 바꿔 진짜 핸들러를 돌린다.
//
// 실행: flutter test test/core/shared/utils/bg_audio_handler_test.dart
import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:just_audio/just_audio.dart'
    show AudioSource, SilenceAudioSource;
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';

const _fileLength = Duration(seconds: 12);

Duration _s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

/// 파일을 읽고 트는 시늉만 하는 플레이어. 자리는 튼 곳의 처음이 0이다(진짜처럼).
class _Player extends AudioPlayerPlatform {
  _Player(super.id);

  final events = StreamController<PlaybackEventMessage>.broadcast();
  final calls = <String>[];
  var state = ProcessingStateMessage.idle;
  Duration at = Duration.zero;
  Duration length = Duration.zero;
  int index = 0;

  void tell() => events.add(PlaybackEventMessage(
        processingState: state,
        updateTime: DateTime.now(),
        updatePosition: at,
        bufferedPosition: length,
        duration: length,
        icyMetadata: null,
        currentIndex: index,
        androidAudioSessionId: null,
      ));

  /// 묶음의 다음 소리로 넘어갔다.
  void moveTo(int piece) {
    index = piece;
    tell();
  }

  /// 끝까지 들었다.
  void finish() {
    at = length;
    state = ProcessingStateMessage.completed;
    tell();
  }

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    var source = request.audioSourceMessage;
    if (source is ConcatenatingAudioSourceMessage) source = source.children[0];
    var from = Duration.zero;
    var to = _fileLength;
    if (source is ClippingAudioSourceMessage) {
      from = source.start ?? from;
      to = source.end ?? to;
    }
    calls.add('load ${from.inMilliseconds}~${to.inMilliseconds}');
    length = to - from;
    at = request.initialPosition ?? Duration.zero;
    index = request.initialIndex ?? 0;
    state = ProcessingStateMessage.ready;
    tell();
    return LoadResponse(duration: length);
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    calls.add('seek ${request.position?.inMilliseconds}');
    at = request.position ?? Duration.zero;
    state = at >= length
        ? ProcessingStateMessage.completed
        : ProcessingStateMessage.ready;
    tell();
    return SeekResponse();
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    calls.add('play');
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    calls.add('pause');
    return PauseResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async =>
      SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
          SetSkipSilenceRequest request) async =>
      SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(
          SetShuffleModeRequest request) async =>
      SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
          SetShuffleOrderRequest request) async =>
      SetShuffleOrderResponse();
  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
          SetAndroidAudioAttributesRequest request) async =>
      SetAndroidAudioAttributesResponse();
  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async =>
      DisposeResponse();
}

class _Plugin extends JustAudioPlatform {
  /// 지금까지 만든 플레이어. 멈춤(stop)을 부르면 새로 만든다.
  final players = <_Player>[];

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final player = _Player(request.id);
    players.add(player);
    return player;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(
          DisposePlayerRequest request) async =>
      DisposePlayerResponse();

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
          DisposeAllPlayersRequest request) async =>
      DisposeAllPlayersResponse();
}

class _Screen implements EarphoneTarget {
  @override
  bool earphonePlaying = true;
  final got = <String>[];
  @override
  void earphoneToggle() => got.add('toggle');
  @override
  void earphoneSkip(int step) => got.add('skip $step');
}

class _Feeder implements PieceFeeder {
  final got = <String>[];
  @override
  void onPiece(int index) => got.add('piece $index');
  @override
  void onPiecesEnd() => got.add('end');
  @override
  void onPieceSkip(int step) => got.add('skip $step');
  @override
  void onPiecesClosed() => got.add('closed');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final plugin = _Plugin();
  late BaseAudioHandler audio;
  late LocalSourceAudioHandler handler;

  _Player player() => plugin.players.last;
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  final lines = <ClipLine>[
    (start: _s(0), end: _s(6)),
    (start: _s(6), end: _s(9)),
    (start: _s(9), end: _s(12)),
  ];

  setUpAll(() {
    JustAudioPlatform.instance = plugin;
    for (final name in [
      'com.ryanheise.audio_session',
      'com.ryanheise.av_audio_session',
      'com.ryanheise.android_audio_manager'
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (call) async {
        if (call.method == 'setActive') return true;
        if (call.method == 'requestAudioFocus') return true;
        return null;
      });
    }
  });

  setUp(() {
    EarphoneButtons.reset();
    audio = newBgAudioHandler();
    handler = audio as LocalSourceAudioHandler;
  });

  Future<void> load({int? line, List<ClipLine>? withLines}) async {
    await handler.loadSourceLocal(
      absolutePath: '/docs/a.mp4',
      title: '아침 인사',
      clipBegin: line == null ? null : lines[line].start,
      clipEnd: line == null ? null : lines[line].end,
      lines: withLines ?? lines,
    );
  }

  List<MediaAction> shown() =>
      [for (final c in audio.playbackState.value.controls) c.action];

  // 둘째 줄을 듣다 앱을 내리면, 영상의 7초를 그 줄의 7초로 알아듣고 끝으로 가
  // 버려 소리가 안 났다.
  test('한 줄만 틀 때도 자리는 영상 안의 시각으로 주고받는다', () async {
    await load(line: 1);
    expect(player().calls.last, 'load 6000~9000');
    await handler.seekInFile(_s(7));
    await settle();
    expect(player().calls.last, 'seek 1000');
    expect(handler.position, _s(7));
    expect(handler.clipBegin, _s(6));
    expect(
        audio.playbackState.value.processingState, AudioProcessingState.ready);
  });

  test('전체를 틀 때는 자리가 그대로다', () async {
    await load();
    await handler.seekInFile(_s(7));
    await settle();
    expect(player().calls.last, 'seek 7000');
    expect(handler.position, _s(7));
    expect(handler.clipBegin, isNull);
  });

  test('길이를 알려 알림에 막대가 나오고, 끌 수 있다', () async {
    await load();
    await settle();
    expect(audio.mediaItem.value?.duration, _fileLength);
    expect(audio.mediaItem.value?.artist, isNotEmpty);
    expect(audio.playbackState.value.systemActions, contains(MediaAction.seek));
  });

  test('줄이 하나뿐이면 이전·다음 단추가 없다', () async {
    await load(withLines: [lines.first]);
    await settle();
    expect(shown(), [MediaAction.play, MediaAction.stop]);
    await load();
    await settle();
    expect(shown(),
        containsAll([MediaAction.skipToPrevious, MediaAction.skipToNext]));
  });

  test('전체를 틀 때 다음·이전은 자막 줄을 옮긴다', () async {
    await load();
    await handler.play();
    await handler.seekInFile(_s(7));
    await audio.skipToNext();
    await settle();
    expect(handler.position.inSeconds, 9);
    await audio.skipToPrevious();
    await settle();
    expect(handler.position.inSeconds, 6);
  });

  test('한 줄만 틀 때 다음은 다음 줄만 틀고, 길이도 바뀐다', () async {
    await load(line: 0);
    await handler.play();
    await audio.skipToNext();
    await settle();
    expect(player().calls, contains('load 6000~9000'));
    expect(handler.clipBegin, _s(6));
    expect(audio.mediaItem.value?.duration, _s(3));
    expect(audio.playbackState.value.playing, isTrue);
  });

  // 앱을 내리자마자 다음을 누르면 읽던 소리가 끊겨 아예 안 났다.
  test('소리를 읽는 사이에 누른 다음은 받지 않고, 읽던 것을 마저 튼다', () async {
    final loading = load(line: 1);
    await audio.skipToNext();
    await loading;
    await audio.skipToNext();
    await handler.seekInFile(_s(7));
    await handler.play();
    await settle();
    expect(handler.clipBegin, _s(6));
    expect(handler.position.inSeconds, 7);
    expect(audio.playbackState.value.playing, isTrue);
    await audio.skipToNext();
    await settle();
    expect(handler.clipBegin, _s(9));
  });

  // 첫 줄을 미리 읽어 둔 뒤 알림에서 다음 줄로 넘기고 돌아왔다가, 첫 줄을 틀며
  // 나가면 둘째 줄 소리가 났다.
  test('미리 읽어 둔 줄이 그 사이 바뀌었으면 다시 읽는다', () async {
    Future<void> leaveOnFirstLine() => handler.loadSourceLocal(
        absolutePath: '/docs/a.mp4',
        clipBegin: _s(0),
        clipEnd: _s(6),
        sourceReady: true,
        lines: lines);
    int loads() => [
          for (final p in plugin.players)
            ...p.calls.where((c) => c.startsWith('load'))
        ].length;

    await handler.prepareSourceLocal(
        absolutePath: '/docs/a.mp4', clipBegin: _s(0), clipEnd: _s(6));
    var before = loads();
    await leaveOnFirstLine();
    expect(loads(), before, reason: '그대로면 다시 읽지 않는다');
    await handler.play();
    await audio.skipToNext();
    await settle();
    expect(handler.clipBegin, _s(6));
    await audio.stop();

    before = loads();
    await leaveOnFirstLine();
    expect(handler.clipBegin, _s(0));
    expect(loads(), greaterThan(before));
    expect(player().calls, contains('load 0~6000'));
  });

  // 끝까지 들은 뒤에도 '재생 중'으로 남아, 알림의 멈춤 단추를 눌러도 아무 소리가
  // 안 났다.
  test('끝까지 들으면 멈춘 것으로 보이고, 다시 누르면 처음부터 튼다', () async {
    await load();
    await handler.play();
    await settle();
    expect(audio.playbackState.value.playing, isTrue);
    player().finish();
    await settle();
    expect(audio.playbackState.value.playing, isFalse);
    expect(shown(), contains(MediaAction.play));

    player().calls.clear();
    await audio.click();
    await settle();
    expect(player().calls, ['seek 0', 'play']);
    expect(audio.playbackState.value.playing, isTrue);
  });

  // 길 안내가 끼어들면 안드로이드가 소리만 줄이고 계속 틀어, 그동안의 줄을 못
  // 들었다. 말소리라고 알리면 멈췄다가 잇는다(손님 눈 목록 28 '토2', 12-26).
  test('틀 때마다 말소리라고 알린다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final session = await AudioSession.instance;
    await session.configure(AppAudioSession.mixed); // 따라 말하기가 바꿔 둔 것
    await load();
    await handler.play();
    await settle();
    final config = session.configuration!;
    expect(config.androidAudioAttributes?.contentType,
        AndroidAudioContentType.speech);
    expect(config.androidAudioAttributes?.usage, AndroidAudioUsage.media);
    expect(config.androidWillPauseWhenDucked, isTrue);
  });

  test('최근 앱에서 쓸어 없애면 듣던 것은 잇고, 멈춰 둔 것은 카드를 치운다', () async {
    await load();
    await handler.play();
    await settle();
    await audio.onTaskRemoved();
    expect(audio.playbackState.value.playing, isTrue);

    await handler.pause();
    await audio.onTaskRemoved();
    await settle();
    expect(
        audio.playbackState.value.processingState, AudioProcessingState.idle);
  });

  test('띄운 소리가 없으면 이어폰 단추는 보고 있는 화면이 받는다', () async {
    final screen = _Screen();
    EarphoneButtons.add(screen);
    final made = plugin.players.length;
    await audio.click();
    await audio.click(MediaButton.next);
    await audio.click(MediaButton.previous);
    await handler.play();
    await settle();
    expect(screen.got, ['toggle', 'skip 1', 'skip -1']);
    // 빈 소리를 틀어 소리 차례를 뺏지 않는다.
    expect(audio.playbackState.value.playing, isFalse);
    expect(plugin.players.length, made);

    await load();
    await audio.click();
    await settle();
    expect(screen.got, hasLength(3), reason: '띄운 소리가 있으면 그것이 받는다');
    expect(audio.playbackState.value.playing, isTrue);

    await audio.stop();
    await audio.click();
    expect(screen.got, hasLength(4), reason: '끄고 나면 다시 화면이 받는다');
  });

  // 화면을 끄고 앵무새가 이어 말할 때(손님 눈 목록 47 '푸3', 12-27).
  group('문장 묶음', () {
    late _Feeder feeder;
    late PiecesAudioHandler pieces;

    setUp(() {
      feeder = _Feeder();
      pieces = audio as PiecesAudioHandler;
    });

    void open({bool canSkip = true}) => pieces.openPieces(feeder,
        canSkip: canSkip, title: 'Hello there!', subtitle: '안녕하세요!');

    Future<void> say(String text) async {
      await pieces.playPieces([
        AudioSource.file('/tmp/$text.wav'),
        SilenceAudioSource(duration: _s(1)),
      ], title: text);
      await settle();
    }

    test('소리를 만들기 전에 재생 카드부터 띄운다', () async {
      open();
      expect(audio.mediaItem.value?.title, 'Hello there!');
      expect(audio.mediaItem.value?.artist, '안녕하세요!');
      expect(audio.playbackState.value.playing, isTrue);
      expect([for (final c in audio.playbackState.value.controls) c.label],
          ['이전 문장', '일시정지', '다음 문장', '끄기']);
      // 묶음마다 길이가 달라 막대는 없다.
      expect(audio.playbackState.value.systemActions, isEmpty);
    });

    test('묶음 사이에도 재생 중이고, 다음 묶음은 누르지 않아도 난다', () async {
      final states = <(bool, AudioProcessingState)>{};
      open();
      final sub = audio.playbackState
          .listen((s) => states.add((s.playing, s.processingState)));
      await say('one');
      expect(player().calls.where((c) => c == 'play'), hasLength(1));
      player().moveTo(1);
      await settle();
      player().finish();
      await settle();
      expect(feeder.got, containsAllInOrder(['piece 1', 'end']));
      expect(feeder.got.where((g) => g == 'end'), hasLength(1));

      await say('two');
      expect(audio.mediaItem.value?.title, 'two');
      expect(player().calls, isNot(contains('pause')));
      player().finish();
      await settle();
      expect(feeder.got.where((g) => g == 'end'), hasLength(2));
      await sub.cancel();
      expect({for (final s in states) s.$1}, {true});
      expect({for (final s in states) s.$2},
          isNot(contains(AudioProcessingState.completed)));
      expect({for (final s in states) s.$2},
          isNot(contains(AudioProcessingState.idle)));
    });

    test('이어폰 단추로 멈추고 잇고 넘긴다', () async {
      open();
      await say('one');
      await audio.click();
      await settle();
      expect(audio.playbackState.value.playing, isFalse);
      expect(player().calls.last, 'pause');
      await audio.click();
      await settle();
      expect(audio.playbackState.value.playing, isTrue);
      expect(player().calls.last, 'play');

      await audio.click(); // 멈춘 채로 넘겨도 소리가 난다.
      await audio.click(MediaButton.next);
      await audio.click(MediaButton.previous);
      expect(feeder.got, containsAllInOrder(['skip 1', 'skip -1']));
      await say('two');
      expect(audio.playbackState.value.playing, isTrue);
      expect(player().calls.last, 'play');
    });

    test('소리를 만드는 사이에 멈추면 다 만들어도 안 튼다', () async {
      open();
      await handler.pause();
      await say('one');
      expect(player().calls, isNot(contains('play')));
      expect(audio.playbackState.value.playing, isFalse);
      await handler.play();
      await settle();
      expect(player().calls.last, 'play');
    });

    test('문장이 하나면 넘기는 단추가 없다', () async {
      open(canSkip: false);
      await say('one');
      expect(shown(), [MediaAction.pause, MediaAction.stop]);
      await audio.click(MediaButton.next);
      expect(feeder.got.where((g) => g.startsWith('skip')), isEmpty);
    });

    test('끄거나 클립이 자리를 가져가면 한 번 알리고 더 안 부른다', () async {
      open();
      await say('one');
      await audio.stop();
      await settle();
      expect(feeder.got.last, 'closed');
      expect(
          audio.playbackState.value.processingState, AudioProcessingState.idle);
      await say('two');
      expect(audio.playbackState.value.playing, isFalse);

      feeder.got.clear();
      open();
      await say('one');
      await load(line: 1);
      await handler.play();
      await settle();
      expect(feeder.got.where((g) => g == 'closed'), hasLength(1));
      feeder.got.clear();
      expect(shown(), contains(MediaAction.skipToNext));
      expect(audio.playbackState.value.controls.first.label, '이전 구간');
      player().finish();
      await settle();
      expect(feeder.got, isEmpty);
      expect(audio.playbackState.value.playing, isFalse);
    });

    test('최근 앱에서 쓸어도 말하던 것은 이어진다', () async {
      open();
      await audio.onTaskRemoved();
      expect(audio.playbackState.value.playing, isTrue);
      await say('one');
      await handler.pause();
      await audio.onTaskRemoved();
      await settle();
      expect(feeder.got.last, 'closed');
    });
  });
}
