import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 나가기 전에 한 번 묻는 바텀시트(정리 잡 반복 106).
///
/// true를 돌려주면 나가기, false면 머무르기, null이면 시트를 그냥 닫은 것이다
/// (부르는 쪽은 null도 '나가지 않음'으로 봐야 한다).
///
/// 전에는 이 40줄이 **두 곳에 똑같이** 있었다 — 자막 편집
/// (`exit_confirm_sheet.dart`)과 콘텐츠 제작 탭
/// (`content_studio_exit_confirm_sheet.dart`). 다른 것은 **글귀 셋뿐**이었다
/// (제목, 설명, 머무르기 단추). 아이콘·크기·여백·단추 자리·색·돌려주는 값이
/// 다 같았다.
///
/// **한쪽 모양을 다듬으면 다른 쪽은 옛 모양으로 남는다.** 나가기 단추가
/// 위험한 색(`error`)인 것도 두 벌이었다.
Future<bool?> showLeaveConfirmSheet(
  BuildContext context, {
  required String title,
  String? body,
  required String stayLabel,
  String leaveLabel = '나가기',
}) {
  return showAppSheet<bool>(
    context: context,
    scrolls: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 48,
                color: cs.error,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              if (body != null) ...[
                const SizedBox(height: 8),
                Text(
                  body,
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(stayLabel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.error,
                        foregroundColor: cs.onError,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(leaveLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
