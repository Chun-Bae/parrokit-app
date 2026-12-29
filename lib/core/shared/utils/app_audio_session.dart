// 앱이 내는 소리의 오디오 세션 설정 한 곳(사용자 요청 2026-12-03).
//
// 블루투스 이어폰은 두 가지 길로 소리를 낸다.
//   - A2DP: 음악용. 소리가 좋다. 이어폰 마이크는 못 쓴다.
//   - HFP : 통화용. 이어폰 마이크를 쓰는 대신 소리가 전화 음질로 떨어진다.
//
// 전에는 홈 앵무새의 읽어 주기와 따라 말하기 준비가 저마다 세션을 정하면서
// HFP를 허락(allowBluetooth)했다. 그러면 소리가 나는 순간 iOS가 이어폰을
// 통화용으로 돌려서, 우리 소리도 같이 나던 다른 앱의 음악도 물먹은 소리가
// 됐다. 한 번 그렇게 정해진 세션은 앱 전체에 남아서 쇼츠·미리 듣기까지 같은
// 소리로 났다.
//
// 이제는 겹쳐 나는 소리가 모두 이 설정 하나를 쓴다. HFP는 넣지 않는다.
// 마이크는 폰 마이크를 쓰고, 소리는 A2DP로 그대로 나간다. 말하기와 듣기가
// 같은 설정이라 둘을 오갈 때 이어폰이 길을 바꾸느라 끊기는 일도 없다.
//
// 플러그인(speech_to_text)이 제 손으로 넣는 HFP는 iOS 쪽
// AudioSessionGuard.swift가 뺀다. 클립 플레이어는 주인공 소리라 제 설정
// (playback)을 쓰고, 틀 때마다 스스로 되돌린다(NativePlayer.swift).

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:video_player/video_player.dart';

import 'package:parrokit/core/shared/utils/app_logger.dart';

class AppAudioSession {
  AppAudioSession._();

  /// 겹쳐 나는 소리(읽어 주기·따라 말하기·쇼츠·미리 듣기)가 쓰는 설정.
  ///
  /// - playAndRecord: 읽어 주기와 따라 말하기가 같은 세션을 쓴다
  /// - defaultToSpeaker: 이어폰이 없으면 통화 스피커가 아니라 큰 스피커로
  /// - allowBluetoothA2dp: 블루투스 이어폰으로는 음악용 길로
  /// - mixWithOthers: 다른 앱에서 듣던 소리를 끊지 않고 겹쳐 낸다
  static final AudioSessionConfiguration mixed = AudioSessionConfiguration(
    avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
    avAudioSessionCategoryOptions:
        AVAudioSessionCategoryOptions.defaultToSpeaker |
            AVAudioSessionCategoryOptions.allowBluetoothA2dp |
            AVAudioSessionCategoryOptions.mixWithOthers,
    avAudioSessionMode: AVAudioSessionMode.defaultMode,
  );

  /// flutter_tts에 넘기는 같은 설정.
  static const IosTextToSpeechAudioCategory ttsCategory =
      IosTextToSpeechAudioCategory.playAndRecord;

  static const List<IosTextToSpeechAudioCategoryOptions> ttsOptions = [
    IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
    IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
    IosTextToSpeechAudioCategoryOptions.mixWithOthers,
  ];

  /// 세션에 실제로 적는 길. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static Future<void> Function(AudioSessionConfiguration configuration) apply =
      _configure;

  static Future<void> _configure(
      AudioSessionConfiguration configuration) async {
    final session = await AudioSession.instance;
    await session.configure(configuration);
  }

