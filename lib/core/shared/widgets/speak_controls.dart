// 글을 읽어 주는 단추 둘(듣기·반복 듣기). 문장 상세와 단어 상세가 같이 쓴다.
//
// 전에는 문장 상세에만 듣기가 있었고, 단어에는 소리가 아예 없었다(5차 320).
// 규칙(언어별 음성, 반복 간격, 다른 소리가 나면 멈추기)을 화면마다 따로 적으면
// 한 곳만 고쳐지므로 여기 하나로 둔다.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_tts/flutter_tts.dart';

import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';

/// 앱이 아는 언어의 기기 음성 코드.
const Map<String, String> ttsLocales = {
  '영어': 'en-US',
  '일본어': 'ja-JP',
  '중국어': 'zh-CN',
};

/// 기기에서 소리를 낼 수 없을 때(음성 기능 준비 실패).
const String ttsNotReadyHint = '이 기기에서는 읽어 줄 수 없어요.';

/// 그 언어의 음성이 기기에 깔려 있지 않을 때.
const String ttsNoVoiceHint = '이 언어의 음성이 기기에 없어요.';

/// 한 번 읽고 다시 읽기까지 쉬는 시간.
const Duration speakRepeatGap = Duration(milliseconds: 700);

/// 읽기 직전에 읽기 신호(시작·진행·끝·오류)를 [tts]로 돌린다.
///
/// flutter_tts는 채널 하나('flutter_tts')를 쓰고, `FlutterTts()`를 만들 때마다
/// 그 채널의 신호를 새 것이 가져간다. 홈 무대는 앱이 켜질 때 만들어지고
/// 문장·단어 상세의 듣기 단추는 열 때마다 새로 만들어져서, 상세를 한 번 열고
/// 나면 홈 무대는 '다 읽었다'·'어디까지 읽었다'를 못 받았다 - 듣기 모드에서
/// 말풍선이 빈 채 다음 문장으로 넘어가지 않았고, 닫힌 상세 쪽이 그 신호를
/// 받아 엉뚱한 문장의 '듣기' 횟수를 올렸다(안드로이드 점검 126, 양쪽 같음).
/// 한 번에 하나만 읽으니, 읽는 쪽이 읽기 직전에 신호를 가져오면 된다.
void ttsTakeCallbacks(FlutterTts tts) => const MethodChannel('flutter_tts')
    .setMethodCallHandler(tts.platformCallHandler);

/// 그 언어 음성이 기기에 있는지 [ask]로 묻는다.
///
/// 안드로이드는 읽어 주는 엔진(구글 TTS 등)이 따로 도는 앱이라, 엔진이
/// 죽어 있으면(업데이트·메모리 부족·충돌) 첫 물음은 다시 붙이면서 '없음'을
/// 돌려준다. 그대로 믿으면 영어 음성이 있는데도 [ttsNoVoiceHint]를 띄우고,
/// 홈 무대는 그 답을 기억해 그 언어로 다시 읽지 않았다(안드로이드 점검 125).
/// 안드로이드에서는 잠깐 쉬고 [retries]번 더 묻는다. 아이폰은 앱 안에서
/// 읽어서 첫 답이 맞다.
///
/// 연결이 아예 끊긴 채로 정리됐으면 기다려도 다시 붙지 않는다(점검 131).
/// 그래서 다시 묻기 전에 [rebind]로 엔진에 새로 붙인다.
Future<bool> ttsVoiceAvailable(
  Future<dynamic> Function() ask, {
  bool? android,
  Future<void> Function()? rebind,
  Duration retryGap = const Duration(milliseconds: 600),
  int retries = 2,
}) async {
  if (await ask() == true) return true;
  if (!(android ?? (!kIsWeb && Platform.isAndroid))) return false;
  if (rebind != null) await rebind();
  for (var i = 0; i < retries; i++) {
    await Future<void>.delayed(retryGap);
    if (await ask() == true) return true;
  }
  return false;
}

