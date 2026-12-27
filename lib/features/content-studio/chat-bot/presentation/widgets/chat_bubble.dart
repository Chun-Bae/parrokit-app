import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import '../../domain/entities/ai_chat_message.dart';
import '../chat_bot_text.dart';
import 'gradient_helper.dart';
import 'script_recommendation_sheet.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart'
    show kVideoStudioEnabled;
import 'package:parrokit/core/shared/theme/app_radius.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    this.onTriggerAction,
    this.onNotice,
    this.onRetry,
    this.onReport,
    this.videoEnabled = kVideoStudioEnabled,
  });

  /// 답을 못 받은 말이면 다시 보낸다. 없으면 단추를 안 보인다.
  final VoidCallback? onRetry;

  /// AI가 한 답을 신고한다. 없으면 단추를 안 보인다.
  final VoidCallback? onReport;

  /// 영상 만들기로 가는 단추를 보일지.
  final bool videoEnabled;

  final AiChatMessage message;
  final void Function(int tabIndex, Map<String, dynamic>? actionData)?
      onTriggerAction;

  /// 알릴 말을 시트가 받아서 시트 안에 적는다. 토스트는 시트에 가린다.
  final void Function(String message)? onNotice;

  /// 하나면 바로, 여럿이면 골라서 음성 만들기로 옮긴다. 전에는 답이 오자마자
  /// 고르는 창이 답을 덮었고, 닫으면 다시 열 길이 없었다(12-26).
  Future<void> _useScripts(BuildContext context) async {
    final scripts = message.scripts;
    final chosen = scripts.length == 1
        ? scripts.single
        : await showScriptRecommendationSheet(context, scripts);
    if (chosen == null || !context.mounted) return;
    Navigator.of(context).pop();
    onTriggerAction!(ContentStudioHubScreen.voiceTab, {'text': chosen});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 6, bottom: 6, left: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [context.tokens.primary, context.tokens.primaryPressed],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(AppRadius.xl),
              topRight: Radius.circular(AppRadius.xl),
              bottomLeft: Radius.circular(AppRadius.xl),
              bottomRight: Radius.circular(AppRadius.xs),
            ),
            boxShadow: [
              BoxShadow(
                color: context.tokens.primary.withValues(alpha: 0.15),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Text(
            message.text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } else {
      final mode = message.chatbotMode ?? chatBotGeneralMode;
      final currentGradient = getGradientForMode(mode);

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: currentGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: currentGradient.colors.last.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? context.tokens.surfaceContainerHigh
                          : context.tokens.surfaceContainer,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(AppRadius.xs),
                        topRight: Radius.circular(AppRadius.xl),
                        bottomLeft: Radius.circular(AppRadius.xl),
                        bottomRight: Radius.circular(AppRadius.xl),
                      ),
                      border: Border.all(
                        color: context.tokens.dividerSubtle,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarkdownBody(
                          data: message.text,
                          shrinkWrap: true,
                          selectable: true,
                          builders: {
                            'code':
                                CodeElementBuilder(context, onNotice: onNotice),
                          },
                          styleSheet:
                              MarkdownStyleSheet.fromTheme(theme).copyWith(
                            p: theme.textTheme.bodyMedium?.copyWith(
                              color: context.tokens.textPrimary,
                              height: 1.4,
                            ),
                            code: const TextStyle(
                                backgroundColor: Colors.transparent),
                            codeblockDecoration:
                                const BoxDecoration(color: Colors.transparent),
                          ),
                        ),
                        if (onRetry != null) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: onRetry,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text(chatBotRetryLabel),
                          ),
                        ],
                        if (message.scripts.isNotEmpty &&
                            onTriggerAction != null) ...[
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => _useScripts(context),
                            icon:
                                const Icon(Icons.audiotrack_rounded, size: 18),
                            label: const Text(chatBotUseScriptLabel),
                          ),
                        ],
                        // 문장 상세에서 연 도우미처럼 갈 곳이 없으면 단추를 두지
                        // 않는다. 전에는 눌러도 못 간다는 말만 나왔다. 대화는
                        // 이어지니 콘텐츠 제작에서 열면 같은 답에 단추가 있다.
                        if (onTriggerAction != null &&
                            (message.actionType == chatActionTtsTrigger ||
                                (videoEnabled &&
                                    (message.actionType ==
                                            chatActionVideoTrigger ||
                                        message.actionType ==
                                            chatActionVideoPromptRecommendation)))) ...[
                          const SizedBox(height: 12),
                          Semantics(
                              button: true,
                              child: InkWell(
                                onTap: () {
                                  if (onTriggerAction != null) {
                                    final isVideo = message.actionType ==
                                            chatActionVideoTrigger ||
                                        message.actionType ==
                                            chatActionVideoPromptRecommendation;
                                    final targetTab = isVideo
                                        ? ContentStudioHubScreen.videoTab
                                        : ContentStudioHubScreen.voiceTab;
                                    if (message.actionType ==
                                            chatActionVideoPromptRecommendation &&
                                        message.actionData != null) {
                                      final recommendations = message
                                          .actionData!['recommendations'];
                                      if (recommendations is List &&
                                          recommendations.isNotEmpty) {
                                        final first = recommendations.first;
                                        if (first is Map) {
                                          onTriggerAction!(targetTab, {
                                            'script':
                                                first['script']?.toString() ??
                                                    '',
                                            'prompt':
                                                first['prompt']?.toString() ??
                                                    '',
                                          });
                                        } else {
                                          onTriggerAction!(
                                              targetTab, message.actionData);
                                        }
                                      } else {
                                        final scripts =
                                            message.actionData!['scripts'];
                                        final prompts =
                                            message.actionData!['prompts'];
                                        if (scripts is List &&
                                            prompts is List &&
                                            scripts.isNotEmpty &&
                                            prompts.isNotEmpty) {
                                          onTriggerAction!(targetTab, {
                                            'script': scripts.first.toString(),
                                            'prompt': prompts.first.toString(),
                                          });
                                        } else {
                                          onTriggerAction!(
                                              targetTab, message.actionData);
                                        }
                                      }
                                    } else {
                                      onTriggerAction!(
                                          targetTab, message.actionData);
                                    }
                                    Navigator.of(context).pop();
                                  }
                                },
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                child: Ink(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: (message.actionType ==
                                                  chatActionVideoTrigger ||
                                              message.actionType ==
                                                  chatActionVideoPromptRecommendation)
                                          ? [
                                              context.tokens.primary,
                                              StudioColors.actionCyan
                                            ]
                                          : [
                                              context.tokens.secondary,
                                              StudioColors.purpleLight
                                            ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.md),
                                    boxShadow: [
                                      BoxShadow(
                                        color: ((message.actionType ==
                                                        chatActionVideoTrigger ||
                                                    message.actionType ==
                                                        chatActionVideoPromptRecommendation)
                                                ? context.tokens.primary
                                                : context.tokens.secondary)
                                            .withValues(alpha: 0.25),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        message.actionType ==
                                                    chatActionVideoTrigger ||
                                                message.actionType ==
                                                    chatActionVideoPromptRecommendation
                                            ? Icons.videocam_rounded
                                            : Icons.audiotrack_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        message.actionType ==
                                                chatActionVideoTrigger
                                            ? '영상 만들기'
                                            : message.actionType ==
                                                    chatActionVideoPromptRecommendation
                                                ? '한 쌍 추가하기'
                                                : '음성 만들기',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (onReport == null)
              const SizedBox(width: 24)
            else
              IconButton(
                key: const ValueKey('chatbot-report'),
                tooltip: '이 답 신고',
                onPressed: onReport,
                icon: Icon(
                  Icons.flag_outlined,
                  size: 18,
                  color: context.tokens.textSecondary,
                ),
              ),
          ],
        ),
      );
    }
  }
}

class CodeElementBuilder extends MarkdownElementBuilder {
  final BuildContext context;

  /// 복사했다고 알릴 곳. 시트가 받아 시트 안에 적는다(5차 371).
  final void Function(String message)? onNotice;

  CodeElementBuilder(this.context, {this.onNotice});

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final codeText = element.textContent.trim();

    if (!element.textContent.contains('\n')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: context.tokens.divider,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Text(
          codeText,
          style: preferredStyle?.copyWith(
            fontFamily: 'monospace',
            fontSize: 13,
            color:
                isDark ? StudioColors.purpleLight : StudioColors.generalPurple,
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.3)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: context.tokens.dividerSubtle,
        ),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 48, 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                codeText,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: context.tokens.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: Colors.transparent,
              child: Semantics(
                  container: true,
                  button: true,
                  label: '추천 글 복사',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: codeText));
                      onNotice?.call('추천 글을 복사했어요.');
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: context.tokens.textSecondary,
                      ),
                    ),
                  )),
            ),
          ),
        ],
      ),
    );
  }
}
