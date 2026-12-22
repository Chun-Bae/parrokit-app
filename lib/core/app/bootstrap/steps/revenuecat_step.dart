import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// `.env`에서 읽은 키를 쓸 수 있는 값으로 고른다. 없으면 null.
///
/// flutter_dotenv 6은 따옴표 안에 글자가 한 개 이상 있어야 따옴표를 벗긴다.
/// 그래서 `REVENUECAT_ANDROID_API_KEY=""`가 빈 값이 아니라 `""` 두 글자로
/// 읽혀, 안드로이드 출시판이 그 글자를 키로 RevenueCat을 켜고 모든 호출이
/// 잘못된 키로 실패했다(안드로이드 점검, 12-19 Play 점검에서 처음 봄).
/// 따옴표만 있는 값도 키가 없는 것으로 본다.
String? usableRevenueCatKey(String? raw) {
  final key = raw?.trim() ?? '';
  if (key.isEmpty || key == '""' || key == "''") return null;
  return key;
}

// RevenueCat을 초기화하고 로그인 상태를 동기화한다.
Future<void> initRevenueCat(UserProvider userProvider) async {
  try {
    AppLogger.i('[Bootstrap][RevenueCat] start');
    String? apiKey;
    if (kDebugMode) {
      apiKey = dotenv.env['REVENUECAT_TEST_API_KEY'];
    } else {
      apiKey = Platform.isAndroid
          ? dotenv.env['REVENUECAT_ANDROID_API_KEY']
          : dotenv.env['REVENUECAT_APPLE_API_KEY'];
    }

    apiKey = usableRevenueCatKey(apiKey);
    if (apiKey != null) {
      // 디버그 빌드에서는 SDK 로그를 debug까지 연다(5차 514).
      //
      // Paywall의 구매 복원·구매 흐름을 RevenueCatUI는 debug 레벨로만 적는다.
      // 기본(info)에서는 복원을 눌러도 로그 한 줄이 안 남아, 시뮬레이터에서
      // 눌린 건지 아닌지조차 알 수 없었다. 출시 빌드는 그대로 둔다.
      if (kDebugMode) {
        await Purchases.setLogLevel(LogLevel.debug);
      }
      await Purchases.configure(PurchasesConfiguration(apiKey));
      if (userProvider.isLoggedIn && userProvider.currentUser != null) {
        await Purchases.logIn(userProvider.currentUser!.id);
      }
      AppLogger.i('[Bootstrap][RevenueCat] success');
    } else {
      AppLogger.w('[Bootstrap][RevenueCat] api key missing');
    }
  } catch (e) {
    AppLogger.e('[Bootstrap][RevenueCat] failed', error: e);
  }
}
