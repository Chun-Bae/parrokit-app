import 'package:parrokit/features/content-studio/tts/presentation/tts_error_text.dart';
import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_google_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/voice_sample.dart';

typedef _Voice = ({String id, String tier, String gender});

/// 구글 목소리 고르기.
///
/// 전에는 '목소리 종류 → 성별 → 목소리'를 차례로 골랐다. 두 종류의 값이 같아서
/// 먼저 고를 까닭이 없고, 다른 종류의 목소리는 되돌아가야 보였다. 이제 한 목록에
/// 다 있고 성별만 거른다.
class TtsVoiceSelectionSheet extends StatefulWidget {
  const TtsVoiceSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  State<TtsVoiceSelectionSheet> createState() => _TtsVoiceSelectionSheetState();
}

class _TtsVoiceSelectionSheetState extends State<TtsVoiceSelectionSheet> {
  /// 눌러서 고른 성별. 안 눌렀으면 지금 목소리의 성별이다.
  String? _pickedGender;

  final _sample = VoiceSample();

  @override
  void initState() {
    super.initState();
    // 시트는 provider를 보기만 하고 듣지는 않았다. 목록을 다 읽어도,
    // '다시 시도'로 다시 읽어도 시트가 그대로였다(5차 395).
    widget.provider.addListener(_redraw);
    _sample.addListener(_redraw);
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.provider.removeListener(_redraw);
    _sample.dispose();
    super.dispose();
  }

  /// 고를 수 있는 목소리. 자연스러운 것부터, 그 안에서는 이름 차례다.
  List<_Voice> _voices() {
    final all = [
      for (final voice in widget.provider.availableVoices)
        (
          id: '${voice['name'] ?? ''}',
          tier: googleVoiceTier('${voice['name'] ?? ''}'),
          gender: '${voice['ssmlGender'] ?? ''}',
        ),
    ]..sort((a, b) => a.id.compareTo(b.id));
    return [
      for (final tier in googleVoiceTiers.keys)
        ...all.where((voice) => voice.tier == tier),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedText = context.tokens.textSecondary;

    final voices = _voices();
    final genders = {for (final voice in voices) voice.gender}.toList()..sort();
    final inUse = widget.provider.googleVoiceInUse;
    final gender = genders.contains(_pickedGender)
        ? _pickedGender
        : voices.where((voice) => voice.id == inUse).firstOrNull?.gender ??
            genders.firstOrNull;
    final shown = voices.where((voice) => voice.gender == gender).toList();
    final tiers = {for (final voice in shown) voice.tier};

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
      // 아이폰 홈 막대 34pt)을 비우지 않으면 목록 끝 줄이 그 밑에 깔린다
      // (안드로이드 점검 173, 172번 '고르기' 창과 같은 것).
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 손잡이는 앱 테마(showDragHandle)가 그린다. 직접 하나 더 그려 둘이
            // 보였다(아이폰 시뮬레이터, 안드로이드 점검 176).
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                '목소리 고르기',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (_sample.failed)
              const Padding(
                padding: EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
                child: VoiceSampleError(),
              ),
            const SizedBox(height: AppSpacing.md),
            if (widget.provider.isLoadingVoices)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (widget.provider.voicesFailed)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        voiceListLoadFailedMessage,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: mutedText),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.tonal(
                        key: const ValueKey('retry-voices'),
                        onPressed: widget.provider.fetchAvailableVoices,
                        child: const Text('다시 시도'),
                      ),
                    ],
                  ),
                ),
              )
            else if (voices.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    '고를 수 있는 목소리가 없어요.',
                    style:
                        theme.textTheme.bodyMedium?.copyWith(color: mutedText),
                  ),
                ),
              )
            else ...[
              if (genders.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      for (final each in genders)
                        ChoiceChip(
                          label: Text(googleGenderLabel(each)),
                          selected: each == gender,
                          // 체크가 붙었다 떨어지면 옆 칩이 밀린다.
                          showCheckmark: false,
                          onSelected: (_) =>
                              setState(() => _pickedGender = each),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: ListView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  children: [
                    for (final tier in tiers) ...[
                      if (tiers.length > 1)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(AppSpacing.md,
                              AppSpacing.md, AppSpacing.md, AppSpacing.xs),
                          child: Text(
                            googleVoiceTiers[tier]!,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: mutedText,
                            ),
                          ),
                        ),
                      for (final voice in shown)
                        if (voice.tier == tier)
                          _row(context, voice, selected: voice.id == inUse),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, _Voice voice, {required bool selected}) {
    final theme = Theme.of(context);
    return ListTile(
      title: Text(
        // '목소리 1, 2, 3…'은 무엇인지 말해 주지 않는다. 성별과 끝 글자로
        // 부른다(5차 412).
        googleVoiceLabel(voice.id, ssmlGender: voice.gender),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          color: selected ? context.tokens.primary : null,
        ),
      ),
      leading: VoiceSampleButton(
        sample: _sample,
        voiceId: voice.id,
        source: () => widget.provider.previewGoogleVoice(voice.id),
        color: theme.colorScheme.primary,
      ),
      trailing: selected
          ? Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      onTap: () {
        widget.provider.updateVoiceId(voice.id);
        Navigator.pop(context);
      },
    );
  }
}
