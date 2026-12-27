import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:parrokit/core/content/word_grade.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/sentence_affinity_bar.dart'
    show affinityTextColor;

/// 단어 목록 줄에 적는 등급. 문장 목록의 'Lv.2 익숙한'과 같은 모양(작은 점과
/// 글자)이다(사용자 요청 2026-12-03).
class WordGradeLabel extends StatelessWidget {
  const WordGradeLabel({super.key, required this.grade});

  final WordGrade grade;

  @override
  Widget build(BuildContext context) {
    final color = affinityTextColor(context, grade.level);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text('Lv.${grade.level} ${grade.name}',
          style: context.texts.labelSmall.copyWith(color: color)),
    ]);
  }
}

/// 단어 상세의 등급. 문장 상세의 친밀도 막대와 같은 모양이다 - 뱃지, 단계
/// 이름, 막대, 안내 한 줄.
class WordGradeBar extends StatelessWidget {
  const WordGradeBar({super.key, required this.grade});

  final WordGrade grade;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          SvgPicture.asset('assets/badges/affinity_${grade.badgeLevel}.svg',
              width: 28, height: 28),
          const SizedBox(width: 8),
          Text('등급 Lv.${grade.level} · ${grade.name}',
              style: context.texts.bodyMedium
                  .copyWith(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: grade.progress,
            minHeight: 6,
            backgroundColor: colors.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: 6),
        Text(wordGradeHint(grade),
            style: context.texts.labelSmall
                .copyWith(color: colors.onSurfaceVariant)),
      ],
    );
  }
}
