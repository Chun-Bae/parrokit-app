import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/core/speech/my_voice.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

/// 마이크를 허락하지 않았을 때. '설정 열기'가 같이 뜬다.
const String myVoiceDeniedMessage = '마이크 권한이 꺼져 있어요.';
const String myVoiceFailedMessage = '녹음하지 못했어요. 다시 눌러 주세요.';
const String myVoiceShortMessage = '너무 짧아요. 말을 마친 뒤 멈춰 주세요.';

/// 내 목소리를 녹음해 원래 소리와 견주어 듣는 줄(손님 눈 목록 50 '흐3', 12-27).
///
/// 따라 말하기는 점수와 알아들은 글자만 보여 줘서, 내 발음이 어떻게 들리는지는
/// 알 수 없었다.
class MyVoiceRow extends StatefulWidget {
  const MyVoiceRow({
    super.key,
    required this.playOriginal,
    required this.onRecording,
    this.here = true,
    this.voice,
    this.openSettings,
  });

  /// 원래 소리를 한 번 들려준다. 끝까지 들었으면 true.
  final Future<bool> Function() playOriginal;

  /// 녹음이 켜지고 꺼질 때. 켤 때는 이것이 끝나기를 기다린다 - 따라 말하기가 마이크를
  /// 놓으면서 아이폰의 오디오 세션을 끄면 막 켠 녹음도 꺼진다.
  final Future<void> Function(bool on) onRecording;

  /// 이 화면이 앞에 보이는지. 위에 창이 뜨면 녹음과 재생을 멈춘다.
  final bool here;

  final MyVoice? voice;
  final Future<bool> Function()? openSettings;

  /// 이보다 길게는 담지 않는다. 켜 둔 것을 잊어도 멈춘다.
  static const limit = Duration(seconds: 60);

  /// 가장 큰 소리가 이보다 작으면 말소리가 없었던 것으로 본다(dBFS).
  static const quietest = -40.0;

  @override
  State<MyVoiceRow> createState() => MyVoiceRowState();
}

enum _Sound { mine, both }

class MyVoiceRowState extends State<MyVoiceRow> with WidgetsBindingObserver {
  late final MyVoice _voice = widget.voice ?? PhoneMyVoice();
  Duration _elapsed = Duration.zero;
  Timer? _ticker;
  static const _beat = Duration(milliseconds: 100);

  bool _starting = false;
  bool _recording = false;
  bool _has = false;
  _Sound? _sound;

  /// 재생을 새로 시작하거나 멈출 때마다 는다. 앞 재생의 끝이 뒤 것을 끄지 않게.
  int _turn = 0;

