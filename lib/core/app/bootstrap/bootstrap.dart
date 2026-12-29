// lib/core/bootstrap/bootstrap.dart
//
// [역할]
// 앱 초기화 부트스트랩 오케스트레이션.
//
// [레이어]
// Core Layer
// ============================================================================

import 'dart:async';
import 'package:parrokit/core/infrastructure/services/work_files.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:flutter/material.dart';
import 'package:parrokit/core/app/app.dart';
import 'package:parrokit/core/app/bootstrap/bootstrap_dependencies.dart';
import 'package:parrokit/core/state/di/providers.dart';
import 'package:parrokit/core/state/provider/iap_provider.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/data/local/prefs/intro_prefs.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/bootstrap/bootstrap_steps.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';

// 앱 시작 초기화 순서를 오케스트레이션한다.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppLogger.i('[Bootstrap][Start] app initialization');

  await initAppConfig();

  final themeProvider = await createThemeProvider();
  var appShown = false;
  unawaited(showOfflineUntilApp(themeProvider, appShown: () => appShown));

  await initFirebase();
  FirebaseMessagingService.registerBackgroundHandler();
  initCrashlytics();
  await initEnv();
  await initKakao();
  await initAudio();

  final userProvider = await createUserProvider();

  final seenIntro = await IntroPrefs.hasSeen();
  final router =
      buildAppRouter(seenIntro: seenIntro, userProvider: userProvider);

  // 연습 알림은 며칠치를 미리 예약해 두므로, 앱을 열 때마다 다시 채운다.
  // 알림이 꺼져 있으면 아무것도 하지 않는다. 화면을 막지 않게 기다리지 않는다.
  unawaited(refreshPracticeReminder(userProvider.currentUser?.id ?? guestAccountId));

  // 광고 SDK는 여기서 켜지 않는다. 첫 광고를 부를 때 AdService가 켠다(점검 215번).

  // 구매 정보는 오래 기다리지 않는다. 적어 둔 것이 있으면 바로 오고, 없으면
  // (처음 켠 때) 스토어 서버까지 다녀와서 느린 망에서 첫 화면이 늦는다. 늦게 오면
  // IapProvider가 알려 광고·구독 화면이 따라 바뀐다.
  final iapProvider = IapProvider();
  await initRevenueCat(userProvider)
      .then((_) => iapProvider.init())
      .timeout(const Duration(seconds: 1), onTimeout: () {});
  final adProvider = createAdProvider(iapProvider: iapProvider);

  appShown = true;
  runApp(
    MultiProvider(
      providers: buildProviders(
        themeProvider: themeProvider,
        iapProvider: iapProvider,
        adProvider: adProvider,
        userProvider: userProvider,
      ),
      child: App(router: router),
    ),
  );

  // 커뮤니티 푸시를 눌러서 들어오는 길도 듣는다(5차 379). 서버가 보내는
  // routePath로 옮긴다.
  unawaited(FirebaseMessagingService().listenForNotificationTaps());

  // 로그아웃한 채 켰으면 떠난 계정의 푸시가 오지 않게 한다(안드로이드 점검 198번).
  if (!userProvider.isLoggedIn) {
    unawaited(FirebaseMessagingService().releaseLeftoverToken());
  }

  // 알림을 눌러서 열렸으면 그 화면으로 옮긴다(5차 378). 화면이 올라온 뒤에
  // 해야 해서 기다리지 않고 띄운다.
  unawaited(LocalNotificationService.handleLaunchByNotification());

  unawaited(sweepPickerCopies());

  AppLogger.i('[Bootstrap][Done] app started');
}
