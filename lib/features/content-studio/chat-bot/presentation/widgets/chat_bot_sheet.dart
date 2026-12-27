import 'package:parrokit/features/community/shared/presentation/widgets/community_report_actions.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import '../chat_bot_provider.dart';
import '../chat_bot_text.dart';
import 'gradient_helper.dart';
import 'chat_bubble.dart';
import 'typing_indicator.dart';
import 'model_selector_sheet.dart';
import 'routing_bottom_sheet.dart';
import 'video_prompt_recommendation_sheet.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';

Future<void> showChatBotSheet(
  BuildContext context, {
  void Function(int tabIndex, Map<String, dynamic>? actionData)?
      onTriggerAction,
  String? initialMessage,
  ChatBotProvider? provider,
}) async {
  // 제작 화면 밖에서는 위에 없으니 받은 것을 쓴다.
  final chatBotProvider =
      provider ?? Provider.of<ChatBotProvider>(context, listen: false);
  final mediaQuery = MediaQuery.of(context);
  final statusBarHeight = mediaQuery.padding.top;

  await showAppSheet(
    context: context,
    // 스튜디오는 아래 탭 바가 없는 화면으로 셈해져, 이 시트가 셸 안쪽
    // Navigator에 떴다. 그 상태에서는 기기에서 시트가 통째로 터치를 받지
    // 못했다(모델 칩·닫기 단추·입력칸 모두, 5차 429~431). 맨 위 Navigator에
    // 띄워 둔다.
    rootNavigator: true,
    builder: (context) {
      return ChangeNotifierProvider.value(
        value: chatBotProvider,
        child: _ChatBotSheet(
          initialMessage: initialMessage,
          onTriggerAction: onTriggerAction,
          statusBarHeight: statusBarHeight,
        ),
      );
    },
  );
}

class _ChatBotSheet extends StatefulWidget {
  const _ChatBotSheet({
    this.initialMessage,
    this.onTriggerAction,
    required this.statusBarHeight,
  });

  final String? initialMessage;
  final void Function(int tabIndex, Map<String, dynamic>? actionData)?
      onTriggerAction;
  final double statusBarHeight;

  @override
  State<_ChatBotSheet> createState() => _ChatBotSheetState();
}

