import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'leading_icon.dart';

/// 설정의 글자 크기 고르기 줄(2026-12-09 사용자 요청). 테마 줄과 같은 모양이다.
class TextSizeTile extends StatelessWidget {
  const TextSizeTile({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final AppTextSize value;
  final ValueChanged<AppTextSize> onChanged;

  static const _sizes = [
    AppTextSize.system,
    AppTextSize.small,
    AppTextSize.normal,
    AppTextSize.large,
  ];
  static const _labels = ['시스템', '작게', '보통', '크게'];

  /// 네 칸이라 테마 줄(240)보다 조금 넓게 둔다.
  static const double _controlWidth = 280;

  /// 줄이 이보다 좁으면(글씨 1배 기준) 고르개를 제목 아랫줄로 내린다.
  ///
  /// 한 줄에 두면 고르개가 남은 틈에 끼어 네 칸의 글자가 줄어든다. 화면·글씨를
  /// 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서는 '시스템'이 절반 아래로 줄어
  /// 글자 크기를 고르는 줄인데 그 글자를 읽기 어려웠다(손님 눈 목록 12 '크',
  /// 12-24 에뮬레이터).
  static const double stackBelowWidth = 300;

  /// 고르개를 아랫줄로 내릴지. [width]는 이 줄의 너비, [textScale]은 글씨 배율.
  static bool stacksAt(double width, double textScale) =>
      width < stackBelowWidth * textScale;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      '글자 크기',
      style: context.texts.bodyLarge.copyWith(fontWeight: FontWeight.w700),
    );
    final control = AppSegmentedTabs(
      semanticLabel: '글자 크기',
      selectedIndex: _sizes.indexOf(value),
      onChanged: (index) => onChanged(_sizes[index]),
      segments: [
        for (final label in _labels) AppSegment(label: label),
      ],
    );
    return LayoutBuilder(builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (stacksAt(box.maxWidth, scale)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              const LeadingIcon(icon: Icons.format_size),
              const SizedBox(width: AppSpacing.md),
              Flexible(child: title),
            ]),
            const SizedBox(height: AppSpacing.sm),
            control,
          ],
        );
      }
      return Row(
        children: [
          const LeadingIcon(icon: Icons.format_size),
          const SizedBox(width: AppSpacing.md),
          title,
          const SizedBox(width: AppSpacing.md),
          // 고르개는 남은 자리를 받아 오른쪽에 붙고, 넓은 화면에서도 280을 넘지
          // 않는다.
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _controlWidth),
                child: control,
              ),
            ),
          ),
        ],
      );
    });
  }
}