  /// 듣던 기기(이어폰·블루투스)가 없어질 때마다 온다. 아이폰의 앵무새가 쓴다
  /// (EarphoneButtons). 듣기만 하고 세션은 건드리지 않는다.
  static Future<Stream<void>> unplugged() async =>
      (await AudioSession.instance).becomingNoisyEventStream;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 앱을 내린 뒤에도 이어지는 클립 소리를 내기 직전에 부른다.
  ///
  /// '말소리'라고 알려 둔다. 음악으로 알려 두면 길 안내나 알림음이 끼어들 때
  /// 안드로이드가 소리만 줄이고 계속 틀어서, 그동안 지나간 줄을 못 들었다.
  /// 말소리는 그동안 멈췄다가 그 자리부터 잇는다(손님 눈 목록 28 '토2', 12-26
  /// 에뮬레이터). 아이폰은 제 플레이어가 따로 정한다.
  static Future<void> useClip() async {
    if (!_isAndroid) return;
    try {
      await apply(const AudioSessionConfiguration.speech());
    } catch (error) {
      AppLogger.w('[AppAudioSession] 오디오 세션 설정 실패: $error');
    }
  }

  /// 정한 세션을 켠다. 못 켜면 false이거나 던진다. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static Future<bool> Function() activate = _activate;

  static Future<bool> _activate() async =>
      (await AudioSession.instance).setActive(true);

  /// 아이폰에서 앱을 내린 뒤에 앵무새가 말을 잇기 직전에 부른다.
  ///
  /// 겹쳐 내는 소리([mixed])는 잠금 화면에 재생 카드가 안 뜨고 이어폰 단추도 안
  /// 온다. 그래서 혼자 내는 소리로 바꾼다. 앱을 이미 내린 뒤라 아이폰이 안 된다고
  /// 하면 겹쳐서라도 낸다. 돌아와서 앵무새가 다시 말할 때 [useMixed]가 되돌린다.
  static Future<void> useAway() async {
    if (!_isIos) return;
    try {
      await apply(const AudioSessionConfiguration.speech());
      if (await activate()) return;
      AppLogger.w('[AppAudioSession] 앱을 내린 뒤 혼자 내는 소리로 못 바꿨어요');
    } catch (error) {
      AppLogger.w('[AppAudioSession] 앱을 내린 뒤 혼자 내는 소리로 못 바꿨어요: $error');
    }
    await useMixed();
  }

  /// 안드로이드에서 영상 소리가 다른 앱의 음악과 겹쳐 날지([mixed]) 음악을 멈출지.
  ///
  /// 정해 주지 않으면 안드로이드는 영상을 트는 순간 음악을 아주 멈춘다. 음악을
  /// 틀어 둔 채 쇼츠에 한 번 들렀다 나오면 음악이 다시 나오지 않았다(손님 눈 목록
  /// 30 '추2', 12-26 에뮬레이터). 쇼츠는 아이폰처럼 겹쳐 낸다. 클립 플레이어와
  /// 자막 편집기는 주인공 소리라 음악을 멈춘다.
  ///
  /// 플러그인은 마지막에 정한 값을 그 뒤의 영상에도 쓴다. 그래서 영상을 만드는
  /// 곳마다 적는다. 아이폰은 세션([mixed], NativePlayer.swift)으로 정한다.
  static VideoPlayerOptions? videoOptions({required bool mixed}) =>
      _isAndroid ? VideoPlayerOptions(mixWithOthers: mixed) : null;

  /// 짧은 미리 듣기(음성 만들기)가 소리 차례를 잡을지. 안드로이드에서 잡으면
  /// 몇 초 듣고 나서 음악이 다시 나오지 않는다.
  static bool get previewTakesTurn => !_isAndroid;

  static bool get _isIos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// 겹쳐 나는 소리를 내기 직전에 부른다. 클립 플레이어가 바꿔 놓은 세션도
  /// 여기서 되돌린다.
  ///
  /// iOS에서만 한다. Android는 플러그인마다 소리 차례를 따로 다뤄서 여기서
  /// 건드리면 재생 플레이어의 설정까지 바뀐다. [everyPlatform]은 전부터
  /// 플랫폼을 가리지 않고 세션을 맞추던 따라 말하기만 켠다.
  static Future<void> useMixed({bool everyPlatform = false}) async {
    if (!everyPlatform && !_isIos) return;
    try {
      await apply(mixed);
    } catch (error) {
      // 세션을 못 맞춰도 소리는 낸다.
      AppLogger.w('[AppAudioSession] 오디오 세션 설정 실패: $error');
    }
  }
}