class _ChatBotSheetState extends State<_ChatBotSheet> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;

  /// 말풍선에서 알릴 말(복사했어요 등). 시트 안에 적는다(5차 371).
  ///
  /// 전에는 토스트로 띄웠는데 도우미는 바텀시트라 시트가 아래를 덮어
  /// 보이지 않았다(368~370에서 다른 시트로 확인).
  String? _notice;

  void _showNotice(String message) {
    if (!mounted) return;
    setState(() => _notice = message);
  }

  late final ChatBotProvider _provider = context.read<ChatBotProvider>();

  @override
  void initState() {
    super.initState();
    _textController.text = _provider.draft;
    _hasText = _provider.draft.isNotEmpty;
    _textController.addListener(_onTextChanged);
    _provider.fetchDailyUsage();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initialMessage = widget.initialMessage?.trim();
      if (!mounted || initialMessage == null || initialMessage.isEmpty) {
        return;
      }
      // 앞 물음의 답을 기다리는 중이면 보내지지 않는다. 적는 칸에 둔다.
      if (_provider.isTyping) {
        _textController.text = initialMessage;
        return;
      }
      _provider.sendMessage(initialMessage);
    });
  }

  void _onTextChanged() {
    _provider.draft = _textController.text;
    final hasText = _textController.text.isNotEmpty;
    if (hasText != _hasText) {
      setState(() {
        _hasText = hasText;
      });
    }
  }

  @override
  void dispose() {
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// 지금 보내도 되는지. 다 쓴 뒤 날이 바뀌었을 수 있어 그때만 한 번 물어본다.
  /// 서버가 대답하지 않으면 보내 보고 서버의 말을 따른다.
  Future<bool> _mayAsk() async {
    if (_provider.isTyping) return false;
    if (!_provider.usedUp) return true;
    final answered = await _provider.fetchDailyUsage();
    if (!mounted || _provider.isTyping) return false;
    return !answered || !_provider.usedUp;
  }

  Future<void> _handleSend() async {
    // 답을 기다리는 동안이나 오늘 횟수를 다 쓴 뒤에는 적어 둔 말을 그대로 둔다.
    // 전에는 다 쓴 뒤에도 보내져, 길게 적은 물음이 칸에서 사라졌다.
    if (_textController.text.trim().isEmpty || !await _mayAsk()) return;
    final text = _textController.text;
    if (text.trim().isEmpty) return;
    _provider.sendMessage(text);
    _textController.clear();
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg =
        isDark ? context.tokens.surfaceContainer : context.tokens.surface;
    final dividerColor = context.tokens.divider;
    final provider = context.watch<ChatBotProvider>();

    if (provider.hasPendingRouting) {
      AppLogger.d('[Chatbot][UI] Detected hasPendingRouting=true in build');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && provider.hasPendingRouting) {
          AppLogger.d('[Chatbot][UI] Triggering showRoutingBottomSheet...');
          provider.consumePendingRouting();
          showRoutingBottomSheet(context, provider);
        } else {
          AppLogger.d(
              '[Chatbot][UI] Routing pop skipped. mounted=$mounted, hasPendingRouting=${provider.hasPendingRouting}');
        }
      });
    }

    if (provider.pendingVideoRecommendations != null) {
      final recommendations = provider.pendingVideoRecommendations!;
      AppLogger.d(
          '[Chatbot][UI] Detected pendingVideoRecommendations in build');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && provider.pendingVideoRecommendations != null) {
          AppLogger.d(
              '[Chatbot][UI] Triggering showVideoPromptRecommendationSheet...');
          provider.consumeVideoRecommendations();
          showVideoPromptRecommendationSheet(
            context,
            recommendations: recommendations,
            onTriggerAction: widget.onTriggerAction,
          );
        }
      });
    }

    final usage = assistUsageLabel(
      used: provider.usedChatsToday,
      limit: provider.usageKnown ? provider.dailyChatLimit : null,
    );
    final canSend = _hasText && !provider.isTyping && !provider.usedUp;

    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final keyboardHeight = mediaQuery.viewInsets.bottom;
    final statusBarHeight = widget.statusBarHeight;

    final wantedHeight = screenHeight * 0.88;

    // 전에는 이 시트가 **화면 높이**로 자기 키를 정했다. 시트가 뜨는 자리는
    // 화면 전체가 아니라 그보다 작을 수 있어서(셸이 아래에 줄을 하나 깔면
    // 그만큼 줄어든다), 시트 윗부분이 부모 밖으로 나갔다. 눈에는 보이지만
    // 그 부분은 터치를 받지 못한다 — 모델 칩도 닫기 단추도 먹통이었다
    // (5차 429~432). 그래서 **주어진 자리**를 넘지 않게 맞춘다.
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight.isFinite
            ? constraints.maxHeight - keyboardHeight
            : screenHeight - keyboardHeight - statusBarHeight - 16;
        final sheetHeight = available <= 0
            ? 0.0
            : (wantedHeight > available ? available : wantedHeight);

        return Padding(
          padding: EdgeInsets.only(
            bottom: keyboardHeight,
          ),
          child: Container(
            height: sheetHeight,
            color: bg,
            child: Column(
              children: [
                // 하루 사용 제한량 (항상 표시)
                Container(
                  width: double.infinity,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  color: context.tokens.surfaceContainerHigh,
                  child: provider.isUsageLoading
                      ? SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.tokens.textSecondary,
                          ),
                        )
                      // 못 읽었으면 숫자를 지어내지 않는다(5차 456).
                      // 전에는 기본값 30을 '오늘 사용량 30/30'으로 적어
                      // 조회가 실패한 줄 모르게 했다. 말과 숫자도 어긋나
                      // 있었다(남은 수를 '사용량'이라 불렀다).
                      : Semantics(
                          button: !provider.usageKnown,
                          child: GestureDetector(
                            key: const ValueKey('chatbot-usage'),
                            onTap: provider.usageKnown
                                ? null
                                : provider.fetchDailyUsage,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 14,
                                  color: provider.usedUp
                                      ? theme.colorScheme.error
                                      : context.tokens.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    provider.usedUp
                                        ? chatBotUsedUpText(
                                            provider.dailyChatLimit)
                                        : usage == null
                                            ? assistUsageUnknownLabel
                                            : '무료 · $usage',
                                    textAlign: TextAlign.center,
                                    style: context.texts.labelSmall.copyWith(
                                      color: provider.usedUp
                                          ? theme.colorScheme.error
                                          : context.tokens.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                ),
                // Header
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  color: Colors.transparent,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          gradient: getGradientForMode(provider.chatbotMode),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              // 앱의 다른 곳은 한국어로 부른다(앵무새·목소리·클립).
                              // '비디오'는 5차에 '영상'으로 맞췄는데 여기만 남아
                              // 있었다.
                              provider.chatbotMode == chatBotTtsMode
                                  ? '음성 도우미'
                                  : provider.chatbotMode == chatBotVideoMode
                                      ? '영상 만들기 도우미'
                                      : '만들기 도우미',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            // 아무 모드도 아닐 때는 이름만 둔다.
                            if (chatBotSubtitle(provider.chatbotMode)
                                .isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: context.tokens.success,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      chatBotSubtitle(provider.chatbotMode),
                                      style: context.texts.labelSmall.copyWith(
                                        color: isDark
                                            ? context.tokens.textTertiary
                                            : context.tokens.textSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),

                      // 모델 선택 칩
                      if (chatBotModelChoiceEnabled)
                        Semantics(
                            button: true,
                            child: InkWell(
                              onTap: () => showModelSelectorBottomSheet(
                                  context, provider),
                              borderRadius: BorderRadius.circular(AppRadius.xl),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: context.tokens.surfaceContainerHigh,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xl),
                                  border: Border.all(
                                    color: context.tokens.dividerSubtle,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.tune_rounded,
                                      size: 12,
                                      color: context.tokens.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      provider.selectedModel ==
                                              chatBotFlashModel
                                          ? 'Gemini Flash'
                                          : 'Gemini Pro',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: context.tokens.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 14,
                                      color: context.tokens.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            )),
                      const SizedBox(width: 8),
                      Material(
                        color: context.tokens.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(30),
                        child: Semantics(
                            container: true,
                            button: true,
                            label: '닫기',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(30),
                              onTap: () => Navigator.of(context).pop(),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: context.tokens.textSecondary,
                                ),
                              ),
                            )),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: dividerColor),

                // Chat list
                Expanded(
                  child: Consumer<ChatBotProvider>(
                    builder: (context, vm, _) {
                      final messages = vm.messages;
                      return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 16),
                        itemCount: messages.length + (vm.isTyping ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (vm.isTyping && index == 0) {
                            return const TypingIndicator();
                          }

                          final msg = messages[vm.isTyping ? index - 1 : index];
                          return ChatBubble(
                            message: msg,
                            onTriggerAction: widget.onTriggerAction,
                            onNotice: _showNotice,
                            // 오늘 횟수를 다 썼으면 다시 보내도 같다.
                            onRetry: msg.failed && index == 0 && !vm.usedUp
                                ? () => vm.retry(msg)
                                : null,
                            onReport: switch (msg.question) {
                              final question? => () => reportAiAnswer(
                                    context: context,
                                    question: question,
                                    answer: msg.answer,
                                    notify: _showNotice,
                                  ),
                              null => null,
                            },
                          );
                        },
                      );
                    },
                  ),
                ),

                if (provider.isFresh)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final starter in chatBotStarters(
                            learningLanguageFor(AppConfig.homeLanguage).label))
                          OutlinedButton(
                            onPressed: () async {
                              if (await _mayAsk()) {
                                _provider.sendMessage(starter);
                              }
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            child: Text(starter),
                          ),
                      ],
                    ),
                  ),

                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(
                      _notice!,
                      key: const ValueKey('chatbot-notice'),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: context.tokens.textSecondary),
                    ),
                  ),

                // Input area
                Padding(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    bottom: MediaQuery.of(context).padding.bottom > 0
                        ? MediaQuery.of(context).padding.bottom + 8
                        : 24,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _focusNode.requestFocus();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 8),
                      decoration: BoxDecoration(
                        color: context.tokens.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: context.tokens.dividerSubtle,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.15 : 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          PopupMenuButton<String>(
                            tooltip: '대화 메뉴',
                            constraints: const BoxConstraints(
                              minWidth: 180,
                              maxWidth: 240,
                            ),
                            icon: Icon(
                              Icons.menu_rounded,
                              color: context.tokens.textSecondary,
                            ),
                            offset: const Offset(12, -210),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              side: BorderSide(
                                color: context.tokens.divider,
                                width: 1, // 테두리 두께
                              ),
                            ),
                            onSelected: (value) {
                              if (value == 'reset') {
                                provider.resetChatbot();
                              } else if (value == 'mode_general') {
                                provider.updateChatbotMode(chatBotGeneralMode);
                              } else if (value == 'mode_tts') {
                                provider.updateChatbotMode(chatBotTtsMode);
                              } else if (value == 'mode_video') {
                                provider.updateChatbotMode(chatBotVideoMode);
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem<String>(
                                value: 'reset',
                                height: 38,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: context.tokens.textPrimary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '대화 초기화',
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color: context.tokens.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const PopupMenuDivider(
                                height: 1,
                              ),
                              PopupMenuItem<String>(
                                value: 'mode_general',
                                height: 38,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: Center(
                                        child: Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: StudioColors
                                                .generalPurple, // 퍼플
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '일반 안내 모드',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: context.tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (provider.chatbotMode ==
                                        chatBotGeneralMode)
                                      const Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: StudioColors.generalPurple,
                                      ),
                                  ],
                                ),
                              ),
                              PopupMenuItem<String>(
                                value: 'mode_tts',
                                height: 38,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: Center(
                                        child: Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: StudioColors.ttsPink, // 핑크
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '음성 전문가 모드',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: context.tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (provider.chatbotMode == chatBotTtsMode)
                                      const Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: StudioColors.ttsPink,
                                      ),
                                  ],
                                ),
                              ),
                              // 영상 만들기를 숨긴 동안에는 이 모드도 숨긴다.
                              // 골라도 영상 화면으로 갈 수 없다(5차).
                              if (kVideoStudioEnabled)
                                PopupMenuItem<String>(
                                  value: 'mode_video',
                                  height: 38,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.start,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: Center(
                                          child: Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(
                                              color:
                                                  StudioColors.videoBlue, // 블루
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '영상 만들기 도우미',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            color: context.tokens.textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (provider.chatbotMode ==
                                          chatBotVideoMode)
                                        const Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: StudioColors.videoBlue,
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              focusNode: _focusNode,
                              minLines: 1,
                              maxLines: 4,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.send,
                              style: theme.textTheme.bodyMedium,
                              decoration: InputDecoration(
                                hintText:
                                    chatBotInputHint(provider.chatbotMode),
                                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                  color: context.tokens.textTertiary,
                                ),
                                border: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                filled: false,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                              ),
                              // 기다리는 동안 눌러도 자판이 내려가지 않게 한다.
                              onEditingComplete: _handleSend,
                            ),
                          ),
                          const SizedBox(width: 8),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeInOutCubic,
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              gradient: canSend
                                  ? LinearGradient(
                                      colors: [
                                        context.tokens.primary,
                                        context.tokens.secondary
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    )
                                  : null,
                              color: canSend
                                  ? null
                                  : (isDark
                                      ? context.tokens.surfaceContainer
                                      : context.tokens.surface),
                              shape: BoxShape.circle,
                              border: canSend
                                  ? null
                                  : Border.all(
                                      color: context.tokens.dividerSubtle,
                                    ),
                            ),
                            child: IconButton(
                              tooltip: '보내기',
                              icon: Icon(
                                Icons.send_rounded,
                                color: canSend
                                    ? Colors.white
                                    : (context.tokens.textTertiary),
                                size: 18,
                              ),
                              onPressed: provider.isTyping ? null : _handleSend,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
