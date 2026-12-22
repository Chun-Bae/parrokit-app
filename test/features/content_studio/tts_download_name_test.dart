// 내려받는 음성 파일 이름(안드로이드 점검 51번, 12-21).
//
// 구글은 mp3, ElevenLabs·Gemini는 wav를 만든다. 전에는 늘 .mp3를 붙여 wav가
// mp3 이름으로 나갔다. 이제 만든 파일의 확장자를 따른다.
//
// 실행: flutter test test/features/content_studio/tts_download_name_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_file_name.dart';

void main() {
  final at = DateTime(2026, 1, 5, 3, 7, 9);

  test('만든 파일의 확장자를 그대로 붙인다', () {
    expect(ttsDownloadName('/cache/tts/abc.mp3', at),
        'Parrokit_음성_20260105_030709.mp3');
    expect(ttsDownloadName('/cache/tts/abc.wav', at),
        'Parrokit_음성_20260105_030709.wav');
  });

  test('확장자가 없으면 mp3로 둔다(폴더 이름의 점은 보지 않는다)', () {
    expect(ttsDownloadName('/cache/v1.2/abc', at),
        'Parrokit_음성_20260105_030709.mp3');
  });
}
