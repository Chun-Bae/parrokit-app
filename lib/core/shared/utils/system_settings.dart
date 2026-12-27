import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 안드로이드 `MainActivity`가 받는 채널. 휴대폰 설정 화면들을 연다.
const systemSettingsChannel = MethodChannel('parrokit/system_settings');

/// 휴대폰 설정의 이 앱 알림 화면을 연다. 열었으면 true.
///
/// 아이폰은 `app-settings:` 주소로 연다. 안드로이드엔 그런 주소가 없어
/// '휴대폰 설정 열기'가 아무것도 못 열고 안내 글만 띄웠다(안드로이드 점검
/// 99번, 12-21). 안드로이드는 `MainActivity`의 채널로
/// `Settings.ACTION_APP_NOTIFICATION_SETTINGS`를 연다.
Future<bool> openAppNotificationSettings({
  bool? android,
  MethodChannel channel = systemSettingsChannel,
  Future<bool> Function(Uri uri)? launch,
}) async {
  if (android ?? defaultTargetPlatform == TargetPlatform.android) {
    try {
      return await channel.invokeMethod<bool>('openNotificationSettings') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
  return (launch ?? launchUrl)(Uri.parse('app-settings:'));
}

/// 휴대폰 설정의 이 앱 화면을 연다(권한을 켜고 끄는 곳). 열었으면 true.
///
/// 마이크를 허락하지 않은 사람은 따라 말하기에서 '권한을 확인하라'는 글만 보고
/// 설정을 스스로 찾아가야 했다(손님 눈 목록 7 '소', 12-24). 아이폰은
/// `app-settings:` 주소가 이 화면이고, 안드로이드는 `MainActivity`의 채널로
/// `Settings.ACTION_APPLICATION_DETAILS_SETTINGS`를 연다.
Future<bool> openAppSystemSettings({
  bool? android,
  MethodChannel channel = systemSettingsChannel,
  Future<bool> Function(Uri uri)? launch,
}) async {
  if (android ?? defaultTargetPlatform == TargetPlatform.android) {
    try {
      return await channel.invokeMethod<bool>('openAppSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
  try {
    return await (launch ?? launchUrl)(Uri.parse('app-settings:'));
  } catch (_) {
    return false;
  }
}

/// 읽어 주는 음성을 받는 화면을 열 수 있는 폰인지. 아이폰에는 그 화면으로 바로
/// 가는 길이 없다(영어·일본어·중국어 음성은 처음부터 들어 있다).
bool get canOpenVoiceDownload =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// 읽어 주는 음성을 받는 화면을 연다. 열었으면 true.
///
/// 삼성 폰의 기본 음성처럼 일본어·중국어를 따로 받아야 하는 폰에서, 전에는 '기기
/// 설정에서 받을 수 있어요'라는 글뿐이라 그 설정을 스스로 찾아야 했다(손님 눈 목록
/// 43 '터3', 12-27).
Future<bool> openVoiceDownload({
  MethodChannel channel = systemSettingsChannel,
}) async {
  try {
    return await channel.invokeMethod<bool>('openVoiceDownload') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
