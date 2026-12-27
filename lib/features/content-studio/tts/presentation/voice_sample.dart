import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';

/// 미리듣기를 못 들려줄 때 쓰는 말.
const String voicePreviewFailed = '미리듣기를 재생하지 못했어요.';

/// 목소리 고르기 창에서 한 번에 하나씩 들려주는 샘플(12-26).
///
/// 구글과 ElevenLabs 창이 함께 쓴다. 샘플은 서버가 패롯을 깎지 않는다.
class VoiceSample extends ChangeNotifier {
  /// 처음 들을 때 만든다. 샘플을 안 듣고 고르기만 하는 사람이 더 많다.
  AudioPlayer? _player;

  String? _loading;
  String? _playing;
  bool _failed = false;
  bool _disposed = false;

  bool get failed => _failed;
  bool isLoading(String voiceId) => _loading == voiceId;
  bool isPlaying(String voiceId) => _playing == voiceId;

  /// 듣고 있으면 멈추고, 아니면 [source](파일 경로나 주소)를 얻어 들려준다.
  ///
  /// 기다리는 동안 다른 목소리를 누르면 늦게 온 앞 결과는 버린다. 안 그러면 B를
  /// 듣는 표시로 A의 소리가 난다.
  Future<void> toggle(String voiceId, Future<String?> Function() source) async {
    if (_playing == voiceId) {
      _playing = null;
      notifyListeners();
      await _player?.pause();
      return;
    }

    bool stale() => _disposed || _loading != voiceId;
    _loading = voiceId;
    notifyListeners();
    try {
      final from = await source();
      if (stale()) return;
      if (from == null) return _fail();
      final player = _player ??= _newPlayer();
      await (from.startsWith('http')
          ? player.setUrl(from).timeout(shortCallTimeout)
          : player.setFilePath(from));
      if (stale()) return;
      // 이어 듣던 클립이 있으면 멈춘다. 둘이 겹쳐 울리지 않게(5차).
      await AudioFocus.instance.claim();
      if (stale()) return;
      _loading = null;
      _playing = voiceId;
      _failed = false;
      notifyListeners();
      // play()는 소리가 **끝나야** 돌아온다. 기다렸다가 듣는 중이라고 표시했더니
      // 끝난 뒤에 일시정지 그림으로 굳었다(12-26).
      unawaited(player.play());
    } catch (e) {
      AppLogger.e('[TTS] 샘플을 못 들려줌', error: e);
      if (!stale()) _fail();
    }
  }

  void _fail() {
    _loading = null;
    _failed = true;
    notifyListeners();
  }

  AudioPlayer _newPlayer() {
    final player = AudioPlayer(
        handleAudioSessionActivation: AppAudioSession.previewTakesTurn);
    player.playerStateStream.listen((state) {
      if (_disposed || state.processingState != ProcessingState.completed) {
        return;
      }
      // 끝까지 들어도 플레이어는 재생 중으로 남는다. 두면 다음 샘플이 차례를
      // 잡기 전에 소리부터 난다.
      if (state.playing) unawaited(player.pause());
      if (_playing == null) return;
      _playing = null;
      notifyListeners();
    });
    return player;
  }

  @override
  void dispose() {
    _disposed = true;
    _player?.dispose();
    super.dispose();
  }
}

/// 목소리 한 줄 앞에 두는 듣기 단추.
class VoiceSampleButton extends StatelessWidget {
  const VoiceSampleButton({
    super.key,
    required this.sample,
    required this.voiceId,
    required this.source,
    required this.color,
  });

  final VoiceSample sample;
  final String voiceId;
  final Future<String?> Function() source;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final loading = sample.isLoading(voiceId);
    return IconButton(
      tooltip: '목소리 미리 듣기',
      onPressed: loading ? null : () => sample.toggle(voiceId, source),
      icon: loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              sample.isPlaying(voiceId)
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_fill_rounded,
            ),
      color: color,
    );
  }
}

/// 샘플을 못 들려줬을 때 창 안에 적는 말. 토스트는 창 뒤에 깔려 안 보였다(5차 391).
class VoiceSampleError extends StatelessWidget {
  const VoiceSampleError({super.key});

  @override
  Widget build(BuildContext context) => Text(
        voicePreviewFailed,
        key: const ValueKey('voice-preview-error'),
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.error),
      );
}
