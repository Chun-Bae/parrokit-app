import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_tab_names.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';
import 'package:parrokit/features/content-studio/tts/presentation/screens/tts_screen.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/core/shared/widgets/hide_while_typing.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_screen.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'chatbot_action_apply.dart';
import 'studio_hub_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/store_paywall.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/dashboard_studio_switch_fab.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_fab.dart';
import 'content_studio_app_bar.dart';
import 'widgets/content_studio_exit_confirm_sheet.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// 옵션 줄의 셋째 단추. '새 클립'과 '음성 만들기' 사이를 옆으로 밀어 넘기는 것을
/// 끄고 켠다.
const String studioSwipeOffLabel = '밀어서 넘기기 끄기';
const String studioSwipeOnLabel = '밀어서 넘기기 켜기';

class ContentStudioHubScreen extends StatefulWidget {
  const ContentStudioHubScreen({
    super.key,
    this.initialIndex = 0,
    this.chatBot,
    this.onTopup,
  });

  /// 테스트가 끼우는 챗봇. 없으면 앱이 켜져 있는 동안 이어 쓰는 것이다.
  final ChatBotProvider? chatBot;

  /// 패롯 충전 화면을 여는 방법. 테스트에서 바꿔 끼운다.
  final Future<void> Function(BuildContext context)? onTopup;

  final int initialIndex;

  /// 탭 자리. 숫자를 직접 적지 말고 이 이름을 쓴다(정리 잡 반복 233).
  ///
  /// 보관함은 탭 순서를 바꾼 뒤 숫자로 적어 둔 자리 하나가 엉뚱한 탭을 열었다
  /// (단어 추가 → 클립 탭, 사용자 제보 2026-12-02). 허브도 숫자가 라우터·첫 화면·
  /// 보관함 + 시트·챗봇에 흩어져 있어 같은 일이 날 수 있다. 순서는 아래
  /// PageView의 자식 차례와 같아야 한다(테스트가 본다).
  static const int clipTab = studioClipTab;
  static const int voiceTab = studioVoiceTab;
  static const int videoTab = studioVideoTab;

  @override
  State<ContentStudioHubScreen> createState() => _ContentStudioHubScreenState();
}

/// 영상 만들기를 숨겼을 때 알릴 말(5차 384).
const String videoStudioRestingMessage = '영상 만들기는 지금 쉬고 있어요.';

/// 들어온 탭 번호를 지금 열 수 있는 탭으로 맞춘다.
///
/// 영상 만들기를 숨기면 2번 탭이 없다. 전에는 말없이 음성 만들기로 밀어
/// 넣어서, '영상 만들기' 길로 들어온 사람은 왜 다른 화면인지 몰랐다.
({int index, bool moved}) studioInitialTab(
  int requested, {
  bool videoEnabled = kVideoStudioEnabled,
}) {
  final last = videoEnabled
      ? ContentStudioHubScreen.videoTab
      : ContentStudioHubScreen.voiceTab;
  final index = requested.clamp(0, last);
  return (index: index, moved: index != requested);
}

class _ContentStudioHubScreenState extends State<ContentStudioHubScreen> {
  late final PageController _pageController;

  /// 마지막 탭 번호. 영상 만들기를 숨기면 TTS(1)가 끝이다.
  static int get _lastIndex => kVideoStudioEnabled
      ? ContentStudioHubScreen.videoTab
      : ContentStudioHubScreen.voiceTab;

  late int _selectedIndex;
  bool _isAppBarExpanded = false;
  bool _isChatBotVisible = true;
  bool _isSwipeEnabled = true;

  /// 챗봇 단추를 숨겼는지, 옆으로 밀어 넘기기를 껐는지는 기기에 적어 둔다.
  /// 전에는 화면을 나가면 잊어서 올 때마다 다시 눌러야 했다(12-28).
  static const _chatBotHiddenKey = 'studio_chatbot_hidden';
  static const _swipeOffKey = 'studio_swipe_off';

