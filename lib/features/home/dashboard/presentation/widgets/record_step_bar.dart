import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 얼마나 익혔는지 나눠 보여 주는 막대와 그 이름·개수. 홈의 '내 문장 기록'과
/// '내 단어 기록'이 같이 쓴다.
class RecordStepBar extends StatelessWidget {
  const RecordStepBar({super.key, required this.steps});

  /// 왼쪽부터 차례로.
  final List<({String label, int count, Color color})> steps;

  @override
  Widget build(BuildContext context) {
    final muted = HomeTokens.of(context).muted;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
              height: 10,
              // 색 칸은 자식이 없어 늘려 주지 않으면 높이가 0이다. 그래서 막대가
              // 처음부터 안 보이고 빈 자리만 있었다(12-29 아이폰).
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final step in steps)
                      if (step.count > 0)
                        Expanded(
                            flex: step.count,
                            child: ColoredBox(color: step.color)),
                  ]))),
      const SizedBox(height: 8),
      Wrap(spacing: 14, runSpacing: 4, children: [
        for (final step in steps)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: step.color, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text('${step.label} ${step.count}',
                style: context.texts.labelSmall.copyWith(color: muted)),
          ]),
      ]),
    ]);
  }
}
