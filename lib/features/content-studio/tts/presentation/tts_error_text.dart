import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';

/// 음성 만들기가 실패했을 때 화면에 띄울 말(5차 311).
///
/// 전에는 예외 글을 그대로 담아서 '미리 듣기' 아래에
/// `[firebase_functions/failed-precondition] 보유하신 패롯이 부족합니다.`처럼
/// 대괄호가 붙은 글이 그대로 떴다. 예외는 로그에만 남긴다.
String ttsErrorText(Object error) {
  // 만들어진 음성을 폰에 못 적은 것. 같은 청 번호로 다시 부르므로 비우고 다시
  // 눌러도 또 깎이지 않는다('마3', 12-26).
  if (isDiskFullError(error)) return diskFullMessage;
  if (looksOffline(error)) {
    return offlineMessage;
  }
  final message = _serverMessage(error);
  if (message.contains('패롯') && message.contains('부족')) {
    return '패롯이 모자라요. 더 채우고 다시 해 주세요.';
  }
  if (looksPermissionDenied(error)) {
    return permissionDeniedMessage;
  }
  // 서버가 'aborted'로 답한 것은 만들지 못해 깎은 패롯을 돌려준 뒤다(generateTts).
  // 전에는 말이 없어서 패롯만 날린 줄 알았다(손님 눈 목록 37 '메2', 12-26).
  // 답을 못 받은 것(시간 초과 등)은 돌려받았는지 모르니 말하지 않는다.
  if (error.toString().startsWith('[firebase_functions/aborted]')) {
    return '음성을 만들지 못했어요. 쓴 패롯은 돌려받았어요. 잠시 뒤 다시 해 주세요.';
  }
  return '음성을 만들지 못했어요. 잠시 뒤 다시 해 주세요.';
}

/// `[firebase_functions/코드] 사람 말` 꼴에서 뒤쪽만 꺼낸다.
String _serverMessage(Object error) {
  final text = error.toString();
  final close = text.indexOf('] ');
  if (text.startsWith('[') && close > 0) {
    return text.substring(close + 2).trim();
  }
  return text.replaceFirst('Exception: ', '').trim();
}

/// 목소리 목록을 못 받았을 때. 엔진별 시트 둘이 같은 말을 쓴다(5차 444).
const String voiceListLoadFailedMessage = '목소리 목록을 불러오지 못했어요.';
