import 'package:parrokit/core/shared/utils/file_time_stamp.dart';

/// 내려받는 음성 파일 이름(5차 411).
///
/// 전에는 작은따옴표 문자열 안에서 `\$`를 escape 해서,
/// 파일이 `Parrokit_TTS_${DateTime.now().millisecondsSinceEpoch}`라는
/// 글자 그대로 저장됐다. 날짜가 들어가지 않아 여러 번 내려받으면 어느 것이
/// 어느 것인지도 알 수 없었다.
String ttsFileName(DateTime now) => 'Parrokit_음성_${fileTimeStamp(now)}';

/// 내려받을 파일 이름(확장자까지). 만든 파일의 확장자를 따른다 — 구글은
/// mp3, ElevenLabs·Gemini는 wav다. 전에는 늘 .mp3를 붙여 wav가 mp3 이름으로
/// 나갔다(안드로이드 점검 51번, 12-21).
String ttsDownloadName(String generatedPath, DateTime now) {
  final dot = generatedPath.lastIndexOf('.');
  final slash = generatedPath.lastIndexOf('/');
  final ext = dot > slash ? generatedPath.substring(dot) : '.mp3';
  return '${ttsFileName(now)}$ext';
}
