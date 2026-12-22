// 백그라운드 재생 설정(안드로이드 점검 165, 12-22).
//
// 알림 단추를 받는 수신기를 매니페스트에 넣으면서, 재생을 끝낸 뒤에도 이어폰
// 단추가 앱을 화면 없이 깨울 수 있게 됐다. 이 앱은 끝난 클립을 이어 틀 길이
// 없으므로 '단추로 이어 듣기'를 꺼 둔다. 나머지는 점검에서 맞춘 값이다.
//
// 실행: flutter test test/core/shared/utils/bg_audio_config_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';

void main() {
  test('재생을 끝낸 뒤 이어폰 단추로 앱을 깨워 이어 듣지 않는다', () {
    expect(bgAudioServiceConfig.androidResumeOnClick, isFalse);
  });

  test('알림 채널·아이콘은 점검에서 맞춘 값 그대로다', () {
    expect(bgAudioServiceConfig.androidNotificationChannelId, 'parrokit.audio');
    expect(bgAudioServiceConfig.androidNotificationChannelName, '재생');
    expect(bgAudioServiceConfig.androidNotificationIcon,
        'drawable/ic_stat_parrokit');
    expect(bgAudioServiceConfig.androidNotificationOngoing, isTrue);
    expect(bgAudioServiceConfig.androidStopForegroundOnPause, isTrue);
  });
}
