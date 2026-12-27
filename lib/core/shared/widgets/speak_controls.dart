// 글을 읽어 주는 단추 둘(듣기·반복 듣기). 문장 상세와 단어 상세가 같이 쓴다.
//
// 전에는 문장 상세에만 듣기가 있었고, 단어에는 소리가 아예 없었다(5차 320).
// 규칙(언어별 음성, 반복 간격, 다른 소리가 나면 멈추기)을 화면마다 따로 적으면
// 한 곳만 고쳐지므로 여기 하나로 둔다.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_tts/flutter_tts.dart';

import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';

/// 앱이 아는 언어의 기기 음성 코드.
const Map<String, String> ttsLocales = {
  '영어': 'en-US',
  '일본어': 'ja-JP',
  '중국어': 'zh-CN',
};

/// 기기에서 소리를 낼 수 없을 때(음성 기능 준비 실패).
const String ttsNotReadyHint = '이 기기에서는 읽어 줄 수 없어요.';

/// 그 언어의 음성이 기기에 깔려 있지 않을 때.
///
/// 음성을 받는 화면을 바로 열 수 있으면 [VoiceDownloadButton]을 함께 두고 말은
/// 짧게 한다.
String get ttsNoVoiceHint => canOpenVoiceDownload
    ? '이 언어의 음성이 기기에 없어요.'
    : '이 언어의 음성이 기기에 없어요. 기기 설정에서 받을 수 있어요.';

/// 음성을 받는 화면으로 가는 단추의 이름.
const String voiceDownloadLabel = '음성 받기';

/// 음성을 받는 화면을 못 열었을 때.
const String voiceDownloadFailedHint = '휴대폰 설정에서 음성(TTS)을 받아 주세요.';

Future<void> _downloadVoice() async {
  if (!await openVoiceDownload()) showToast(voiceDownloadFailedHint);
}

/// 그 언어의 음성이 없다고 화면 아래에 알린다.
void showNoVoiceToast() => showToast(
      ttsNoVoiceHint,
      action: canOpenVoiceDownload
          ? (
              label: voiceDownloadLabel,
              onPressed: () => unawaited(_downloadVoice())
            )
          : null,
    );

/// 시트 안의 알림 옆에 두는 '음성 받기'. 알림이 [ttsNoVoiceHint]일 때만 그린다.
class VoiceDownloadButton extends StatelessWidget {
  const VoiceDownloadButton({super.key, required this.notice, this.color});

  /// 지금 띄운 알림.
  final String notice;

  /// 글자색. 어두운 알림 띠 위에서만 정한다.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (!canOpenVoiceDownload || notice != ttsNoVoiceHint) {
      return const SizedBox.shrink();
    }
    return TextButton(
      key: const ValueKey('download-voice'),
      style: TextButton.styleFrom(foregroundColor: color),
      onPressed: () => unawaited(_downloadVoice()),
      child: const Text(voiceDownloadLabel),
    );
  }
}

/// 음성을 아직 받지 못했고 인터넷으로도 읽지 못했을 때.
const String ttsVoiceNotDownloadedHint =
    '이 언어의 음성을 아직 못 받았어요. 인터넷을 확인하고 다시 들어 주세요.';

/// 음성은 있는데 이번에 읽지 못했을 때.
const String ttsFailedHint = '지금은 읽어 줄 수 없어요. 다시 눌러 주세요.';

/// 한 번 읽고 다시 읽기까지 쉬는 시간.
const Duration speakRepeatGap = Duration(milliseconds: 700);

/// 읽어 줄 글: [text]에서 이모지와 그림 글자(♥·♪·★)를 뺀 것.
///
/// 읽어 주는 엔진은 이모지의 이름을 읽는다. 'Good job 😀🎉👍❤️'를 'Good job
/// grinning face, party popper…'로 3초 동안 읽었다(손님 눈 목록 25 '처2', 12-25).
/// 문장에 없는 말이라 따라 말할 수도 없다.
///
/// 뺀 자리는 같은 길이의 빈칸으로 채운다. 홈의 말풍선은 엔진이 알려 주는 글자
/// 자리에 맞춰 글을 펼친다. 이모지뿐인 글은 그대로 둔다 - 빈 글을 읽히면 '다
/// 읽었다'가 오지 않는다. 글로 읽는 ©·®·™와 숫자 이모지(5️⃣)의 숫자는 남긴다.
String ttsSpokenText(String text) {
  final spoken =
      text.replaceAllMapped(_pictures, (match) => ' ' * match[0]!.length);
  return spoken.trim().isEmpty ? text : spoken;
}

