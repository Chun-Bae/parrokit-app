// 말하면 인식된 만큼 문장 색이 채워지고, 충분히 비슷하면 완료하는 '따라 말하기' 위젯.
//
// 홈 무대에만 있던 것을 문장 상세에서도 쓰려고 따로 뺐다(5차). 화면은 그대로다.
//
// [autoListen]이면 버튼을 누르지 않아도 된다(5차, 사용자 요청). 내 차례가 되면
// 스스로 듣기 시작하고, 통과선을 넘긴 뒤 말이 멎으면 끝내고 다음으로 넘어간다.
// 못 맞춘 채 끝나면 정해진 횟수만큼 혼자 다시 듣는다. 그 뒤에는 멈춰서 기다린다.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/speech_match.dart';

/// 위젯이 시도 하나가 끝났을 때 넘겨주는 결과.
/// 따라 말할 문장을 작은 글씨로 보여 줄지(5차 325).
///
/// 한 화면에 담기는 길이를 넘으면 글자를 줄인다. 자르지는 않는다. 따라
/// 말하려면 문장을 다 봐야 한다.
bool compactPracticePhrase(String phrase) => phrase.trim().length > 80;

class PracticeAttemptResult {
  const PracticeAttemptResult({
    required this.score,
    required this.heard,
    required this.success,
    required this.manual,
    required this.duration,
  });

  final double? score;
  final String heard;
  final bool success;
  final bool manual;
  final Duration duration;
}

/// 망이 없어 인식기가 듣지 못했을 때 오는 오류(speech_to_text의 errorMsg).
///
/// 안드로이드는 기기 안 인식 모델이 없으면 망이 있어야 듣는다. 전에는 이
/// 오류도 '다시 한번 말해볼까요?'로 몇 번 혼자 다시 듣고 실패한 시도로
/// 적었다 - 사용자는 말을 잘못한 줄 알았다(안드로이드 점검 91번, 12-21).
const speechNetworkErrors = {
  'error_network',
  'error_network_timeout',
  'error_server_disconnected',
};

/// [speechNetworkErrors]로 끝났을 때 보일 말. 뒤에 체크 안내가 붙는다.
const speechOfflineMessage = '인터넷이 끊겨 듣지 못했어요.';

/// 휴대폰 음성 인식이 이 언어를 못 들을 때 오는 오류. 안드로이드 구글 인식기는
/// 그 언어 모델이 없으면(내려받지 않았거나 지원 안 함) 이것을 준다. 다시 들어도
/// 똑같아서 혼자 다시 듣지 않는다(안드로이드 점검 106번, 12-21).
const speechLanguageErrors = {
  'error_language_not_supported',
  'error_language_unavailable',
};

/// [speechLanguageErrors]로 끝났을 때 보일 말. 뒤에 체크 안내가 붙는다.
const speechLanguageMessage = '휴대폰 음성 인식이 이 언어를 듣지 못해요.';

/// 말소리가 없었거나 너무 작았을 때 오는 오류.
const _silenceErrors = {'error_no_match', 'error_speech_timeout'};

/// 아무 말도 안 잡혔을 때. 틀리게 말한 것과 다른 일이라 따로 말한다.
const speechSilentMessage = '목소리가 안 들렸어요. 조금 더 크게 말해볼까요?';

/// 사용자가 못 말한 게 아니라 휴대폰 사정으로 못 들은 오류면 보일 말. 아니면 null.
String? speechBlockedMessage(String? error) {
  if (speechNetworkErrors.contains(error)) return speechOfflineMessage;
  if (speechLanguageErrors.contains(error)) return speechLanguageMessage;
  return null;
}

/// 마이크나 음성 인식을 쓸 수 없을 때(권한을 허락하지 않았거나 인식 엔진이
/// 없을 때) 적는 말. 이 말이 떠 있는 동안 '설정 열기' 단추를 같이 보여 준다.
const String speechUnavailableMessage =
    '음성 인식을 쓸 수 없어요. 마이크와 음성 인식 권한을 확인하거나 체크로 넘어가세요.';