/// 마지막으로 엔진에 새로 붙은 때. [ttsRebindEngine]이 잦게 붙지 않게 한다.
DateTime? _lastTtsRebind;

/// 엔진에 새로 붙은 뒤 다시 붙지 않는 동안.
const Duration ttsRebindCooldown = Duration(seconds: 30);

/// 테스트에서 [ttsRebindEngine]의 마지막 시각을 지운다.
@visibleForTesting
void resetTtsRebindForTest() => _lastTtsRebind = null;

/// 안드로이드 TTS 엔진에 새로 붙는다(안드로이드 점검 131).
///
/// 엔진(구글 TTS)이 죽은 뒤 안드로이드가 연결을 '없음'으로 정리하면
/// flutter_tts는 그걸 알아채지 못한다. 연결을 리플렉션으로 보는데 안드로이드
/// 9부터 막혀 늘 '살아 있음'으로 읽기 때문이다. 그러면 앱을 다시 켤 때까지
/// 읽기·음성 확인이 모두 'not bound to TTS engine'으로 실패했고, 읽기는 줄만
/// 서서 끝나지 않았다(앱을 내린 사이 엔진이 업데이트·메모리 부족으로 죽으면
/// 그렇게 된다). 기본 엔진을 다시 골라 새로 붙이면, 줄 서 있던 읽기도 붙은
/// 뒤에 돈다. 새 엔진은 빠르기를 모르니 [speechRate]를 다시 넣는다.
Future<void> ttsRebindEngine(
  FlutterTts tts, {
  required double speechRate,
  bool? android,
  DateTime Function() now = DateTime.now,
}) async {
  if (!(android ?? (!kIsWeb && Platform.isAndroid))) return;
  // 플러그인 `setEngine`은 옛 TextToSpeech를 닫지 않고 새로 만든다. 음성이
  // 정말 없는 언어에서 누를 때마다·무대 시계가 찰 때마다 붙으면 연결이 쌓인다.
  // 한 번 붙인 뒤 잠깐은 다시 붙이지 않는다(안드로이드 점검 검토).
  final at = now();
  final last = _lastTtsRebind;
  if (last != null && at.difference(last) < ttsRebindCooldown) return;
  _lastTtsRebind = at;
  try {
    final engine = await tts.getDefaultEngine;
    if (engine is! String || engine.isEmpty) return;
    await tts.setEngine(engine).timeout(const Duration(seconds: 4));
    await tts.setSpeechRate(speechRate);
  } catch (_) {
    // 붙지 못하면 다음 읽기에서 또 해 본다.
  }
}

class SpeakControls extends StatefulWidget {
  const SpeakControls({
    super.key,
    required this.text,
    required this.language,
    this.speakKey = const ValueKey('speak-text'),
    this.repeatKey = const ValueKey('repeat-text'),
    this.speechRate = 0.45,
    this.showRepeat = true,
    this.autoPlay = false,
    this.onListened,
    this.onNotice,
  });

  /// 읽어 줄 글.
  final String text;

  /// 앱에서 쓰는 언어 이름('영어', '일본어'…). 모르면 영어로 읽는다.
  final String language;

  final Key speakKey;
  final Key repeatKey;
  final double speechRate;

  /// 반복 단추를 함께 둘지. 복습 카드처럼 한 번만 듣는 자리에서는 끈다(5차 329).
  final bool showRepeat;

  /// 화면에 뜨자마자 스스로 한 번 읽을지. 듣고 고르는 단어 게임이 쓴다
  /// (2026-12-10). 다시 들으려면 듣기 단추를 누른다.
  final bool autoPlay;

  /// 한 번 끝까지 읽어 준 뒤에 부른다. 듣기 횟수를 적는 데 쓴다(5차 338,
  /// 사용자 신고: 문장 상세에서 들어도 '듣기 0회'였다). 홈 무대와 같은 규칙
  /// (끝까지 들은 것만 센다)이라 중간에 멈추면 세지 않는다.
  final VoidCallback? onListened;

