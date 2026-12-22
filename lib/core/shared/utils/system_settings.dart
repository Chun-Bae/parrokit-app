import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 안드로이드 `MainActivity`가 받는 채널. 앱 알림 설정 화면을 연다.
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
  if (android ?? Platform.isAndroid) {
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