  Future<void> _loadOptions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getBool(_chatBotHiddenKey) ?? false;
      final swipeOff = prefs.getBool(_swipeOffKey) ?? false;
      if (!mounted || (!hidden && !swipeOff)) return;
      setState(() {
        _isChatBotVisible = !hidden;
        _isSwipeEnabled = !swipeOff;
      });
    } catch (_) {
      // 못 읽으면 처음 값(챗봇 보임, 밀어서 넘기기 켬)으로 둔다.
    }
  }

  Future<void> _saveOption(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // 못 적어도 이번에는 고른 대로 된다.
    }
  }

  /// 아래 바꾸기 줄로 페이지를 넘기는 중인지. 넘어가는 사이 본문을 누르면
  /// 넘김이 멈춰 옛 페이지로 돌아가는데, 제목·바꾸기 줄은 새 쪽에 남아
  /// '새 클립' 아래 음성 만들기 화면이 굳었다(아이폰 시뮬레이터, 안드로이드
  /// 점검 180 — 보관함 탭 179와 같은 것). 넘어가는 동안만 본문 누름을 막는다.
  bool _pageSwitching = false;

  @override
  void initState() {
    super.initState();
    final start = studioInitialTab(widget.initialIndex);
    _selectedIndex = start.index;
    _pageController = PageController(initialPage: _selectedIndex);
    unawaited(_loadOptions());
    if (start.moved) {
      // 영상 만들기 길로 들어왔는데 지금은 없다. 까닭을 알린다(5차 384).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showToast(videoStudioRestingMessage);
      });
    }
  }

  @override
  void didUpdateWidget(covariant ContentStudioHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIndex = widget.initialIndex.clamp(0, _lastIndex);
    if (nextIndex == _selectedIndex) return;
    _selectedIndex = nextIndex;
    _pageController.jumpToPage(nextIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _setPage(int index) {
    index = index.clamp(0, _lastIndex);
    if (_selectedIndex == index) return;
    setState(() {
      _selectedIndex = index;
      _pageSwitching = true;
    });
    _pageController
        .animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    )
        .whenComplete(() {
      if (mounted) setState(() => _pageSwitching = false);
    });
  }

  Future<void> _handleBack(StudioHubProvider hub) async {
    final router = GoRouter.of(context);
    // 자막을 만드는 중이면 탭이 진행 창을 다시 보여 주고, 나가지 않는다.
    if (await hub.handleBack()) return;
    if (!mounted) return;
    if (!hub.hasUnsavedWork) {
      _leave(router);
      return;
    }
    final shouldExit = await showContentStudioExitConfirmSheet(context);
    if (shouldExit != true) return;
    hub.discardWork();
    _leave(router);
  }

  /// 콘텐츠 제작을 나간다. 들어온 화면이 쌓여 있으면 그리로 돌아가고(보관함의 +
  /// 로 들어왔으면 보관함), 없으면 홈으로 간다. 예전엔 늘 홈으로 갔다(5차).
  void _leave(GoRouter router) {
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(AppRoutes.dashboardPath);
    }
  }

  /// 챗봇이 보낸 글을 음성 만들기에 넣는다. 적던 글을 덮었으면 되돌릴 수 있다.
  void _useChatbotVoice(TtsProvider tts, Map<String, dynamic>? data) {
    final replaced = applyChatbotVoiceAction(tts, data);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (replaced == null || messenger == null) return;
    showUndoToast(
      messenger,
      '적어 둔 글을 바꿨어요.',
      onUndo: () async {
        if (mounted) applyChatbotVoiceAction(tts, {'text': replaced});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final userProvider = context.watch<UserProvider>();
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? context.tokens.surface : theme.colorScheme.surface;
    final appBarTitle = switch (_selectedIndex) {
      // 같은 화면을 /clips/create로 바로 열면 제목이 '새 클립'이다. 허브
      // 탭으로 열었을 때만 '편집'이라 새로 만드는 화면인데 고치러 온 것처럼
      // 보였다(5차). 두 길의 이름을 '새 클립'으로 맞춘다.
      ContentStudioHubScreen.clipTab => studioClipTabName,
      // 들어온 입구와 같은 말로 둔다(보관함 +, 스튜디오 아래 칸. 5차).
      ContentStudioHubScreen.voiceTab => studioVoiceTabName,
      _ => studioVideoTabName,
    };
    // 영상 만들기를 숨기면 챗봇이 영상 탭을 열려고 해도 열 곳이 없다.
    void openFromChatbot(int tabIndex) {
      if (tabIndex == ContentStudioHubScreen.videoTab && !kVideoStudioEnabled) {
        showToast(videoStudioRestingMessage);
        return;
      }
      _setPage(tabIndex);
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => StudioHubProvider()),
        ChangeNotifierProvider(
          create: (context) =>
              TtsProvider(userProvider: context.read<UserProvider>()),
        ),
        ChangeNotifierProvider(
          create: (context) =>
              VideoProvider(userProvider: context.read<UserProvider>()),
        ),
        ChangeNotifierProvider.value(
          value: widget.chatBot ??
              ChatBotProvider.keptFor(userProvider.currentUser?.id),
        ),
      ],
      child: Builder(
        builder: (context) {
          final hubProvider = context.watch<StudioHubProvider>();
          if (hubProvider.requestedTabIndex != null) {
            final idx = hubProvider.requestedTabIndex!;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                hubProvider.clearRequestedTabIndex();
                _setPage(idx);
              }
            });
          }

          return Scaffold(
            backgroundColor: bg,
            appBar: ContentStudioAppBar(
              title: appBarTitle,
              coins: userProvider.coins,
              onBack: () => _handleBack(hubProvider),
              backgroundColor: bg,
              onToggleExpand: () {
                setState(() {
                  _isAppBarExpanded = !_isAppBarExpanded;
                });
              },
              isExpanded: _isAppBarExpanded,
            ),
            body: PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) return;
                // 위에 편 옵션(챗봇 숨기기·충전·설정)은 폰의 뒤로로 먼저 접는다.
                // 전에는 옵션만 닫으려던 사람이 스튜디오 밖으로 나갔다
                // (안드로이드 점검, 12-26).
                if (_isAppBarExpanded) {
                  setState(() => _isAppBarExpanded = false);
                  return;
                }
                _handleBack(hubProvider);
              },
              child: SafeArea(
                top: false,
                child: Stack(
                  children: [
                    IgnorePointer(
                      ignoring: _pageSwitching,
                      child: PageView(
                        controller: _pageController,
                        physics: _isSwipeEnabled
                            ? const BouncingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        onPageChanged: (index) {
                          if (_selectedIndex == index) return;
                          setState(() => _selectedIndex = index);
                        },
                        children: [
                          _StudioPageSlot(
                            child: CaptioningScreen(
                              showAppBar: false,
                              onClose: (_) async =>
                                  _leave(GoRouter.of(context)),
                            ),
                          ),
                          _StudioPageSlot(child: TtsScreen()),
                          if (kVideoStudioEnabled)
                            _StudioPageSlot(child: VideoScreen()),
                        ],
                      ),
                    ),
                    Positioned(
                      // 양옆에 틈을 두고, 바꾸개는 남는 자리만큼만 차지한다.
                      // 그래야 좁은 폰에서 옆의 챗봇 단추가 화면 안에 남는다.
                      left: 12,
                      right: 12,
                      bottom: 24,
                      child: HideWhileTyping(
                          child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: DashboardStudioSwitchFab(
                              selectedIndex: _selectedIndex,
                              onSelectedIndexChanged: _setPage,
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOutCubic,
                            alignment: Alignment.centerLeft,
                            child: _isChatBotVisible
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(width: 8),
                                      ChatBotFab(
                                        onTriggerAction:
                                            (tabIndex, actionData) {
                                          if (tabIndex ==
                                              ContentStudioHubScreen.voiceTab) {
                                            _useChatbotVoice(
                                                context.read<TtsProvider>(),
                                                actionData);
                                          } else if (tabIndex ==
                                              ContentStudioHubScreen.videoTab) {
                                            applyChatbotVideoAction(
                                                context.read<VideoProvider>(),
                                                actionData);
                                          }
                                          openFromChatbot(tabIndex);
                                        },
                                      ),
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      )),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ClipRect(
                        child: AnimatedAlign(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOutCubic,
                          alignment: Alignment.bottomCenter,
                          heightFactor: _isAppBarExpanded ? 1.0 : 0.0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: bg,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black
                                      .withValues(alpha: isDark ? 0.3 : 0.05),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Wrap(
                                alignment: WrapAlignment.start,
                                children: [
                                  SizedBox(
                                    width:
                                        MediaQuery.of(context).size.width / 3,
                                    child: _AppBarOptionItem(
                                      icon: _isChatBotVisible
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      label: _isChatBotVisible
                                          ? 'AI 챗봇 숨기기'
                                          : 'AI 챗봇 켜기',
                                      iconColor: _isChatBotVisible
                                          ? theme.colorScheme.onSurfaceVariant
                                          : theme.colorScheme.primary,
                                      onTap: () {
                                        setState(() {
                                          _isChatBotVisible =
                                              !_isChatBotVisible;
                                        });
                                        unawaited(_saveOption(_chatBotHiddenKey,
                                            !_isChatBotVisible));
                                      },
                                    ),
                                  ),
                                  SizedBox(
                                    width:
                                        MediaQuery.of(context).size.width / 3,
                                    child: _AppBarOptionItem(
                                      icon: Icons.storefront_rounded,
                                      label: '패롯 충전',
                                      iconColor: context.tokens.warning,
                                      // 전에는 만들기 화면을 더보기 탭으로 바꿔
                                      // 끼웠다. 거기서 '충전'을 한 번 더 눌러야
                                      // 했고, 만들던 화면은 사라져 다시 찾아와야
                                      // 했다. 패롯이 모자랄 때 뜨는 창처럼 여기서
                                      // 바로 충전 화면을 띄운다(12-28).
                                      onTap: () => (widget.onTopup ??
                                          showParrotStorePaywall)(context),
                                    ),
                                  ),
                                  SizedBox(
                                    width:
                                        MediaQuery.of(context).size.width / 3,
                                    // 여기는 '스튜디오 설정'이었고, 누르면 스위치
                                    // 하나('화면 슬라이딩 이동 켜기')뿐인 창이
                                    // 열렸다. 그 스위치를 여기서 바로 켜고
                                    // 끈다(12-28).
                                    child: _AppBarOptionItem(
                                      icon: Icons.swipe_rounded,
                                      label: _isSwipeEnabled
                                          ? studioSwipeOffLabel
                                          : studioSwipeOnLabel,
                                      iconColor: _isSwipeEnabled
                                          ? theme.colorScheme.onSurfaceVariant
                                          : theme.colorScheme.primary,
                                      onTap: () {
                                        setState(() {
                                          _isSwipeEnabled = !_isSwipeEnabled;
                                        });
                                        unawaited(_saveOption(
                                            _swipeOffKey, !_isSwipeEnabled));
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StudioPageSlot extends StatefulWidget {
  const _StudioPageSlot({required this.child});

  final Widget child;

  @override
  State<_StudioPageSlot> createState() => _StudioPageSlotState();
}

class _StudioPageSlotState extends State<_StudioPageSlot>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _AppBarOptionItem extends StatelessWidget {
  const _AppBarOptionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 28, color: iconColor),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: context.texts.bodySmall,
                ),
              ],
            ),
          ),
        ));
  }
}
