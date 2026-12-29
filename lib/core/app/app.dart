import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/app/app_locale.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/forget_account.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/keyboard_away.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/core/shared/widgets/status_bar_top.dart';
import 'package:parrokit/core/shared/widgets/storage_transfer_overlay.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';

class App extends StatefulWidget {
  const App({super.key, required this.router});

  final GoRouter router;

  @override
  State<App> createState() => _AppState();
}

/// 앱을 한참 떠났다 돌아왔을 때 학습 기록·문장·단어를 서버에서 다시 받는다.
///
/// 폰과 태블릿을 같이 쓰면서 앱을 끄지 않는 사람은, 다른 기기에서 한 연습과 담은
/// 문장이 앱을 끄고 켤 때까지 안 보였다(손님 눈 목록 39 '바3', 12-26).
@visibleForTesting
Future<void> refreshStudyAfterAway(ProgressCloudSync progress) async {
  await progress.refresh();
  // 보이는 화면이 문장과 단어 목록을 서버에서 다시 읽는다.
  SentenceActivityStore.revision.value++;
  MyWordStore.revision.value++;
}

class _AppState extends State<App> with NewDayOnResume {
  /// 지금 쓰는 계정(로그인 전이면 손님). 켤 때 연습 알림은 bootstrap이 채운다.
  String? _account;

  late final AppLifecycleListener _resume;

  @override
  void initState() {
    super.initState();
    KeepScreenOn.start();
    // 로그인한 순간 망이 끊겨 서버 클립을 못 받았으면 돌아왔을 때 다시 받는다.
    // 이미 받았으면 아무것도 안 한다(안드로이드 점검 208번). 한참 떠나 있었으면
    // 다른 기기에서 쌓은 것도 받는다.
    _resume = AppLifecycleListener(
      onHide: () => _leftAt = newDayClock(),
      onResume: _onReturn,
    );
    // 앱을 보고 있는 동안 인터넷이 돌아온 때에도 받는다.
    ProgressCloudSync.instance.waiting.addListener(_pullMissedClips);
  }

  DateTime? _leftAt;

  void _onReturn() {
    final long = wasAwayLong(_leftAt);
    _leftAt = null;
    _pullClips(again: long);
    if (long) {
      AdService().renewLoadedAds();
      unawaited(refreshStudyAfterAway(ProgressCloudSync.instance));
    }
  }

  void _pullMissedClips() => _pullClips();

  void _pullClips({bool again = false}) {
    final user = context.read<UserProvider>();
    context.read<ClipProvider>().syncRemoteClipsOnLogin(
        user.isLoggedIn ? user.currentUser?.id : null,
        again: again);
  }

  @override
  void dispose() {
    ProgressCloudSync.instance.waiting.removeListener(_pullMissedClips);
    _resume.dispose();
    super.dispose();
  }

  /// 연습 알림은 며칠치만 깔아 두고 앱을 새로 켤 때만 다시 채웠다. 앱을 끄지 않고
  /// 쓰면 깔아 둔 것이 다 떨어져 알림이 그쳤다(안드로이드 점검 200번).
  @override
  void onNewDay(DateTime before) {
    final account = _account;
    if (account != null) unawaited(refreshPracticeReminder(account));
  }

  /// 알림은 떠나기 전 시간대의 시각으로 깔려 있다. 그대로 두면 서울에서 정한
  /// 아침 9시가 방콕에서 7시에 울린다(안드로이드 점검 204번).
  @override
  void onZoneMoved() => onNewDay(newDayClock());

  /// 쓰는 계정이 바뀌면 앞 계정의 것을 치운다. 한 폰을 가족이 같이 쓰면 앞사람
  /// 것이 뒷사람에게 보인다(손님 눈 목록 29 '두2', 12-26).
  void _syncAccount(String account) {
    final before = _account;
    _account = account;
    if (before == null || before == account) return;
    unawaited(context.read<ClipActivityProvider>().refreshRecents());
    if (before != guestAccountId) {
      forgetAccount(
        community: context.read<CommunityProvider>(),
        clips: context.read<ClipProvider>(),
        playback: context.read<ClipPlaybackHolder>(),
        background: context.read<BackgroundPlaybackProvider>(),
      );
    }
    unawaited(_changeNotifications(account));
  }

  /// 떠 있는 알림에는 앞 계정의 문장과 댓글이 적혀 있다. 치우고 다시 깐다.
  Future<void> _changeNotifications(String account) async {
    await LocalNotificationService.clearAll();
    await refreshPracticeReminder(account, accountChanged: true);
  }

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
      _syncAccount(uid ?? guestAccountId);
      // 이 공급자가 만들어져야 푸시 토큰을 계정에 적고, 로그아웃할 때 버린다.
      // 읽는 곳이 알림 화면(종)뿐이라, 종을 한 번도 안 누른 사람은 댓글 푸시를
      // 하나도 못 받았다(안드로이드 점검 195번).
      if (mounted) context.read<CommunityNotificationProvider>();
      // 이 공급자가 만들어져야 구독을 묻는다. 읽는 곳이 더보기·구독 화면뿐이라,
      // 더보기를 열기 전까지 구독자에게 쇼츠 광고가 나오고 서버에 둔 클립이
      // 보관함에서 빠졌다(안드로이드 점검 206번).
      if (mounted) context.read<SubscriptionProvider>();
    });

    // 한자 모양이 배우는 언어를 따라간다(han_shape.dart).
    return ValueListenableBuilder<String>(
        valueListenable: AppConfig.learningLanguage,
        builder: (context, language, _) => MaterialApp.router(
              // 안드로이드 최근 앱 목록에 뜨는 이름. 홈 화면 이름(아이폰 '패로킷')과 같게(12-20).
              title: '패로킷',
              scaffoldMessengerKey: scaffoldMessengerKey,
              theme: AppTheme.learning(
                  Brightness.light, learningLanguageFor(language).code),
              darkTheme: AppTheme.learning(
                  Brightness.dark, learningLanguageFor(language).code),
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
                  child: SecondTapGuard(
                      child: KeyboardAway(child: StatusBarTop(child: content))),
                );
              },
            ));
  }
}

/// 앱 전체에 내려보낼 화면 정보. 음수 키보드 높이를 0으로 거르고, 글자
/// 배율을 고른 크기(기기 값이면 한계 안)로 맞춘다.
MediaQueryData appMediaData(MediaQueryData media, AppTextSize size) =>
    media.copyWith(
      viewInsets: nonNegativeInsets(media.viewInsets),
      textScaler: appTextScaler(size, media.textScaler),
    );
