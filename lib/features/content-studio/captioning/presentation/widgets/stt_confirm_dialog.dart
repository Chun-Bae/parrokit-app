import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
// ============================================================================
// lib/features/content-studio/captioning/presentation/widgets/stt_confirm_dialog.dart
// ============================================================================
//
// [역할]
// 자동 자막을 시작하기 전에 드는 패롯을 알리고, 만드는 동안 진행을 보여 주는 창.
//
// [레이어]
// Presentation Layer > Widgets
// ============================================================================

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

import '../../data/adapters/asr_engine.dart';
import '../providers/captioning_provider.dart';
import 'stt_progress_card.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// STT 시작 전 안내 다이얼로그를 표시하고 진행 상황 위젯을 바텀시트 내에서 보여줍니다.
Future<void> showSttConfirmDialog(
  BuildContext context, {
  required CaptioningProvider vm,
}) async {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final bg = isDark ? context.tokens.surfaceContainer : context.tokens.surface;

  ModalRoute<Object?>? route;

  // 이 창만 닫는다. 닫히는 중이거나 위에 다른 창이 떠 있을 때 맨 위를 닫으면
  // 엉뚱한 화면이 닫힌다.
  void closeSheet() {
    final sheet = route;
    if (sheet == null || !sheet.isActive) return;
    if (sheet.isCurrent) {
      sheet.navigator?.pop();
    } else {
      sheet.navigator?.removeRoute(sheet);
    }
  }

  // 도는 사이 닫았다 다시 연 창은 끝나면 닫는다. 두면 진행 표시가 '자동 자막
  // 만들기 · 시작'으로 바뀌어, 방금 만든 것을 또 만들게 된다(패롯도 또 든다,
  // 손님 눈 목록 36 '피2', 12-26).
  void closeWhenDone() {
    if (!vm.isSttProcessing) closeSheet();
  }

  final reopened = vm.isSttProcessing;
  if (reopened) vm.addListener(closeWhenDone);

  return showAppSheet<void>(
    context: context,
    scrolls: true,
    builder: (ctx) {
      route = ModalRoute.of(ctx);
      final cs = Theme.of(ctx).colorScheme;

      return ListenableBuilder(
        listenable: vm,
        builder: (ctx, _) {
          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 8,
              bottom: 24 + MediaQuery.of(ctx).padding.bottom,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.xxl),
              ),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: vm.isSttProcessing
                  ? Column(
                      key: const ValueKey('progress'),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          EditStrings.sttRunningLabel,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                        const SizedBox(height: 16),
                        SttProgressCard(
                          sttState: vm.sttState,
                          sttProgress: vm.sttProgress,
                          sttTotal: vm.sttTotal,
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('confirm'),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          EditStrings.sttConfirmTitle,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                        // 여기에 '영상 소리를 듣고 자막 초안을 만들어요.'와 '안정
                        // (Whisper)' 하나만 있는 고르기 칸이 있었다. 제목과 같은
                        // 말이고, 고를 것이 없었다(12-29).
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Text(
                            sttCostLine(vm.videoDurationMs),
                            key: const ValueKey('stt-cost-line'),
                            style: context.texts.labelMedium
                                .copyWith(color: cs.onPrimaryContainer),
                          ),
                        ),
                        if (vm.writtenSegments > 0) ...[
                          const SizedBox(height: 8),
                          Text(
                            '적어 둔 구간 ${vm.writtenSegments}개가 새 자막으로 바뀌어요.',
                            style: context.texts.bodySmall
                                .copyWith(color: cs.error),
                          ),
                        ],
                        // 모자라면 시작할 때 시트가 뜨지만, 누르기 전에
                        // 알려 주는 편이 낫다(5차).
                        if (sttShortOfParrotsLine(
                          durationMs: vm.videoDurationMs,
                          coins: vm.userProvider.coins,
                        )
                            case final short?) ...[
                          const SizedBox(height: 8),
                          Text(
                            short,
                            key: const ValueKey('stt-short-line'),
                            style: context.texts.bodySmall
                                .copyWith(color: cs.error),
                          ),
                        ],
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('취소'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: vm.isSttProcessing
                                  ? null
                                  : () async {
                                      await vm.startStt(AsrEngine.whisper);
                                      // 시트가 아직 떠 있을 때만 시트를
                                      // 닫는다. 전에는 부른 쪽 context로
                                      // 맨 위를 닫아, 도는 사이 시트를
                                      // 내렸으면 편집 화면이 닫혔다
                                      // (반복 355에서 찾음).
                                      closeSheet();
                                    },
                              style: FilledButton.styleFrom(
                                  backgroundColor: cs.primary),
                              child: const Text('시작'),
                            ),
                          ],
                        ),
                      ],
                    ),
            ), // Ends AnimatedSwitcher
          ); // Ends Container
        },
      );
    },
  ).whenComplete(() {
    if (reopened) vm.removeListener(closeWhenDone);
  });
}