  /// 소리를 낼 수 없을 때 알릴 말을 받는다. 주지 않으면 토스트로 띄운다.
  ///
  /// 토스트는 바닥 시트 **뒤에** 깔려 보이지 않는다. 시트 안에서 쓸 때는
  /// 이것으로 받아 시트 안에 적어야 한다(2026-12-11, 단어 게임).
  final ValueChanged<String>? onNotice;

  @override
  State<SpeakControls> createState() => _SpeakControlsState();
}

class _SpeakControlsState extends State<SpeakControls> {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  bool _speaking = false;
  bool _repeating = false;

  /// 우리가 멈춘 것인지. iOS는 stop() 뒤에도 '다 읽었다'를 보내 와서,
  /// 끝까지 듣지 않고 멈춰도 듣기 횟수가 올랐다(5차 344, 사용자 신고).
  bool _stoppedByUs = false;
  Timer? _repeatTimer;

  /// 읽기 시작 뒤 끝 신호가 끝내 오지 않을 때 '읽는 중'을 푸는 시계.
  Timer? _speakingWatchdog;

  @override
  void initState() {
    super.initState();
    // 다른 소리가 나면 읽기도 멈춘다. 켜 두고, 내가 틀 때만 나를 뺀다.
    AudioFocus.instance.registerBackground(_stopSpeaking);
    unawaited(_setup());
  }

  /// 다른 소리가 날 때 불린다. 읽기와 반복을 모두 멈춘다.
  Future<void> _stopSpeaking() async {
    _repeatTimer?.cancel();
    _repeatTimer = null;
    if (mounted && _repeating) setState(() => _repeating = false);
    _stoppedByUs = true;
    // 멈춤 신호를 기다리지 않고 바로 내린다. 안드로이드 TTS 엔진이 죽어
    // 있으면 멈춤 신호가 오지 않아, '읽는 중'이 남은 단추는 누를 때마다
    // 멈추기만 하고 다시는 읽지 않았다(안드로이드 점검 130).
    _speakingWatchdog?.cancel();
    _setSpeaking(false);
    await _tts.stop();
  }

  /// 읽기 시작 뒤 엔진이 죽으면 끝·멈춤·오류 어느 신호도 오지 않아 '읽는
  /// 중'(파형 아이콘)이 남고 반복도 멈춘다(안드로이드 점검 130). 글 길이에
  /// 넉넉히 맞춘 시간(보통 읽는 시간의 두세 배)이 지나면 푼다. 끝까지 들은
  /// 것이 아니니 세지 않는다.
  void _watchSpeaking() {
    _speakingWatchdog?.cancel();
    final length = widget.text.trim().length;
    _speakingWatchdog = Timer(Duration(milliseconds: 4000 + length * 250), () {
      if (!mounted || !_speaking) return;
      _setSpeaking(false);
      _scheduleRepeat();
    });
  }

  Future<void> _setup() async {
    try {
      _tts.setStartHandler(() {
        _stoppedByUs = false;
        _setSpeaking(true);
        _watchSpeaking();
      });
      _tts.setCompletionHandler(() {
        _speakingWatchdog?.cancel();
        _setSpeaking(false);
        // 끝까지 들은 것만 센다. 우리가 멈춘 것이면 세지 않는다.
        if (!_stoppedByUs) widget.onListened?.call();
        _stoppedByUs = false;
        _scheduleRepeat();
      });
      _tts.setCancelHandler(() {
        _speakingWatchdog?.cancel();
        _setSpeaking(false);
      });
      _tts.setErrorHandler((_) {
        _speakingWatchdog?.cancel();
        _setSpeaking(false);
      });
      await _tts.setSpeechRate(widget.speechRate);
      _ready = true;
      if (widget.autoPlay && mounted) unawaited(_speakOnce());
    } catch (_) {
      // 소리를 쓸 수 없으면 눌렀을 때 알린다. 스스로 읽기로 한 자리에서는
      // 누르지 않아도 읽어 줄 줄 알고 기다리므로 바로 알린다.
      if (widget.autoPlay && mounted) _notify(ttsNotReadyHint);
    }
  }