  double _level = 0;
  double _peak = -160;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioFocus.instance.registerBackground(_silence);
  }

  @override
  void didUpdateWidget(covariant MyVoiceRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.here || !oldWidget.here) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(quit());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 권한을 묻는 창이 떠도 inactive가 와서 거기서는 멈추지 않는다.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      unawaited(quit());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AudioFocus.instance.unregisterBackground(_silence);
    _ticker?.cancel();
    unawaited(_throwAway());
    super.dispose();
  }

  Future<void> _throwAway() async {
    if (_recording || _starting) await _voice.stopRecording();
    await _voice.dispose();
  }

  /// 하던 녹음과 재생을 멈춘다. 담긴 것은 남는다.
  Future<void> quit() async {
    if (_recording) await _stop();
    _original = false;
    await _silence();
  }

  /// 다른 소리가 날 때 불린다. 원래 소리를 듣는 중이면 그 소리가 끝까지 가게 둔다.
  Future<void> _silence() async {
    if (_sound == null || _original) return;
    _turn++;
    if (mounted) setState(() => _sound = null);
    await _voice.stopPlaying();
  }

  /// '비교해 듣기'의 앞쪽, 원래 소리가 나는 중.
  bool _original = false;

  Future<void> _record() async {
    if (_starting || _recording) return;
    setState(() {
      _starting = true;
      _message = null;
    });
    await widget.onRecording(true);
    if (!mounted) return;
    final started = await _voice.record();
    if (!mounted) return;
    _starting = false;
    if (started != MyVoiceStart.ok) {
      unawaited(widget.onRecording(false));
      setState(() => _message = started == MyVoiceStart.denied
          ? myVoiceDeniedMessage
          : myVoiceFailedMessage);
      return;
    }
    _elapsed = Duration.zero;
    _peak = -160;
    setState(() {
      _recording = true;
      _has = false;
      _level = 0;
    });
    _ticker = Timer.periodic(_beat, (_) => _tick());
    // 권한을 묻는 사이 다른 데로 갔다.
    if (!widget.here) await _stop();
  }

  Future<void> _tick() async {
    _elapsed += _beat;
    if (_elapsed >= MyVoiceRow.limit) return _stop();
    final now = await _voice.level();
    if (!mounted || !_recording) return;
    _peak = math.max(_peak, now);
    setState(() => _level = normalizeSoundLevel(now, ios: true));
  }

  Future<void> _stop() async {
    if (!_recording) return;
    _ticker?.cancel();
    _recording = false;
    final kept = await _voice.stopRecording();
    if (!mounted) return;
    unawaited(widget.onRecording(false));
    setState(() {
      _has = kept;
      _message = !kept
          ? myVoiceShortMessage
          : _peak < MyVoiceRow.quietest
              ? speechSilentMessage
              : null;
    });
  }

  Future<void> _play(_Sound sound) async {
    final again = _sound == sound;
    _original = false;
    // 나던 소리를 모두 멈춘다. 내 것도 여기서 멈춘다.
    await AudioFocus.instance.claim();
    if (again || !mounted) return;
    final turn = ++_turn;
    setState(() {
      _sound = sound;
      _message = null;
      _original = sound == _Sound.both;
    });
    if (sound == _Sound.both) {
      final heard = await widget.playOriginal();
      if (!mounted || turn != _turn) return;
      _original = false;
      if (!heard) return setState(() => _sound = null);
    }
    await _voice.play();
    if (mounted && turn == _turn) setState(() => _sound = null);
  }

  static Widget _name(String text) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const narrow = ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)));
    final seconds = _elapsed.inSeconds;
    return Column(
      children: [
        if (_recording)
          Row(
            children: [
              FilledButton.icon(
                key: const ValueKey('my-voice-stop'),
                onPressed: _stop,
                icon: const Icon(Icons.stop_rounded, semanticLabel: '녹음 멈추기'),
                label: Text(
                    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    key: const ValueKey('my-voice-level'),
                    value: _level,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                ),
              ),
            ],
          )
        else if (!_has)
          OutlinedButton.icon(
            key: const ValueKey('my-voice-record'),
            onPressed: _starting ? null : _record,
            icon: const Icon(Icons.fiber_manual_record_rounded),
            label: const Text('내 목소리 녹음'),
          )
        else
          // 단추 셋이 늘 한 줄에 선다. 좁거나 글자가 크면 이름이 조금 작아진다.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('my-voice-compare'),
                    style: narrow,
                    onPressed: () => _play(_Sound.both),
                    icon: Icon(_sound == _Sound.both
                        ? Icons.stop_rounded
                        : Icons.compare_arrows_rounded),
                    label: _name(_sound == _Sound.both ? '멈추기' : '비교해 듣기'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('my-voice-play'),
                    style: narrow,
                    onPressed: () => _play(_Sound.mine),
                    icon: Icon(_sound == _Sound.mine
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded),
                    label: _name(_sound == _Sound.mine ? '멈추기' : '내 목소리'),
                  ),
                ),
                IconButton(
                  key: const ValueKey('my-voice-again'),
                  tooltip: '다시 녹음',
                  onPressed: _starting ? null : _record,
                  color: colors.primary,
                  icon: const Icon(Icons.fiber_manual_record_rounded),
                ),
              ],
            ),
          ),
        if (_message case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(message,
                  key: const ValueKey('my-voice-message'),
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall
                      .copyWith(color: colors.onSurfaceVariant)),
            ),
          ),
        if (_message == myVoiceDeniedMessage)
          TextButton(
            key: const ValueKey('my-voice-settings'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () =>
                unawaited((widget.openSettings ?? openAppSystemSettings)()),
            child: const Text('설정 열기'),
          ),
      ],
    );
  }
}
