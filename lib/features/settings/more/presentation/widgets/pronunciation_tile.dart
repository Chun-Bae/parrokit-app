import 'dart:async';

import 'package:flutter/material.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'leading_icon.dart';

/// 문장·단어·자막의 발음 줄을 켜고 끈다(손님 눈 목록 45 '초3', 12-27).
class PronunciationTile extends StatelessWidget {
  const PronunciationTile({super.key});

  void _set(bool on) {
    AppConfig.showPronunciation.value = on;
    unawaited(AppConfig.saveToPrefs());
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: AppConfig.showPronunciation,
        // 줄 전체가 스위치 하나로 읽히고 눌린다.
        builder: (context, on, _) => MergeSemantics(
          child: InkWell(
            key: const ValueKey('pronunciation-tile'),
            onTap: () => _set(!on),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  const LeadingIcon(icon: Icons.record_voice_over_outlined),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text('발음 보기',
                        style: context.texts.bodyLarge
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                  Switch(
                    key: const ValueKey('pronunciation-switch'),
                    value: on,
                    onChanged: _set,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
