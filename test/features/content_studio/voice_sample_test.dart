// 목소리 고르기 창의 샘플 듣기(손님 눈 목록 33 '흐2', 12-26).
//
// 소리가 끝나야 '듣는 중'이라고 표시해서, 처음 들은 샘플은 다 들은 뒤에
// 일시정지 그림으로 굳었다. 다시 들으려면 두 번 눌러야 했다. 소리 플러그인의
// 플랫폼 층만 가짜로 바꿔 진짜 플레이어를 돌린다.
//
// 실행: flutter test test/features/content_studio/voice_sample_test.dart
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:parrokit/features/content-studio/tts/presentation/voice_sample.dart';

const _length = Duration(seconds: 2);

class _Player extends AudioPlayerPlatform {
  _Player(super.id);

  final events = StreamController<PlaybackEventMessage>.broadcast();
  final loaded = <String>[];
  bool playing = false;
  bool broken = false;

  void _tell(ProcessingStateMessage state, Duration at) =>
      events.add(PlaybackEventMessage(
        processingState: state,
        updateTime: DateTime.now(),
        updatePosition: at,
        bufferedPosition: _length,
        duration: _length,
        icyMetadata: null,
        currentIndex: 0,
        androidAudioSessionId: null,
      ));

  void finish() => _tell(ProcessingStateMessage.completed, _length);

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    if (broken) throw PlatformException(code: '0', message: '못 읽음');
    var source = request.audioSourceMessage;
    if (source is ConcatenatingAudioSourceMessage) source = source.children[0];
    loaded.add((source as UriAudioSourceMessage).uri);
    _tell(ProcessingStateMessage.ready, Duration.zero);
    return LoadResponse(duration: _length);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    playing = true;
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    playing = false;
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async => SeekResponse();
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final plugin = _Plugin();
  late VoiceSample sample;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  setUpAll(() {
    JustAudioPlatform.instance = plugin;
    for (final name in [
      'com.ryanheise.audio_session',
      'com.ryanheise.av_audio_session',
      'com.ryanheise.android_audio_manager'
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (call) async {
        return call.method == 'setActive' || call.method == 'requestAudioFocus'
            ? true
            : null;
      });
    }
  });

  setUp(() => sample = VoiceSample());

  Future<void> tap(String id, [String? from]) async {
    await sample.toggle(id, () async => from ?? '/tmp/$id.mp3');
    await settle();
  }

  test('나는 동안 듣는 중이고, 끝나면 바로 다시 들을 수 있다', () async {
    addTearDown(sample.dispose);
    await tap('A');
    final player = plugin.players.last;
    expect(sample.isPlaying('A'), isTrue);
    expect(player.playing, isTrue);

    player.finish();
    await settle();
    expect(sample.isPlaying('A'), isFalse);

    await tap('A');
    expect(sample.isPlaying('A'), isTrue);
    expect(player.loaded, hasLength(2));
  });

  test('듣다가 또 누르면 멈추고, 다른 것을 누르면 그것으로 바뀐다', () async {
    addTearDown(sample.dispose);
    await tap('A');
    await tap('A');
    expect(sample.isPlaying('A'), isFalse);
    expect(plugin.players.last.playing, isFalse);

    await tap('A');
    await tap('B', 'https://example.com/b.mp3');
    expect(sample.isPlaying('A'), isFalse);
    expect(sample.isPlaying('B'), isTrue);
    expect(plugin.players.last.loaded.last, 'https://example.com/b.mp3');
  });

  test('소리를 못 읽으면 못 들려줬다고 알리고, 되면 그 말이 사라진다', () async {
    addTearDown(sample.dispose);
    await tap('A');
    plugin.players.last.broken = true;
    await tap('B');
    expect(sample.failed, isTrue);
    expect(sample.isLoading('B'), isFalse);
    expect(sample.isPlaying('B'), isFalse);

    plugin.players.last.broken = false;
    await tap('B');
    expect(sample.failed, isFalse);
    expect(sample.isPlaying('B'), isTrue);
  });

  test('기다리는 동안 창을 닫으면 소리를 내지 않는다', () async {
    final made = plugin.players.length;
    final late = Completer<String?>();
    final waiting = sample.toggle('A', () => late.future);
    sample.dispose();
    late.complete('/tmp/a.mp3');
    await waiting;
    await settle();
    expect(plugin.players, hasLength(made));
  });
}