final RegExp _pictures = RegExp(
  r'(?![©®™])(?:\p{Extended_Pictographic}|\p{Emoji_Modifier}|\p{Regional_Indicator})'
  r'|[\u200D\uFE0E\uFE0F\u20E3]|[\u{E0020}-\u{E007F}]',
  unicode: true,
);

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

/// 엔진이 읽기에 실패했다고 알렸을 때, 그 언어 음성을 아직 못 받아서인지.
///
/// 구글 음성은 받지 않은 언어도 '있다'고 답하고, 인터넷으로 읽으면서 뒤에서
/// 받는다. 그래서 인터넷이 없으면 [ttsVoiceAvailable]을 지나 읽기까지 간 뒤에야
/// 실패가 온다(손님 눈 목록 26 '노2', 12-25 에뮬레이터: 중국어 듣기를 눌러도
/// 소리도 안내도 없었다). 아이폰에는 이 물음이 없다.
Future<bool> ttsVoiceNotDownloaded(FlutterTts tts, String locale,
    {bool? android}) async {
  if (!(android ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android))) {
    return false;
  }
  try {
    return await tts.isLanguageInstalled(locale) == false;
  } catch (_) {
    return false;
  }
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

/// 앱이 글을 읽는 빠르기. 엔진은 앱 전체가 하나를 나눠 쓰고 마지막에 넣은 값을
/// 기억하므로, 읽기 직전마다 자기 빠르기를 넣어야 한다.
const double normalSpeechRate = 0.45;

/// '천천히'로 읽는 빠르기. 보통보다 1.5배쯤 오래 읽는다. 앵무새와 문장 소리가
/// 빨라 못 알아듣는 사람이 늦출 길이 없었다(손님 눈 목록 46 '두3', 12-27).
///
/// 엔진은 이 값에 비례해 느려지지 않는다. 0.6배인 0.27을 넣었더니 두 기기 모두
/// 1.2~1.3배만 길어졌다. 구글 음성과 애플 음성의 소리 길이를 재서 정한 값이다.
final double slowSpeechRate = !kIsWeb && Platform.isIOS ? 0.1 : 0.17;

/// 상세 창의 큰 글과 그 옆 듣기 단추. 한 줄에 다 안 들어가면 단추가 글 아래로
/// 내려가, 긴 문장이 좁은 칸에서 여러 줄로 꺾이지 않는다.
class SpeakableTitle extends StatelessWidget {
  const SpeakableTitle(
      {super.key, required this.title, required this.controls});

  final Widget title;
  final Widget controls;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [title, controls],
        ),
      );
}

class SpeakControls extends StatefulWidget {
  const SpeakControls({
    super.key,
    required this.text,
    required this.language,
    this.speakKey = const ValueKey('speak-text'),
    this.repeatKey = const ValueKey('repeat-text'),
    this.showSlow = true,
    this.showRepeat = true,
    this.autoPlay = false,
    this.onListened,
    this.onNotice,
    this.background,
  });

  /// 켜지지 않은 단추의 바탕. 기본 바탕과 같은 색 상자 안에 둘 때 준다. 그러지
  /// 않으면 단추가 상자에 묻혀 '천천히'가 그냥 글로 보인다.
  final Color? background;

  /// 읽어 줄 글.
  final String text;

  /// 앱에서 쓰는 언어 이름('영어', '일본어'…). 모르면 영어로 읽는다.
  final String language;

  final Key speakKey;
  final Key repeatKey;

  /// '천천히' 단추를 함께 둘지. 자리가 한 칸뿐인 곳에서는 끈다.
  final bool showSlow;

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
  State<SpeakControls> createState() => SpeakControlsState();
}

class SpeakControlsState extends State<SpeakControls> {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  bool _speaking = false;
  bool _repeating = false;

  /// 지금(또는 마지막에) 천천히 읽는지. 반복 중이면 되풀이도 이 빠르기로 한다.
  bool _slow = false;

  double get _rate => _slow ? slowSpeechRate : normalSpeechRate;

