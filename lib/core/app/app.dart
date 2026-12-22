import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/app/app_locale.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/storage_transfer_overlay.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';

class App extends StatefulWidget {
  const App({super.key, required this.router});

  final GoRouter router;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final userProvider = context.watch<UserProvider>();
    final clipProvider = context.read<ClipProvider>();

    final uid = userProvider.isLoggedIn ? userProvider.currentUser?.id : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      clipProvider.syncRemoteClipsOnLogin(uid);
      // 익힌 기록도 서버와 맞춘다(2026-12-02). 같은 계정이면 아무것도 안 한다.
      unawaited(ProgressCloudSync.instance.attach(uid));
    });

    return MaterialApp.router(
      // 안드로이드 최근 앱 목록에 뜨는 이름. 홈 화면 이름(아이폰 '패로킷')과 같게(12-20).
      title: '패로킷',
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: theme.themeMode,
      routerConfig: widget.router,
      debugShowCheckedModeBanner: false,
      // 앱 글과 Material 글을 한국어로(안드로이드 점검 26번 — app_locale.dart).
      locale: appLocale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) {
        final content = Stack(
          children: [
            Positioned.fill(child: child ?? const SizedBox.shrink()),
            const StorageTransferOverlay(),
          ],
        );
        // 아이패드에서 화면 키보드를 켰다 끄면 키보드 높이가 음수로 올 때가
        // 있다(시뮬레이터에서 -9732가 왔다, 2026-12-09). 그 값을 그대로
        // 아래 여백으로 쓰는 시트가 여백은 음수일 수 없다는 검사에 걸려
        // 화면 전체가 오류 화면이 됐다. 음수는 0으로 본다.
        //
        // 글자 크기는 더보기에서 고른 것을 쓰고, 기기 값을 따를 때도 1.3배를
        // 넘지 않게 묶는다(2026-12-09).
        return MediaQuery(
          data: appMediaData(MediaQuery.of(context), theme.textSize),
          child: content,
        );
      },
    );
  }
}

/// 앱 전체에 내려보낼 화면 정보. 음수 키보드 높이를 0으로 거르고, 글자
/// 배율을 고른 크기(기기 값이면 한계 안)로 맞춘다.
MediaQueryData appMediaData(MediaQueryData media, AppTextSize size) =>
    media.copyWith(
      viewInsets: nonNegativeInsets(media.viewInsets),
      textScaler: appTextScaler(size, media.textScaler),
    );
