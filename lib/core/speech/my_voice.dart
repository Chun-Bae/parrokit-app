import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:path_provider/path_provider.dart';

/// 녹음을 켠 결과.
enum MyVoiceStart { ok, denied, failed }

/// 내 목소리를 이 폰에 잠깐 담았다가 들려준다. 테스트에서 바꿔 끼운다.
///
/// 음성 인식과 같이 담지 않는다. 안드로이드는 인식기(구글 앱)가 마이크를 쓰는
/// 동안 우리 앱에 소리를 주지 않는다.
abstract class MyVoice {
  Future<MyVoiceStart> record();

  /// 녹음을 끝낸다. 담긴 것이 없으면(너무 짧으면) false.
  Future<bool> stopRecording();

  /// 방금 들어온 소리의 크기(dBFS). 조용하면 -160에 가깝고 0이 가장 크다.
  Future<double> level();

  /// 담은 목소리를 들려준다. 끝까지 갔으면 true, 멈췄거나 못 틀었으면 false.
  Future<bool> play();

  Future<void> stopPlaying();

  /// 담은 것을 지운다.
  Future<void> dispose();
}

class PhoneMyVoice implements MyVoice {
  static const channel = MethodChannel('parrokit/my_voice');

  AudioPlayer? _player;
  Completer<bool>? _playing;
  String? _path;

  /// 서버에 올리지 않고, 앱이 언제든 비울 수 있는 자리에 하나만 둔다.
  Future<String> _file() async =>
      _path ??= '${(await getTemporaryDirectory()).path}/my_voice.m4a';

  @override
  Future<MyVoiceStart> record() async {
    try {
      await AudioFocus.instance.claim();
      final answer = await channel.invokeMethod<String>('start', await _file());
      return MyVoiceStart.values.asNameMap()[answer] ?? MyVoiceStart.failed;
    } catch (error) {
      AppLogger.w('[MyVoice] 녹음을 켜지 못함: $error');
      return MyVoiceStart.failed;
    }
  }

  @override
  Future<bool> stopRecording() async {
    try {
      return await channel.invokeMethod<bool>('stop') ?? false;
    } catch (error) {
      AppLogger.w('[MyVoice] 녹음을 끝내지 못함: $error');
      return false;
    }
  }

  @override
  Future<double> level() async {
    try {
      return await channel.invokeMethod<double>('level') ?? -160;
    } catch (_) {
      return -160;
    }
  }

  @override
  Future<bool> play() async {
    await stopPlaying();
    final done = _playing = Completer<bool>();
    try {
      final player = _player ??= _newPlayer();
      await player.setFilePath(await _file());
      if (done.isCompleted) return done.future;
      unawaited(player.play());
    } catch (error) {
      AppLogger.w('[MyVoice] 못 들려줌: $error');
      _end(false);
    }
    return done.future;
  }

  AudioPlayer _newPlayer() => AudioPlayer(
      handleAudioSessionActivation: AppAudioSession.previewTakesTurn)
    ..playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) _end(true);
    }, onError: (Object _) => _end(false));

  void _end(bool heard) {
    final done = _playing;
    _playing = null;
    if (done != null && !done.isCompleted) done.complete(heard);
  }

  @override
  Future<void> stopPlaying() async {
    _end(false);
    await _player?.stop();
  }

  @override
  Future<void> dispose() async {
    _end(false);
    await _player?.dispose();
    final path = _path;
    if (path == null) return;
    try {
      await File(path).delete();
    } catch (_) {/* 담은 것이 없으면 지울 것도 없다. */}
  }
}
