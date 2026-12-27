import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import '../chat_bot_provider.dart';
import '../chat_bot_text.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';

void showRoutingBottomSheet(BuildContext context, ChatBotProvider provider) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final bg = isDark ? context.tokens.surfaceContainer : context.tokens.surface;
  final borderCol = context.tokens.divider;

  showAppSheet(
    context: context,
    scrolls: true,
    builder: (modalContext) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxl),
          ),
          border: Border(
            top: BorderSide(color: borderCol, width: 1),
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '무엇을 할지 골라 주세요',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.tokens.textPrimary,
                    ),
                  ),
                  Semantics(
                      container: true,
                      button: true,
                      label: '닫기',
                      child: GestureDetector(
                        onTap: () => Navigator.pop(modalContext),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: context.tokens.textSecondary,
                        ),
                      )),
                ],
              ),
              const SizedBox(height: 20),

              // TTS Option Card
              Semantics(
                  button: true,
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(modalContext);
                      provider.updateChatbotMode(chatBotTtsMode);
                      provider.sendMessage('음성 만들기를 하고 싶어');
                    },
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(
                          color: isDark
                              ? StudioColors.ttsPink.withValues(alpha: 0.4)
                              : StudioColors.ttsPink.withValues(alpha: 0.2),
                          width: 1.5,
                        ),
                        gradient: LinearGradient(
                          colors: isDark
                              ? [
                                  StudioColors.purpleLight
                                      .withValues(alpha: 0.15),
                                  StudioColors.ttsPink.withValues(alpha: 0.15)
                                ]
                              : [
                                  StudioColors.purpleLight
                                      .withValues(alpha: 0.05),
                                  StudioColors.ttsPink.withValues(alpha: 0.05)
                                ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  StudioColors.purpleLight,
                                  StudioColors.ttsPink
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: const Icon(
                              Icons.audiotrack_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '🎙️ 음성 만들기 요청',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: context.tokens.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '자연스러운 AI 목소리로 음성을 만들고 다듬어요.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: context.tokens.textSecondary,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: context.tokens.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  )),
              // 영상 만들기를 숨긴 동안에는 이 입구도 숨긴다. 눌러도 영상
              // 화면으로 못 가고 '지금 쉬고 있어요'만 떴다(5차).
              if (kVideoStudioEnabled) ...[
                const SizedBox(height: 12),

                // Video Option Card
                Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(modalContext);
                        provider.updateChatbotMode(chatBotVideoMode);
                        provider.sendMessage('영상 만들기를 하고 싶어');
                      },
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: isDark
                                ? StudioColors.videoCyan.withValues(alpha: 0.4)
                                : StudioColors.videoCyan.withValues(alpha: 0.2),
                            width: 1.5,
                          ),
                          gradient: LinearGradient(
                            colors: isDark
                                ? [
                                    StudioColors.videoBlue
                                        .withValues(alpha: 0.15),
                                    StudioColors.videoCyan
                                        .withValues(alpha: 0.15)
                                  ]
                                : [
                                    StudioColors.videoBlue
                                        .withValues(alpha: 0.05),
                                    StudioColors.videoCyan
                                        .withValues(alpha: 0.05)
                                  ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    StudioColors.videoBlue,
                                    StudioColors.videoCyan
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                              ),
                              child: const Icon(
                                Icons.videocam_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '🎬 영상 만들기',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: context.tokens.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '적어 둔 이야기로 영상 장면을 짜 줘요.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: context.tokens.textSecondary,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: context.tokens.textTertiary,
                            ),
                          ],
                        ),
                      ),
                    )),
              ],
            ],
          ),
        ),
      );
    },
  );
}
