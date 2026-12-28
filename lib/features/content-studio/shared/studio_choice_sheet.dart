import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

/// 제작 화면의 '고르기' 창. 제목 아래 줄을 누르면 그것을 고르고 닫힌다.
///
/// Gemini 모델·ElevenLabs 모델·Gemini 목소리 창이 제목·목록·색만 다른 같은
/// 아흔 줄을 저마다 적고 있었다(정리 잡 반복 381). 모델에 따라 패롯이 다르게
/// 드는 자리라, 한 창만 고치면 나머지에서 누른 것과 고른 것이 어긋난다.
/// 영상 모델 창도 여기로 옮겼다(반복 382).
class StudioChoiceSheet<T> extends StatelessWidget {
  const StudioChoiceSheet({
    super.key,
    required this.title,
    required this.items,
    required this.nameOf,
    this.descriptionOf,
    required this.isSelected,
    required this.accent,
    required this.onPick,
  });

  final String title;
  final List<T> items;
  final String Function(T item) nameOf;

  /// 이름 아래의 작은 글. 이름만으로 되면 비운다.
  final String Function(T item)? descriptionOf;

  /// 그 줄이 지금 고른 것인가. [index]는 목록에서의 자리다(아무것도 안 골랐을
  /// 때 첫 줄을 고른 것으로 보는 창이 있다).
  final bool Function(T item, int index) isSelected;

  /// 고른 줄의 글자와 체크의 색.
  final Color accent;

  /// 줄을 눌렀을 때. 창은 여기서 닫는다.
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final list = ListView.builder(
      // 창은 줄 수만큼만 크고, 화면의 85%를 넘으면 그 안에서 구른다. 전에는
      // 두세 줄짜리도 늘 85%까지 차서, 줄은 손에서 먼 위쪽에 몰렸다.
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final selected = isSelected(item, index);

        return ListTile(
          title: Text(
            nameOf(item),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              color: selected ? accent : null,
            ),
          ),
          subtitle: switch (descriptionOf) {
            null => null,
            final describe => Text(
                describe(item),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: context.tokens.textSecondary,
                ),
              ),
          },
          trailing:
              selected ? Icon(Icons.check_circle_rounded, color: accent) : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          onTap: () {
            onPick(item);
            Navigator.pop(context);
          },
        );
      },
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: context.tokens.surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      // 시트는 화면 아래 끝까지 깔린다. 아래 시스템 줄(안드로이드 세 단추 48dp·
      // 아이폰 홈 막대 34pt)만큼 비우지 않으면, 목록 끝까지 내렸을 때 마지막
      // 줄이 그 밑에 깔려 가리고 눌리지 않았다(안드로이드 점검). 다른 시트처럼
      // 판은 끝까지 두고 내용만 띄운다.
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 손잡이는 앱 테마(showDragHandle)가 그린다. 직접 하나 더 그려 둘이
            // 보였다(아이폰 시뮬레이터, 안드로이드 점검 176).
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(child: list),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