/// 마이크를 눌러 말하면 인식된 만큼 문장 색이 채워지고, 충분히 비슷하면 완료한다.
class SpeechPracticeView extends StatefulWidget {
  const SpeechPracticeView(
      {super.key,
      required this.phrase,
      required this.localeId,
      required this.recognizer,
      required this.enabled,
      required this.reduceMotion,
      required this.onAttempt,
      required this.onBeforeStart,
      required this.onComplete,
      this.autoListen = false,
      this.here = true,
      this.hasNext = true,
      this.openSettings});
  final String phrase;
  final String localeId;
  final PhraseRecognizer recognizer;
  final bool enabled;
  final bool reduceMotion;

  /// 버튼을 누르지 않아도 스스로 듣고, 통과하면 스스로 넘어간다.
  final bool autoListen;

  /// 이 화면이 앞에 보이는지. 위에 창이 떠 있으면 false로 준다 - 가려진 화면이
  /// 마이크를 켜 두지 않게 멈췄다가, 다시 보이면 이어서 듣는다.
  final bool here;

  /// 체크를 누르면 다음 문장이 나오는지. 문장 상세는 문장이 하나라 누르면 연습이
  /// 기록될 뿐인데, 거기서도 '다음 문장으로 넘어가요'라고 했다(12-27).
  final bool hasNext;
  final void Function(double? score) onComplete;

  /// 마이크를 켜거나 체크를 누르기 직전에 부른다. 앵무새가 말하는 중이면 멈추게 한다.
  final VoidCallback onBeforeStart;

  /// 시도가 끝날 때마다 알린다. 점수는 인식 없이 직접 넘긴 경우 null.
  final void Function(PracticeAttemptResult result) onAttempt;

  /// 휴대폰 설정의 이 앱 화면을 연다. 비우면 진짜 설정을 연다(테스트에서 바꿔 낀다).
  final Future<bool> Function()? openSettings;
  @override
  State<SpeechPracticeView> createState() => SpeechPracticeViewState();
}