  /// 우리가 멈춘 것인지. iOS는 stop() 뒤에도 '다 읽었다'를 보내 와서,
  /// 끝까지 듣지 않고 멈춰도 듣기 횟수가 올랐다(5차 344, 사용자 신고).
  bool _stoppedByUs = false;

  /// 읽어 달라고 한 뒤 아직 끝나지도 멈추지도 않았는지. 우리가 멈춘 뒤에 늦게
  /// 온 실패까지 알리지 않으려고 본다.
  bool _wantsSound = false;
  Timer? _repeatTimer;

  /// [playOnce]가 기다리는 끝.
  Completer<bool>? _once;

  void _endOnce(bool heard) {
    final once = _once;
    _once = null;
    if (once != null && !once.isCompleted) once.complete(heard);
  }

  /// 보통 빠르기로 한 번 읽는다. 끝까지 읽었으면 true, 멈췄거나 소리를 못 냈으면
  /// false. 내 목소리와 견주어 들을 때 쓴다.
  Future<bool> playOnce() async {
    await _stopSpeaking();
    if (!mounted) return false;
    if (!_ready) {
      _notify(ttsNotReadyHint);
      return false;
    }
    final once = _once = Completer<bool>();
    setState(() => _slow = false);
    await _speakOnce();
    if (!_wantsSound && !_speaking) _endOnce(false);
    return once.future;
  }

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
    _wantsSound = false;
    _endOnce(false);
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
    final perLetter = _slow ? 420 : 250;
    _speakingWatchdog =
        Timer(Duration(milliseconds: 4000 + length * perLetter), () {
      if (!mounted || !_speaking) return;
      _setSpeaking(false);
      _endOnce(false);
      _scheduleRepeat();
    });
  }

  Future<void> _setup() async {
    try {
      _tts.setStartHandler(() {
        _stoppedByUs = false;
        // 빠르기를 바꾸느라 멈춘 앞 읽기가 '다 읽었다'를 보내 되풀이를 걸어
        // 두었을 수 있다(iOS). 겹쳐 읽지 않게 푼다.
        _repeatTimer?.cancel();
        _setSpeaking(true);
        _watchSpeaking();
      });
      _tts.setCompletionHandler(() {
        _speakingWatchdog?.cancel();
        _wantsSound = false;
        _setSpeaking(false);
        // 끝까지 들은 것만 센다. 우리가 멈춘 것이면 세지 않는다.
        if (!_stoppedByUs) {
          widget.onListened?.call();
          _endOnce(true);
        }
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
        _endOnce(false);
        unawaited(_onSpeakFailed());
      });
      await _tts.setSpeechRate(_rate);
      _ready = true;
      if (widget.autoPlay && mounted) unawaited(_speakOnce());
    } catch (_) {
      // 소리를 쓸 수 없으면 눌렀을 때 알린다. 스스로 읽기로 한 자리에서는
      // 누르지 않아도 읽어 줄 줄 알고 기다리므로 바로 알린다.
      if (widget.autoPlay && mounted) _notify(ttsNotReadyHint);
    }
  }

  /// 읽어 달라고 했는데 엔진이 실패했다고 알렸을 때. 전에는 아무 말이 없어서,
  /// 듣기는 눌러도 조용하고 반복은 켜진 색인 채 소리가 나지 않았다.
  Future<void> _onSpeakFailed() async {
    if (!_wantsSound) return;
    _wantsSound = false;
    final notDownloaded = await ttsVoiceNotDownloaded(_tts, _locale);
    if (!mounted) return;
    _notify(notDownloaded ? ttsVoiceNotDownloadedHint : ttsFailedHint);
    if (_repeating) await _stopRepeat();
  }

  String get _locale => ttsLocales[widget.language.trim()] ?? 'en-US';

  void _notify(String message) {
    if (widget.onNotice case final tell?) return tell(message);
    message == ttsNoVoiceHint ? showNoVoiceToast() : showToast(message);
  }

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

  /// 듣기 단추. 읽는 중이면 멈춘다(반복 중이었으면 반복도 끈다). 천천히 읽는
  /// 중이면 보통 빠르기로 처음부터 다시 읽는다.
  Future<void> _toggleSpeak() async {
    if (!_ready) {
      _notify(ttsNotReadyHint);
      return;
    }
    if (_repeating || (_speaking && !_slow)) {
      await _stopRepeat();
      _stoppedByUs = true;
      _endOnce(false);
      await _tts.stop();
      return;
    }
    await _speakAt(slow: false);
  }

  /// '천천히' 단추. 보통으로 읽는 중에 눌러도 처음부터 천천히 다시 읽는다. 반복
  /// 중이면 반복은 두고 빠르기만 바꾼다.
  Future<void> _toggleSlow() async {
    if (!_ready) {
      _notify(ttsNotReadyHint);
      return;
    }
    if (_speaking && _slow && !_repeating) return _stopSpeaking();
    await _speakAt(slow: !(_repeating && _slow));
  }

  /// 읽던 것을 멈추고 [slow] 빠르기로 처음부터 읽는다.
  Future<void> _speakAt({required bool slow}) async {
    _repeatTimer?.cancel();
    if (_speaking) {
      _stoppedByUs = true;
      await _tts.stop();
      if (!mounted) return;
    }
    setState(() => _slow = slow);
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
    setState(() {
      _repeating = true;
      // 천천히 듣던 중이면 그대로 되풀이한다.
      _slow = _slow && _speaking;
    });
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
      final locale = _locale;
      if (!await ttsVoiceAvailable(() => _tts.isLanguageAvailable(locale),
          rebind: () => ttsRebindEngine(_tts, speechRate: _rate))) {
        if (mounted) _notify(ttsNoVoiceHint);
        await _stopRepeat();
        return;
      }
      await _tts.setLanguage(locale);
      await _tts.setSpeechRate(_rate);
      // 내가 등록해 둔 정지 콜백은 빼고 다른 소리만 멈춘다.
      if (claimFocus) {
        await AudioFocus.instance.claim(except: _stopSpeaking);
      }
      ttsTakeCallbacks(_tts);
      _wantsSound = true;
      await _tts.speak(ttsSpokenText(text));
    } catch (_) {
      _setSpeaking(false);
      _endOnce(false);
    }
  }

  @override
  void dispose() {
    _repeatTimer?.cancel();
    _speakingWatchdog?.cancel();
    // 우리가 멈추는 것이다. iOS는 stop() 뒤에도 '다 읽었다'를 보내 와서, 시트를
    // 닫으면 끝까지 듣지 않은 문장의 듣기 횟수가 올랐다(안드로이드 점검 검토).
    _stoppedByUs = true;
    _wantsSound = false;
    _endOnce(false);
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
    final offStyle = widget.background == null
        ? null
        : IconButton.styleFrom(backgroundColor: widget.background);
    final once = _speaking && !_repeating;
    final slowOn = _slow && (_speaking || _repeating);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          key: widget.speakKey,
          tooltip: once && !_slow ? '듣기 멈추기' : '듣기',
          onPressed: _toggleSpeak,
          isSelected: once && !_slow,
          style: once && !_slow ? onStyle() : offStyle,
          icon: const Icon(Icons.volume_up_rounded),
          selectedIcon: const Icon(Icons.graphic_eq_rounded),
        ),
        if (widget.showSlow) ...[
          const SizedBox(width: 4),
          IconButton.filledTonal(
            key: const ValueKey('speak-slow'),
            tooltip: !slowOn
                ? '천천히 듣기'
                : _repeating
                    ? '보통 빠르기로 듣기'
                    : '듣기 멈추기',
            onPressed: _toggleSlow,
            isSelected: slowOn,
            style: (slowOn ? onStyle() : offStyle ?? const ButtonStyle())
                .copyWith(
                    padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 12))),
            icon: ExcludeSemantics(
              child: Text('천천히',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color:
                          slowOn ? colors.onPrimary : colors.onSurfaceVariant)),
            ),
          ),
        ],
        if (widget.showRepeat) ...[
          const SizedBox(width: 4),
          IconButton.filledTonal(
            key: widget.repeatKey,
            tooltip: _repeating ? '반복 멈추기' : '반복 듣기',
            onPressed: _toggleRepeat,
            isSelected: _repeating,
            style: _repeating ? onStyle() : offStyle,
            icon: const Icon(Icons.repeat_rounded),
            selectedIcon: const Icon(Icons.repeat_on_rounded),
          ),
        ],
      ],
    );
  }
}
