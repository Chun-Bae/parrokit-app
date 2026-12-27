import 'package:parrokit/features/content-studio/tts/presentation/tts_error_text.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/features/content-studio/tts/data/data_sources/tts_remote_data_source.dart';
import 'package:parrokit/features/content-studio/tts/data/repositories/tts_voice_cache.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/voice_sample.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';

/// 국기 이모지(있으면) + 억양/언어 라벨을 한 줄로 조합합니다.
String _originTagText(String? flag, String label) {
  return flag != null ? '$flag $label 억양' : '$label 억양';
}

class TtsElevenLabsVoiceSelectionSheet extends StatefulWidget {
  const TtsElevenLabsVoiceSelectionSheet({
    super.key,
    required this.provider,
  });

  final TtsProvider provider;

  @override
  State<TtsElevenLabsVoiceSelectionSheet> createState() =>
      _TtsElevenLabsVoiceSelectionSheetState();
}

class _TtsElevenLabsVoiceSelectionSheetState
    extends State<TtsElevenLabsVoiceSelectionSheet> {
  /// null이면 전체보기.
  String? _selectedAccent;

  /// 목소리 목록을 읽는 일. build에서 만들면 억양을 고를 때마다 새로
  /// 만들어져 다시 읽는다. 한 번 만들어 들고 있다가 '다시 시도'에서만
  /// 새로 만든다(5차 393).
  late Future<List<TtsElevenLabsVoice>> _voices = _load();

  Future<List<TtsElevenLabsVoice>> _load() =>
      TtsVoiceCache().fetchElevenLabsVoicesIfNeeded(TtsRemoteDataSource());

  TtsProvider get provider => widget.provider;

  final _sample = VoiceSample();

  @override
  void initState() {
    super.initState();
    _sample.addListener(_onSampleChanged);
  }

  void _onSampleChanged() => setState(() {});

  @override
  void dispose() {
    _sample.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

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
                'ElevenLabs 목소리 고르기',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: _AccentNoticeBanner(isDark: isDark),
            ),
            if (_sample.failed)
              const Padding(
                padding: EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
                child: VoiceSampleError(),
              ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: FutureBuilder<List<TtsElevenLabsVoice>>(
                future: _voices,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    // 내부 오류 글을 그대로 보여 주지 않는다(5차).
                    AppLogger.e('[TTS] 보이스 목록 읽기 실패', error: snapshot.error);
                    // 전에는 '창을 닫고 다시 열어 주세요.'라고만 했다. 구글
                    // 목소리 시트처럼 그 자리에서 다시 읽게 한다(5차 393).
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            voiceListLoadFailedMessage,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          FilledButton.tonal(
                            key: const ValueKey('retry-elevenlabs-voices'),
                            // 화살표로 쓰면 setState가 Future를 돌려받아 디버그에서
                            // 예외를 내고 다시 그리지 않았다(반복 384에서 찾음).
                            onPressed: () => setState(() {
                              _voices = _load();
                            }),
                            child: const Text('다시 시도'),
                          ),
                        ],
                      ),
                    );
                  }

                  final voices = snapshot.data ?? [];
                  if (voices.isEmpty) {
                    return const AppEmptyState(
                      icon: Icons.record_voice_over_outlined,
                      title: '쓸 수 있는 목소리가 없어요.',
                      compact: true,
                    );
                  }

                  final originFlagByLabel = <String, String?>{
                    for (final v in voices)
                      if (v.originLabel != null) v.originLabel!: v.originFlag,
                  };
                  final originOptions = originFlagByLabel.keys.toList()..sort();

                  final filteredVoices = _selectedAccent == null
                      ? voices
                      : voices
                          .where((v) => v.originLabel == _selectedAccent)
                          .toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg),
                        child: _AccentFilterDropdown(
                          isDark: isDark,
                          selectedAccent: _selectedAccent,
                          options: originOptions,
                          flagByLabel: originFlagByLabel,
                          onChanged: (value) =>
                              setState(() => _selectedAccent = value),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Expanded(
                        child: filteredVoices.isEmpty
                            ? Center(
                                child: Text(
                                  '그 억양의 목소리가 없어요.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: context.tokens.textSecondary,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md),
                                itemCount: filteredVoices.length,
                                itemBuilder: (context, index) {
                                  final voice = filteredVoices[index];
                                  // 아직 안 골랐으면 전체 목록의 첫 목소리를 고른
                                  // 것으로 본다. 전에는 걸러진 목록의 첫 줄이라
                                  // 억양을 고를 때마다 체크가 옮겨 갔다(반복 384).
                                  final isSelected =
                                      provider.voiceId == voice.id ||
                                          (provider.voiceId.isEmpty &&
                                              voice.id == voices.first.id);

                                  final sampleUrl = voice.previewUrl;

                                  return ListTile(
                                    leading: sampleUrl == null
                                        ? null
                                        : VoiceSampleButton(
                                            sample: _sample,
                                            voiceId: voice.id,
                                            source: () async => sampleUrl,
                                            color: StudioColors.geminiPurple,
                                          ),
                                    title: Text(
                                      voice.name,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: isSelected
                                            ? StudioColors.geminiPurple
                                            : null,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          voice.friendlyDescription,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: context.tokens.textSecondary,
                                          ),
                                        ),
                                        if (voice.originLabel != null) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            _originTagText(voice.originFlag,
                                                voice.originLabel!),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color:
                                                  context.tokens.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    trailing: isSelected
                                        ? const Icon(Icons.check_circle_rounded,
                                            color: StudioColors.geminiPurple)
                                        : null,
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                    onTap: () {
                                      provider.updateVoiceId(voice.id);
                                      Navigator.pop(context);
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}

class _AccentNoticeBanner extends StatelessWidget {
  const _AccentNoticeBanner({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.tokens.warningSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: context.tokens.warning,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: context.tokens.warning,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '억양이 표시된 목소리는 다른 언어로 생성해도 그 억양이 남을 수 있어요. '
              '다만 실제로는 큰 차이가 느껴지지 않는 경우도 많으니 참고만 해 주세요. '
              '학습 언어의 정확한 발음이 중요하면 Gemini 사용을 권장해요.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccentFilterDropdown extends StatelessWidget {
  const _AccentFilterDropdown({
    required this.isDark,
    required this.selectedAccent,
    required this.options,
    required this.flagByLabel,
    required this.onChanged,
  });

  final bool isDark;
  final String? selectedAccent;
  final List<String> options;
  final Map<String, String?> flagByLabel;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: isDark
            ? context.tokens.surfaceContainerHigh
            : context.tokens.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: selectedAccent,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('전체보기'),
            ),
            ...options.map(
              (origin) => DropdownMenuItem<String?>(
                value: origin,
                child: Text(_originTagText(flagByLabel[origin], origin)),
              ),
            ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