  void _notify(String message) => (widget.onNotice ?? showToast)(message);

  void _setSpeaking(bool value) {
    if (mounted) setState(() => _speaking = value);
  }

  void _scheduleRepeat() {
    if (!_repeating || !mounted) return;
    _repeatTimer?.cancel();
    _repeatTimer = Timer(speakRepeatGap, () {
      if (!_repeating || !mounted) return;
      unawaited(_speakOnce(claimFocus: false));
    });
  }

  /// 듣기 단추. 읽는 중이면 멈춘다(반복 중이었으면 반복도 끈다).
  Future<void> _toggleSpeak() async {
    if (!_ready) {
      _notify(ttsNotReadyHint);
      return;
    }
    if (_speaking || _repeating) {
      await _stopRepeat();
      _stoppedByUs = true;
      await _tts.stop();
      return;
    }
    await _speakOnce();
  }

  /// 반복 단추.
  Future<void> _toggleRepeat() async {
    if (!_ready) {
      _notify(ttsNotReadyHint);
      return;
    }
    if (_repeating) {
      await _stopRepeat();
      return;
    }
    setState(() => _repeating = true);
    await _speakOnce();
  }

  Future<void> _stopRepeat() => _stopSpeaking();

  /// 한 번 읽는다. 반복으로 이어 읽을 때는 소리 차례를 다시 뺏지 않는다
  /// (뺏으면 내 반복까지 멈춘다).
  Future<void> _speakOnce({bool claimFocus = true}) async {
    if (!_ready) return;
    final text = widget.text.trim();
    if (text.isEmpty) return;
    try {
      final locale = ttsLocales[widget.language.trim()] ?? 'en-US';
      if (!await ttsVoiceAvailable(() => _tts.isLanguageAvailable(locale),
          rebind: () => ttsRebindEngine(_tts, speechRate: widget.speechRate))) {
        if (mounted) _notify(ttsNoVoiceHint);
        await _stopRepeat();
        return;
      }
      await _tts.setLanguage(locale);
      // 내가 등록해 둔 정지 콜백은 빼고 다른 소리만 멈춘다.
      if (claimFocus) {
        await AudioFocus.instance.claim(except: _stopSpeaking);
      }
      ttsTakeCallbacks(_tts);
      await _tts.speak(text);
    } catch (_) {
      _setSpeaking(false);
    }
  }

  @override
  void dispose() {
    _repeatTimer?.cancel();
    _speakingWatchdog?.cancel();
    // 우리가 멈추는 것이다. iOS는 stop() 뒤에도 '다 읽었다'를 보내 와서, 시트를
    // 닫으면 끝까지 듣지 않은 문장의 듣기 횟수가 올랐다(안드로이드 점검 검토).
    _stoppedByUs = true;
    AudioFocus.instance.unregisterBackground(_stopSpeaking);
    unawaited(_tts.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 켜진 것을 또렷하게 보여 준다. 기본 isSelected 색은 밝은 시트 위에서
    // 꺼진 것과 거의 같아 보였다(5차 320).
    ButtonStyle onStyle() => IconButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          key: widget.speakKey,
          tooltip: _speaking && !_repeating ? '듣기 멈추기' : '듣기',
          onPressed: _toggleSpeak,
          isSelected: _speaking && !_repeating,
          style: _speaking && !_repeating ? onStyle() : null,
          icon: const Icon(Icons.volume_up_rounded),
          selectedIcon: const Icon(Icons.graphic_eq_rounded),
        ),
        if (widget.showRepeat) ...[
          const SizedBox(width: 4),
          IconButton.filledTonal(
            key: widget.repeatKey,
            tooltip: _repeating ? '반복 멈추기' : '반복 듣기',
            onPressed: _toggleRepeat,
            isSelected: _repeating,
            style: _repeating ? onStyle() : null,
            icon: const Icon(Icons.repeat_rounded),
            selectedIcon: const Icon(Icons.repeat_on_rounded),
          ),
        ],
      ],
    );
  }
}
