import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';

/// 따라 말하기용 음성 인식. 테스트에서 바꿔 끼울 수 있게 인터페이스로 둔다.
bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// 인식기가 주는 입력 크기를 0~1로 맞춘다.
/// iOS는 dBFS(조용하면 -50 아래, 말하면 -30~-10 근처)로, Android는 -2~10 안팎으로 온다.
double normalizeSoundLevel(double level, {required bool ios}) {
  if (level.isNaN) return 0;
  final value = ios ? (level + 50) / 40 : (level + 2) / 12;
  return value.clamp(0.0, 1.0);
}

/// 인식기가 조용해질 때까지 기다리지 않고 스스로 끝냈다. 안드로이드는 말이 1~2초만
/// 끊겨도 그런다. 문장을 다 말했는지는 듣는 화면이 안다(손님 눈 목록 45 '포3').
const speechEndedEarly = 'ended_early';

abstract class PhraseRecognizer {
  /// 인식을 시작한다. 마이크 권한이나 인식 엔진이 없으면 false.
  ///
  /// [onResult]의 `others`는 같은 소리를 달리 들은 후보들이다. 휴대폰은 비슷한
  /// 말 가운데 하나를 골라 첫째로 주는데, 둘째가 맞는 말일 때가 있다.
  /// [onDone]은 끝났을 때 한 번 온다. 오류 이름이나 [speechEndedEarly], 아니면 null.
  Future<bool> start({
    required String localeId,
    required void Function(String text, [List<String> others]) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  });

  Future<void> stop();
}

class SpeechToTextRecognizer implements PhraseRecognizer {
  final SpeechToText _speech = SpeechToText();
  bool _ready = false;
  void Function(String? error)? _onDone;

  /// 마이크가 꺼진 뒤 마지막 말을 기다리는 시계.
  Timer? _lastWords;

  /// 마지막 말을 이만큼까지 기다린다. 플러그인은 2초 뒤에 스스로 끝낸다.
  static const lastWordsLimit = Duration(milliseconds: 2500);

  static const earlyEndGap = Duration(milliseconds: 120);

  /// 듣기를 켤 때마다 하나씩 는다. 앞 듣기의 끝이 새 듣기를 끝내지 않게 견준다.
  int _session = 0;

  /// 안드로이드 인식기가 스스로 끝냈다. 플러그인은 말이 끊기고 4초 뒤에야 끝났다고
  /// 해서, 전에는 그동안 꺼진 마이크에 대고 말했다(12-27). 플러그인이 아직 듣는
  /// 줄 아는 것부터 풀어야 다시 켤 수 있다.
  Future<void> _endEarly() async {
    final session = _session;
    final done = _onDone;
    _onDone = null;
    try {
      await _speech.cancel();
    } catch (_) {/* 이미 끝난 인식은 무시한다. */}
    // 안드로이드 10에서는 플러그인이 0.05초 뒤에 인식기를 버린다. 그 전에 다시
    // 켜면 새 듣기까지 버려진다.
    await Future<void>.delayed(earlyEndGap);
    if (session == _session) done?.call(speechEndedEarly);
  }

  /// 듣기가 끝났다고 한 번만 알린다.
  void _finish(String? error) {
    _lastWords?.cancel();
    final done = _onDone;
    _onDone = null;
    done?.call(error);
  }

  void _onStatus(String status) {
    AppLogger.d('[stt] status: $status');
    if (status == 'done') _finish(null);
    // 마이크가 꺼졌다는 소식은 마지막으로 다듬은 말보다 먼저 온다. 전에는 여기서
    // 끝내서, 말끝이 잘리거나 고쳐 적기 전의 말로 점수를 매겼다(손님 눈 목록 42
    // '서3', 12-27).
    if (status == 'notListening' && _onDone != null) {
      _lastWords?.cancel();
      _lastWords = Timer(lastWordsLimit, () => _finish(null));
    }
  }

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text, [List<String> others]) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    _lastWords?.cancel();
    _session++;
    _onDone = onDone;
    // 듣던 소리가 있으면 먼저 멈춘다. 안 그러면 마이크가 그 소리를 같이
    // 듣고, 사용자도 자기 말과 겹쳐 들린다(5차).
    await AudioFocus.instance.claim();
    if (!_ready) {
      _ready = await _speech.initialize(
        onStatus: _onStatus,
        onError: (error) {
          AppLogger.w(
              '[stt] 오류: ${error.errorMsg} (permanent: ${error.permanent})');
          _finish(error.errorMsg);
        },
      );
    }
    AppLogger.d('[stt] initialize: $_ready, locale: $localeId');
    if (!_ready) return false;
    await _prepareAudioSession();
    await _speech.listen(
      onResult: (result) {
        AppLogger.d(
            '[stt] heard${result.finalResult ? ' (final)' : ''}: "${result.recognizedWords}"');
        onResult(result.recognizedWords, [
          for (final other in result.alternates.skip(1)) other.recognizedWords,
        ]);
        // 마이크가 꺼졌다는 소식보다 마지막 말이 먼저 왔다.
        if (result.finalResult &&
            _isAndroid &&
            !(_lastWords?.isActive ?? false) &&
            _onDone != null) {
          unawaited(_endEarly());
        }
      },
      onSoundLevelChange: (level) {
        _logLevel(level);
        onLevel?.call(normalizeSoundLevel(level, ios: _isIos));
      },
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        cancelOnError: true,
        // 얼마나 들을지는 문장 길이를 아는 화면이 정한다. 아이폰 인식기는 1분을
        // 넘기지 못한다.
        listenFor: const Duration(seconds: 55),
        pauseFor: const Duration(seconds: 4),
      ),
    );
    return true;
  }

  /// 마이크를 쓸 수 있는 세션으로 맞춘다. 읽어 주기와 같은 설정이라
  /// 블루투스 이어폰이 통화용으로 넘어가지 않는다(AppAudioSession).
  Future<void> _prepareAudioSession() =>
      AppAudioSession.useMixed(everyPlatform: true);

  DateTime _lastLevelLog = DateTime.fromMillisecondsSinceEpoch(0);

  void _logLevel(double level) {
    final now = DateTime.now();
    if (now.difference(_lastLevelLog) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastLevelLog = now;
    AppLogger.d('[stt] level: ${level.toStringAsFixed(1)}');
  }

  @override
  Future<void> stop() => _speech.stop();
}