class SpeechPracticeViewState extends State<SpeechPracticeView>
    with WidgetsBindingObserver {
  bool listening = false;

  /// 마이크를 눌러 껐고, 마지막으로 다듬은 말을 기다리는 중.
  ///
  /// 말을 마치자마자 끄는 사람이 많은데, 끝 낱말은 끈 뒤에 온다. 전에는 끄는 순간
  /// 점수를 매겨 끝 낱말이 빠졌다(손님 눈 목록 42 '서3', 12-27).
  bool settling = false;
  Timer? settleTimer;
  static const _settleLimit = Duration(milliseconds: 1500);

  bool get _hearing => listening || settling;

  /// 이 문장에서 지금까지 가장 잘한 점수. 다시 말해 더 못했어도 체크를 누르면
  /// 이것으로 남는다.
  double kept = 0;

  /// 이 문장을 잇달아 못 맞춘 횟수.
  int misses = 0;

  String get _checkNote =>
      widget.hasNext ? '체크를 누르면 다음 문장으로 넘어가요.' : '체크를 누르면 연습으로 남아요.';

  /// 이번에 말한 것 가운데 가장 잘 맞은 것. 점수와 켜진 글자를 같이 갖는다.
  SpeechMatch? best;
  double get score => best?.score ?? 0;

  /// 지금 마이크로 들어오는 목소리 크기(0~1).
  double level = 0;

  /// 이 크기를 넘어야 소리가 난다고 보고 음파를 켠다.
  static const _voiceThreshold = 0.25;
  String? message;

  /// 마이크를 켠 시각과 그동안 인식된 말. 시도가 끝나면 기록으로 넘긴다.
  DateTime? attemptStart;
  String heard = '';

  /// 숨 쉬는 사이 인식기가 끝나 다시 켰을 때, 그 앞에 말한 것. 새로 들은 말을
  /// 여기에 잇는다(손님 눈 목록 45 '포3', 12-27).
  String carried = '';

  /// 문장 길이에 맞춘 시간이 다 되면 듣기를 마친다.
  Timer? limitTimer;

  /// 스스로 듣기까지 기다리는 시간. 앵무새 소리가 완전히 멎은 뒤 켜려고 둔다.
  static const _autoStartDelay = Duration(milliseconds: 500);

  /// 못 맞춘 채 끝났을 때 스스로 다시 듣기까지 기다리는 시간.
  static const _autoRetryDelay = Duration(milliseconds: 900);

  /// 통과한 뒤 '잘했어요'를 보여 주고 다음으로 넘어가기까지 기다리는 시간.
  static const _autoAdvanceDelay = Duration(milliseconds: 1200);

  /// 스스로 다시 듣는 최대 횟수. 끝없이 듣고 있지 않게 막는다.
  static const _autoRetryLimit = 2;

  Timer? autoTimer;
  int autoTries = 0;

  /// 스스로 듣는 중에 마이크를 눌러 멈췄다. 다시 누를 때까지는 혼자 켜지 않는다.
  bool autoStopped = false;

  /// 앱이 화면에 있는지. 홈으로 나가거나 화면을 끄면 false.
  bool _appShown = true;

  /// 듣다가(또는 들으려다가) 자리를 떠서 멈췄다. 돌아오면 이어서 듣는다.
  bool _cutByLeaving = false;

  bool get _away => !_appShown || !widget.here;

  /// 이번 시도를 이미 완료로 넘겼다. 다시 말하기 전까지는 또 넘기지 않는다.
  ///
  /// 전에는 체크를 누를 때마다 같은 점수로 XP와 연습 수가 또 올라갔다
  /// (5차, 사용자 신고).
  bool completed = false;

  /// 한 번 끝낸 뒤 처음으로 되돌린다. 다음 시도는 0점부터 시작한다.
  void resetAttempt() {
    passTimer?.cancel();
    attemptStart = null;
    kept = 0;
    misses = 0;
    setState(() {
      best = null;
      heard = '';
      level = 0;
      message = null;
    });
  }

  /// 체크를 눌렀을 때. 아직 말하지 않았으면 아무 일도 하지 않는다.
  void completeByHand() {
    autoTimer?.cancel();
    widget.onBeforeStart();
    if (completed && score == 0 && attemptStart == null) {
      // 방금 완료하고 아직 다시 말하지 않았다. 또 올려 주지 않는다.
      setState(() => message = '한 번 더 말하고 눌러 주세요.');
      return;
    }
    // 이미 기록된 시도(말하고 끝난 경우)는 다시 기록하지 않는다.
    if (attemptStart != null || score == 0) {
      finishAttempt(success: true, manual: true);
    }
    final top = math.max(score, kept);
    final earned = top > 0 ? top : null;
    unawaited(stopListening());
    completed = true;
    resetAttempt();
    widget.onComplete(earned);
  }

  /// 지금 스스로 듣고 넘어가도 되는지.
  bool get canAutoListen => widget.autoListen && widget.enabled && !autoStopped;

  /// 지금까지 들은 것을 버리고 처음부터 다시 듣는다('다시 하기').
  ///
  /// 자동으로 듣다 보면 엉뚱한 소리가 먼저 들어갈 수 있어서, 마이크 버튼
  /// 대신 이 버튼을 둔다(5차, 사용자 요청).
  Future<void> restartListening() async {
    autoTimer?.cancel();
    passTimer?.cancel();
    autoStopped = false;
    autoTries = 0;
    completed = false;
    if (_hearing) {
      await stopListening();
      if (!mounted) return;
    }
    setState(() {
      best = null;
      heard = '';
      message = null;
    });
    await toggleListening(byHand: true);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = WidgetsBinding.instance.lifecycleState;
    _appShown = now == null ||
        now == AppLifecycleState.resumed ||
        now == AppLifecycleState.inactive;
    scheduleAutoListen(_autoStartDelay);
  }

  /// 앱을 나가거나 화면을 끄면 마이크를 끈다.
  ///
  /// 전에는 홈으로 나가도 하던 듣기가 끝까지 가고, 못 맞췄으니 혼자 다시 켜기까지
  /// 했다(12-25 에뮬레이터: 나간 뒤 6초 동안 두 번 더 켜짐). `inactive`는 권한을
  /// 묻는 창이 떠도 오므로 거기서는 끄지 않는다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _appShown = true;
        _backFromSettings();
        _comeBack();
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _appShown = false;
        _leave();
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  void _leave() {
    if (!mounted || !_away || !listening) return;
    if (score >= speechPassScore) {
      // 이미 맞췄다. 말을 더 기다리지 않고 통과로 끝낸다.
      completePass();
      return;
    }
    // 말할 틈이 없었던 것이라 실패로 적지도, 한 번 들은 것으로 세지도 않는다.
    attemptStart = null;
    autoTries = math.max(0, autoTries - 1);
    _cutByLeaving = true;
    setState(() {
      best = null;
      heard = '';
      message = null;
    });
    unawaited(stopListening());
  }

  /// '설정 열기'로 나갔다. 돌아오면 막혔다는 글을 치우고 다시 들어 본다.
  bool _wentToSettings = false;

  /// 전에는 설정에서 마이크를 켜고 와도 '쓸 수 없어요'가 그대로 있고, 스스로
  /// 듣던 화면도 멈춘 채였다(손님 눈 목록 34 '미2', 12-26). 아직 못 쓰면 다시
  /// 들을 때 같은 글이 뜬다.
  void _backFromSettings() {
    if (!mounted || !_wentToSettings) return;
    _wentToSettings = false;
    if (message != speechUnavailableMessage) return;
    setState(() => message = null);
    scheduleAutoListen(_autoStartDelay);
  }

  void _comeBack() {
    if (!mounted || _away || !_cutByLeaving) return;
    _cutByLeaving = false;
    scheduleAutoListen(_autoStartDelay);
  }

  @override
  void didUpdateWidget(covariant SpeechPracticeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 자리를 떠서 멈추는 것이면 아래 [_leave]가 실패로 적지 않고 끈다.
    if (!widget.enabled && widget.here && listening) {
      unawaited(stopListening());
    }
    if (widget.here != oldWidget.here) {
      // 기록을 넘기면 위 화면이 다시 그려진다. 그리는 중에는 못 하므로 뒤로 미룬다.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _leave();
        _comeBack();
      });
    }
    // 내 차례가 되면(autoListen이 켜지면) 스스로 듣기 시작한다.
    if (widget.autoListen && !oldWidget.autoListen) autoStopped = false;
    scheduleAutoListen(_autoStartDelay);
  }

  /// 듣고 있지도, 이미 예약돼 있지도 않으면 스스로 듣기를 예약한다.
  void scheduleAutoListen(Duration delay) {
    if (!canAutoListen || listening || (autoTimer?.isActive ?? false)) return;
    if (autoTries > _autoRetryLimit) return;
    autoTimer = Timer(delay, () {
      if (!mounted || !canAutoListen || listening) return;
      if (_away) {
        _cutByLeaving = true;
        return;
      }
      unawaited(toggleListening());
    });
  }

  Future<void> toggleListening({bool byHand = false}) async {
    if (!widget.enabled) return;
    autoTimer?.cancel();
    if (listening) {
      if (!byHand) return stopListening();
      // 손으로 멈추면 혼자 다시 켜지 않는다. 마이크를 다시 누르면 이어서 한다.
      autoStopped = true;
      return _settle();
    }
    // 마지막 말을 기다리는데 마이크를 또 눌렀다. 그 시도부터 끝낸다.
    if (settling) handleDone(null);
    if (byHand) {
      autoStopped = false;
      autoTries = 0;
    }
    widget.onBeforeStart();
    setState(() {
      best = null;
      message = null;
      heard = '';
    });
    carried = '';
    final started = await _openMic();
    if (!mounted) return;
    if (!started) {
      setState(() => message = speechUnavailableMessage);
      return;
    }
    if (_away) {
      // 켜지는 사이에 나갔다.
      _cutByLeaving = true;
      return stopListening();
    }
    attemptStart = DateTime.now();
    completed = false;
    autoTries++;
    limitTimer?.cancel();
    limitTimer = Timer(practiceTimeLimit(widget.phrase), () {
      if (mounted && listening) unawaited(_settle());
    });
    setState(() => listening = true);
  }

  Future<bool> _openMic() async {
    try {
      return await widget.recognizer.start(
        localeId: widget.localeId,
        onResult: handleResult,
        onDone: handleDone,
        onLevel: handleLevel,
      );
    } catch (_) {
      return false; // 플러그인이 없거나 권한이 막힌 경우로 본다.
    }
  }

  /// 숨을 쉬는 사이 끝난 마이크를 다시 켜고, 앞에 말한 것에 이어 듣는다.
  Future<void> _keepListening() async {
    carried = heard;
    final attempt = attemptStart;
    final started = await _openMic();
    if (!mounted) return;
    if (!listening) {
      // 켜지는 사이에 멈췄다.
      try {
        await widget.recognizer.stop();
      } catch (_) {/* 이미 멈춘 인식은 무시한다. */}
    } else if (!started && attemptStart == attempt) {
      handleDone(null);
    }
  }

  /// 마이크를 끄고, 마지막 말이 오면 점수를 매긴다.
  Future<void> _settle() async {
    passTimer?.cancel();
    limitTimer?.cancel();
    setState(() {
      listening = false;
      settling = true;
      level = 0;
    });
    settleTimer = Timer(_settleLimit, () => handleDone(null));
    try {
      await widget.recognizer.stop();
    } catch (_) {/* 이미 멈춘 인식은 무시한다. */}
  }

  /// 진행 중인 시도를 기록으로 넘긴다. 이미 넘겼으면 아무것도 하지 않는다.
  void finishAttempt({required bool success, bool manual = false}) {
    final start = attemptStart;
    if (start == null && !manual) return;
    attemptStart = null;
    kept = math.max(kept, score);
    misses = success ? 0 : misses + 1;
    widget.onAttempt(PracticeAttemptResult(
      score: manual && score == 0 ? null : score,
      heard: heard,
      success: success,
      manual: manual,
      duration:
          start == null ? Duration.zero : DateTime.now().difference(start),
    ));
  }

  void handleResult(String text, [List<String> others = const []]) {
    if (!mounted || !_hearing) return;
    String joined(String part) => carried.isEmpty ? part : '$carried $part';
    var words = joined(text);
    var next = matchSpeech(widget.phrase, words, locale: widget.localeId);
    // 'their'를 'there'로 적는 것처럼 휴대폰의 첫 후보만 틀릴 때가 있다. 들은
    // 후보 가운데 문장과 가장 가까운 것을 내가 말한 것으로 본다.
    for (final other in others) {
      final whole = joined(other);
      final match = matchSpeech(widget.phrase, whole, locale: widget.localeId);
      if (match.score > next.score) (words, next) = (whole, match);
    }
    setState(() {
      // 내가 말한 것이 그대로 보여야 어디가 틀렸는지 안다(5차, 사용자 요청).
      heard = words;
      if (next.score > score) best = next;
    });
    if (score >= speechPassScore) {
      // 통과선을 넘어도 끝까지 말할 수 있게 계속 듣는다. 다 맞췄거나 잠깐 말이 없으면 끝낸다.
      passTimer?.cancel();
      if (score >= 0.999) {
        completePass();
      } else {
        passTimer = Timer(
            stoppedMidway(widget.phrase, heard, best)
                ? _breathGap
                : _passQuietGap,
            completePass);
      }
    }
  }

  /// 통과 후 이만큼 새 인식이 없으면 말이 끝난 것으로 보고 점수를 확정한다.
  static const _passQuietGap = Duration(milliseconds: 1500);

  /// 끝까지 말하지 않았으면 숨을 쉬는 것일 수 있어 조금 더 기다린다.
  static const _breathGap = Duration(milliseconds: 2500);
  Timer? passTimer;

  void completePass() {
    passTimer?.cancel();
    limitTimer?.cancel();
    if (!mounted || !_hearing) return;
    finishAttempt(success: true);
    unawaited(stopListening());
    final auto = canAutoListen;
    setState(
        () => message = auto ? '잘했어요! 다음 문장으로 넘어가요.' : '잘했어요! $_checkNote');
    if (!auto) return;
    autoTimer?.cancel();
    autoTimer = Timer(_autoAdvanceDelay, () {
      if (!mounted || !canAutoListen) return;
      final earned = score > 0 ? score : null;
      completed = true;
      resetAttempt();
      widget.onComplete(earned);
    });
  }

  /// 실제 입력 크기를 받아 막대에 반영한다. 급하게 튀지 않게 조금씩 따라가게 한다.
  void handleLevel(double next) {
    if (!mounted || !listening) return;
    setState(() => level = level + (next - level) * 0.5);
  }

  void handleDone(String? error) {
    if (!mounted || !_hearing) return;
    if (error == speechEndedEarly) {
      if (listening && stoppedMidway(widget.phrase, heard, best)) {
        unawaited(_keepListening());
        return;
      }
      error = null;
    }
    passTimer?.cancel();
    limitTimer?.cancel();
    // 맞춘 채 끝났다. 스스로 듣는 중이면 다음 문장으로 넘긴다.
    if (score >= speechPassScore) return completePass();
    settleTimer?.cancel();
    settling = false;
    final blocked = speechBlockedMessage(error);
    if (blocked != null) {
      // 망·언어 모델 탓이지 못 말한 것이 아니다. 실패로 적지 않고 혼자 다시
      // 듣지도 않는다(91·106번).
      attemptStart = null;
      setState(() {
        listening = false;
        level = 0;
        message = '$blocked $_checkNote';
      });
      return;
    }
    finishAttempt(success: false);
    // 못 맞춘 채 끝났으면 정해진 횟수까지는 혼자 다시 듣는다.
    final retry = canAutoListen && autoTries <= _autoRetryLimit;
    setState(() {
      listening = false;
      level = 0;
      if (canAutoListen && !retry) {
        message = '다시 하기를 누르면 또 들을게요. $_checkNote';
      } else if (heard.isEmpty &&
          (error == null || _silenceErrors.contains(error))) {
        message = speechSilentMessage;
      } else {
        // 여러 번 해도 안 맞는 말이 있다(이름, 드문 낱말). 넘어가는 길을 알린다.
        message = misses < 2 || canAutoListen
            ? '다시 한번 말해볼까요?'
            : '다시 한번 말해볼까요? $_checkNote';
      }
    });
    if (retry) scheduleAutoListen(_autoRetryDelay);
  }

  Future<void> stopListening() async {
    passTimer?.cancel();
    limitTimer?.cancel();
    settleTimer?.cancel();
    settling = false;
    finishAttempt(success: score >= speechPassScore);
    if (mounted) {
      setState(() {
        listening = false;
        level = 0;
      });
    }
    try {
      await widget.recognizer.stop();
    } catch (_) {/* 이미 멈춘 인식은 무시한다. */}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    autoTimer?.cancel();
    passTimer?.cancel();
    limitTimer?.cancel();
    settleTimer?.cancel();
    unawaited(widget.recognizer.stop().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final active = palette.primary;
    final idle = palette.muted;
    return Column(children: [
      Text.rich(
          TextSpan(children: [
            for (final (text, on) in saidRuns(widget.phrase, best?.said))
              TextSpan(text: text, style: TextStyle(color: on ? active : idle)),
          ]),
          textAlign: TextAlign.center,
          // 긴 문장(200자까지 쓸 수 있다)은 글자를 줄여 담는다. 큰 글씨
          // 그대로면 열 줄이 넘어 마이크 줄이 화면 밖으로 밀렸다(5차 325).
          style: compactPracticePhrase(widget.phrase)
              ? context.texts.titleMedium.copyWith(height: 1.45)
              : context.texts.headlineSmall.copyWith(height: 1.5)),
      if (score > 0) ...[
        const SizedBox(height: 8),
        Text('${(score * 100).round()}점',
            key: const ValueKey('speech-score'),
            style: context.texts.titleLarge
                .copyWith(color: score >= speechPassScore ? active : idle)),
      ],
      const SizedBox(height: 16),
      Row(children: [
        if (widget.autoListen)
          // 자동으로 듣는 동안에는 켜고 끄는 버튼이 필요 없다. 잘못 들어갔을 때
          // 처음부터 다시 하는 버튼만 둔다(5차, 사용자 요청).
          //
          // 이름을 따로 붙인 단추는 안쪽 이름을 뺀다. 화면 읽기가 같은 단추를
          // 두 번 읽었다(손님 눈 목록 50 '프3', 12-27).
          Semantics(
              label: '처음부터 다시 말하기',
              button: true,
              enabled: widget.enabled,
              onTap: widget.enabled ? restartListening : null,
              excludeSemantics: true,
              child: IconButton.filledTonal(
                  key: const ValueKey('restart-practice'),
                  tooltip: '다시 하기',
                  onPressed: widget.enabled ? restartListening : null,
                  style: IconButton.styleFrom(
                      backgroundColor: palette.primary.withValues(alpha: 0.12),
                      foregroundColor: active),
                  icon: const Icon(Icons.refresh_rounded)))
        else
          Semantics(
              label: listening ? '음성 인식 중지' : '마이크를 누르고 따라 말하기',
              button: true,
              enabled: widget.enabled,
              onTap:
                  widget.enabled ? () => toggleListening(byHand: true) : null,
              excludeSemantics: true,
              child: IconButton.filledTonal(
                  key: const ValueKey('preview-microphone'),
                  tooltip: listening ? '음성 인식 중지' : '따라 말하기 시작',
                  onPressed: widget.enabled
                      ? () => toggleListening(byHand: true)
                      : null,
                  style: IconButton.styleFrom(
                      backgroundColor: listening
                          ? active
                          : palette.primary.withValues(alpha: 0.12),
                      foregroundColor: listening ? palette.surface : active),
                  icon: Icon(
                      listening ? Icons.stop_rounded : Icons.mic_rounded))),
        const SizedBox(width: 12),
        Expanded(
            child: SizedBox(
                height: 48,
                child: LayoutBuilder(builder: (context, constraints) {
                  final count = math.max(1, (constraints.maxWidth / 7).floor());
                  return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: List.generate(count, (i) {
                        final base = 8 + (math.sin(i * 1.7).abs() * 23);
                        // 소리가 날 때만 막대가 색을 띠고 크기에 맞춰 커진다. 조용하면 낮게 멈춘다.
                        final voiced = listening && level > _voiceThreshold;
                        final strength = voiced
                            ? (level - _voiceThreshold) / (1 - _voiceThreshold)
                            : 0.0;
                        final wave = 0.2 + strength * 0.8;
                        return Container(
                            key: ValueKey('wave-bar-$i'),
                            width: 3,
                            height: base * wave,
                            decoration: BoxDecoration(
                                color: voiced ? active : palette.surfaceAlt,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.track)));
                      }));
                }))),
        const SizedBox(width: 12),
        IconButton(
            key: const ValueKey('complete-repeat'),
            tooltip: '따라 말하기 완료',
            onPressed: widget.enabled ? completeByHand : null,
            // 아직 말하지 않았으면 빈 체크다. 꽉 찬 파란 체크가 처음부터 있어서
            // 이미 끝낸 것처럼 보였다(아이폰, 12-28).
            icon: Icon(
                completed || heard.isNotEmpty
                    ? Icons.check_circle_rounded
                    : Icons.check_circle_outline_rounded,
                color: active,
                size: 30)),
      ]),
      if (heard.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(children: [
            Text('내가 말한 것',
                style: context.texts.labelSmall.copyWith(color: idle)),
            const SizedBox(height: 2),
            Text(heard,
                key: const ValueKey('speech-heard'),
                textAlign: TextAlign.center,
                style: context.texts.bodyReading.copyWith(color: palette.ink)),
          ]),
        ),
      // 안내 글이 생겼다 사라질 때마다(다시 들을 때마다) 아래 카드가 들썩였다
      // (안드로이드 점검 12-20, 아이폰도 같은 코드). 두 줄 자리를 늘 잡아 둔다 —
      // 더 긴 글이면 늘어난다.
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Builder(builder: (context) {
          final style = context.texts.bodySmall.copyWith(color: idle);
          final line =
              MediaQuery.textScalerOf(context).scale(style.fontSize ?? 12) *
                  (style.height ?? 1.3);
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: line * 2),
            child: message == null
                ? const SizedBox(width: double.infinity)
                : message != speechUnavailableMessage
                    // 화면을 못 보는 사람은 몇 점인지 찾아다녀야 했다. 끝나면
                    // 점수와 함께 말해 준다. 곧 다시 들을 때는 그 말이 마이크에
                    // 들어가므로 조용히 둔다.
                    ? Semantics(
                        liveRegion:
                            !widget.autoListen || score >= speechPassScore,
                        label: score > 0
                            ? '${(score * 100).round()}점. $message'
                            : message,
                        excludeSemantics: true,
                        child: Text(message!,
                            key: const ValueKey('speech-message'),
                            textAlign: TextAlign.center,
                            style: style),
                      )
                    // 권한을 허락하지 않은 사람은 이 글만 보고 설정을 스스로
                    // 찾아가야 했다. 바로 가는 단추를 둔다(손님 눈 목록 7 '소').
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(message!,
                              key: const ValueKey('speech-message'),
                              textAlign: TextAlign.center,
                              style: style),
                        ),
                        TextButton(
                          key: const ValueKey('speech-open-settings'),
                          style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact),
                          onPressed: () {
                            _wentToSettings = true;
                            unawaited((widget.openSettings ??
                                openAppSystemSettings)());
                          },
                          child: const Text('설정 열기'),
                        ),
                      ]),
          );
        }),
      ),
    ]);
  }
}

/// 앵무새가 한 문장을 말하고 다음 문장으로 넘어가기 전 쉬는 시간을 정한다.
