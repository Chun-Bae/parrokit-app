import 'dart:async';
import 'dart:io';

import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_provider_text.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_google_models.dart';

import 'package:flutter/material.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/content/parrot_cost_text.dart';
import 'package:parrokit/core/shared/utils/speed_label.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_layout.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_download.dart';

import 'package:parrokit/features/content-studio/hub/presentation/studio_hub_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';

import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';

import 'package:parrokit/features/content-studio/tts/presentation/sections/tts_provider_selector.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_panel.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_option_row.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_slider_preview.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_audio_player_widget.dart';
import 'package:parrokit/features/content-studio/tts/data/repositories/tts_voice_cache.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/voice_choice_store.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_elevenlabs_model_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_elevenlabs_voice_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_language_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_voice_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_gemini_voice_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_gemini_model_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_gemini_models.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 목소리 목록을 못 불러왔을 때, 그래도 만들 수 있다는 것을 알린다.
/// 서버가 그 언어의 기본 목소리를 고른다(5차).
const String ttsDefaultVoiceNotice = '목소리 목록을 못 불러왔어요. 그대로 만들면 기본 목소리로 읽어 줘요.';

/// '음성 만들기'가 꺼져 있는 까닭(5차 499).
///
/// 읽을 글이 비면 단추가 꺼지는데 그 까닭이 어디에도 없었다. 그 자리의
/// 다른 줄(패롯 모자람·목소리 목록 실패)은 이미 까닭을 적고 있어서,
/// 가장 흔한 까닭만 말이 없는 꼴이었다. 칸 이름('읽을 글')을 그대로 쓴다.
const String ttsNeedsTextMessage = '읽을 글을 적어 주세요.';

class TtsScreen extends StatelessWidget {
  const TtsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _TtsScreenContent();
  }
}

class _TtsScreenContent extends StatefulWidget {
  const _TtsScreenContent();

  @override
  State<_TtsScreenContent> createState() => _TtsScreenContentState();
}

class _TtsScreenContentState extends State<_TtsScreenContent> {
  late final TextEditingController _textController;

  /// 쓰던 글을 남긴다(안드로이드 점검 221번).
  late final WriteDraftKeeper _keeper;

  late final TtsProvider _tts;
  late final String _accountId;

  /// 목소리를 기억해 둔 음성.
  String? _rememberedFor;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _tts = context.read<TtsProvider>();
    _accountId = context.read<UserProvider?>()?.currentUser?.id ?? '';
    // 글만 남기면 고른 목소리와 만든 음성이 사라져, 같은 소리를 패롯을 들여
    // 다시 만들게 됐다(12-26).
    _keeper = WriteDraftKeeper(
      kind: 'voice',
      accountId: _accountId,
      read: () => _textController.text.trim().isEmpty
          ? null
          : {
              'text': _textController.text,
              'choices': _tts.choices,
              'made': _tts.generatedFilePath,
            },
      restore: _restoreDraft,
    );
    _tts.addListener(_rememberVoice);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openLastVoice());
  }

  /// 지난번에 쓴 목소리로 열고, 그 언어의 목소리 목록을 받는다.
  Future<void> _openLastVoice() async {
    final saved = await loadVoiceChoices(_accountId);
    if (!mounted) return;
    if (saved != null && !_tts.choicesTouched) _tts.applyChoices(saved);
    await _tts.fetchAvailableVoices();
  }

  void _restoreDraft(Map<String, dynamic> draft) {
    if (!mounted) return;
    final language = _tts.language;
    _tts.updateText(draft['text'] as String);
    if (draft['choices'] case final Map<String, dynamic> choices) {
      _tts.applyChoices(choices);
      if (_tts.language != language) unawaited(_tts.fetchAvailableVoices());
    }
    if (draft['made'] case final String path) {
      // 폰이 임시 파일을 치웠으면 글과 목소리만 돌려준다.
      final file = File(path);
      if (!file.existsSync() || file.lengthSync() == 0) return;
      _rememberedFor = path;
      _tts.restoreGenerated(path);
    }
  }

  /// 음성을 만들었으면 그 목소리를 기억한다. 고르기만 한 것은 남기지 않는다.
  void _rememberVoice() {
    final made = _tts.generatedFilePath;
    if (made == null || made == _rememberedFor) return;
    _rememberedFor = made;
    unawaited(saveVoiceChoices(_accountId, _tts.choices));
  }

  @override
  void dispose() {
    _tts.removeListener(_rememberVoice);
    _keeper.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onTextChanged(String text, TtsProvider provider) {
    // ML Kit를 다시 연결할 때까지 사용자가 선택한 TTS 언어를 유지한다.
    provider.updateText(text);
  }

  void _showLanguageSelectionSheet(BuildContext context, TtsProvider provider) {
    showAppSheet(
      context: context,
      builder: (context) => TtsLanguageSelectionSheet(provider: provider),
    );
  }

  void _showVoiceSelectionSheet(BuildContext context, TtsProvider provider) {
    if (provider.availableVoices.isEmpty) {
      provider.fetchAvailableVoices();
    }
    showAppSheet(
      context: context,
      builder: (context) => TtsVoiceSelectionSheet(provider: provider),
    );
  }

  void _showGeminiVoiceSelectionSheet(
      BuildContext context, TtsProvider provider) {
    showAppSheet(
      context: context,
      builder: (context) => TtsGeminiVoiceSelectionSheet(provider: provider),
    );
  }

  void _showGeminiModelSelectionSheet(
      BuildContext context, TtsProvider provider) {
    showAppSheet(
      context: context,
      builder: (context) => TtsGeminiModelSelectionSheet(provider: provider),
    );
  }

  void _showElevenLabsVoiceSelectionSheet(
      BuildContext context, TtsProvider provider) {
    showAppSheet(
      context: context,
      builder: (context) =>
          TtsElevenLabsVoiceSelectionSheet(provider: provider),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedText = context.tokens.textSecondary;
    final provider = context.watch<TtsProvider>();
    // 들을 것이 있거나 만드는 중일 때만 미리 듣기 칸을 둔다.
    final hasPreview =
        provider.isGenerating || provider.generatedFilePath != null;
    context.read<StudioHubProvider?>()?.setWorkCheck(
        'tts',
        () =>
            mounted &&
            (_textController.text.trim().isNotEmpty ||
                provider.generatedFilePath != null),
        onDiscard: _keeper.finish);

    if (_textController.text != provider.text) {
      final newText = provider.text;
      _textController.value = _textController.value.copyWith(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    }

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            24 + kStudioSwitchBarSpace,
          ),
          children: [
            // 앱바 'TTS 생성'과 콘텐츠 제작 첫 화면이 같은 말을 해서 큰 소개
            // 상자(TtsStudioHero)는 없앴다(4차). 스크립트 입력부터 보인다.
            TtsPanel(
              // 앱의 다른 곳은 '글·문장'이라 부른다. '스크립트'는 여기만
              // 쓰던 말이다(5차).
              title: '읽을 글',
              trailing: Text(
                '${provider.text.length} / $maxTtsTextLength',
                key: const ValueKey('tts-length'),
                style: theme.textTheme.labelMedium?.copyWith(
                  // 긴 글을 붙여 넣으면 한도에서 잘린다. 다 찼으면 알아보게.
                  color: provider.text.length >= maxTtsTextLength
                      ? theme.colorScheme.error
                      : mutedText,
                ),
              ),
              child: TextField(
                controller: _textController,
                // 빈 칸이 일곱 줄 높이를 차지해, 흔한 크기의 폰(360×800)에서
                // 맨 아래 '음성 만들기' 단추가 탭 줄에 반쯤 가려졌다(12-28,
                // 에뮬레이터). 네 줄에서 시작하고 적는 대로 열 줄까지 늘어난다.
                minLines: 4,
                maxLines: 10,
                maxLength: maxTtsTextLength,
                onChanged: (val) => _onTextChanged(val, provider),
                decoration: InputDecoration(
                  // 고른 언어의 문장으로 보여 준다. 전에는 영어 목소리를 골라
                  // 둔 채 한국어 문장을 예로 들었다(12-26).
                  hintText: '예: '
                      '${getLanguageByTtsCode(provider.language).previewText}',
                  alignLabelWithHint: true,
                  counterText: '',
                ),
              ),
            ),
            // ElevenLabs·Gemini는 글을 보고 읽는다. 구글만 언어를 따른다.
            if (provider.providerType == TtsProviderType.google)
              _LanguageChips(provider: provider),
            const SizedBox(height: AppSpacing.lg),
            TtsProviderSelector(
              selectedType: provider.providerType,
              onTypeChanged: provider.updateProviderType,
            ),
            const SizedBox(height: AppSpacing.sm),
            // 회사 이름만 셋 있으면 무엇이 다른지 알 수 없다(5차 413).
            Text(
              ttsProviderBlurb(provider.providerType),
              key: const ValueKey('tts-provider-blurb'),
              style: theme.textTheme.bodySmall?.copyWith(color: mutedText),
            ),
            const SizedBox(height: AppSpacing.lg),
            TtsPanel(
              title: '목소리 설정',
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SizeTransition(
                      sizeFactor: animation,
                      axisAlignment: 0.0,
                      child: child,
                    ),
                  );
                },
                child: () {
                  switch (provider.providerType) {
                    case TtsProviderType.google:
                      return Column(
                        key: const ValueKey('google_options'),
                        children: [
                          TtsOptionRow(
                            icon: Icons.language_rounded,
                            title: '언어',
                            value: getLanguageByTtsCode(provider.language)
                                .displayName,
                            accentColor: theme.colorScheme.primary,
                            onTap: () =>
                                _showLanguageSelectionSheet(context, provider),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TtsOptionRow(
                            icon: Icons.record_voice_over_rounded,
                            title: '목소리',
                            value: provider.isLoadingVoices
                                ? '목록 불러오는 중...'
                                : provider.voicesFailed
                                    // 실패해도 '선택 (기본값)'으로 보여
                                    // 목록이 없는 것인지 못 가져온 것인지
                                    // 알 수 없었다(5차).
                                    ? '목록을 불러오지 못했어요'
                                    : (provider.voiceId.isEmpty
                                        ? '기본 목소리'
                                        // 전에는 'en-US-Wavenet-A'가 그대로
                                        // 떴다(5차 412).
                                        : googleVoiceLabel(
                                            provider.voiceId,
                                            ssmlGender: provider.availableVoices
                                                .where((v) =>
                                                    v['name'] ==
                                                    provider.voiceId)
                                                .firstOrNull?['ssmlGender']
                                                ?.toString(),
                                          )),
                            accentColor: theme.colorScheme.primary,
                            onTap: () =>
                                _showVoiceSelectionSheet(context, provider),
                          ),
                          _MoreOptions(children: [
                            TtsSliderPreview(
                              // 범위는 슬라이더가 보여 준다. 제목은 다른
                              // 화면과 같은 '속도'(5차).
                              label: '속도',
                              valueText: speedLabel(provider.speakingRate),
                              value: provider.speakingRate,
                              min: 0.25,
                              max: 4.0,
                              activeColor: theme.colorScheme.primary,
                              onChanged: provider.updateSpeakingRate,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TtsSliderPreview(
                              label: '목소리 높낮이',
                              valueText: provider.pitch > 0
                                  ? '+${provider.pitch.toStringAsFixed(1)}'
                                  : provider.pitch.toStringAsFixed(1),
                              value: provider.pitch,
                              min: -20.0,
                              max: 20.0,
                              activeColor: theme.colorScheme.primary,
                              onChanged: provider.updatePitch,
                            ),
                          ]),
                        ],
                      );
                    case TtsProviderType.elevenlabs:
                      return Column(
                        key: const ValueKey('elevenlabs_options'),
                        children: [
                          TtsOptionRow(
                            icon: Icons.auto_awesome_rounded,
                            title: '모델',
                            value: elevenLabsModels
                                .firstWhere(
                                  (m) =>
                                      m.id ==
                                      (provider.modelId ??
                                          defaultElevenLabsModelId),
                                  orElse: () => elevenLabsModels.first,
                                )
                                .name,
                            accentColor: context.tokens.secondary,
                            onTap: () => showAppSheet(
                              context: context,
                              builder: (context) =>
                                  TtsElevenLabsModelSelectionSheet(
                                      provider: provider),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TtsOptionRow(
                            icon: Icons.record_voice_over_rounded,
                            title: '목소리',
                            // 안 골랐어도 목록을 받았으면 실제로 읽을 목소리의
                            // 이름을 적는다. 목록을 아직 못 받은 채 옛 id를 그대로
                            // 보여 주지 않는다(12-26).
                            value: TtsVoiceCache()
                                    .chosen(provider.voiceId)
                                    ?.shortName ??
                                (provider.voiceId.isEmpty
                                    // 구글 쪽과 같은 말로(5차 412).
                                    ? '기본 목소리'
                                    : '고른 목소리'),
                            accentColor: context.tokens.secondary,
                            onTap: () => _showElevenLabsVoiceSelectionSheet(
                                context, provider),
                          ),
                          _MoreOptions(children: [
                            TtsSliderPreview(
                              // 영어 이름을 괄호로 덧붙이던 것을 뺐다.
                              // 무엇을 바꾸는지로 부른다(5차 411).
                              label: '또박또박 말하기',
                              valueText:
                                  '${(provider.elevenLabsStability * 100).toInt()}%',
                              value: provider.elevenLabsStability,
                              activeColor: context.tokens.secondary,
                              onChanged: provider.updateElevenLabsStability,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TtsSliderPreview(
                              label: '목소리 닮기',
                              valueText:
                                  '${(provider.elevenLabsSimilarityBoost * 100).toInt()}%',
                              value: provider.elevenLabsSimilarityBoost,
                              activeColor: context.tokens.secondary,
                              onChanged:
                                  provider.updateElevenLabsSimilarityBoost,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TtsSliderPreview(
                              label: '감정 살리기',
                              valueText:
                                  '${(provider.elevenLabsStyle * 100).toInt()}%',
                              value: provider.elevenLabsStyle,
                              activeColor: context.tokens.secondary,
                              onChanged: provider.updateElevenLabsStyle,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '또렷하게 키우기',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Switch(
                                  value: provider.elevenLabsUseSpeakerBoost,
                                  activeTrackColor: context.tokens.secondary
                                      .withValues(alpha: 0.5),
                                  activeThumbColor: context.tokens.secondary,
                                  onChanged:
                                      provider.updateElevenLabsUseSpeakerBoost,
                                ),
                              ],
                            ),
                          ]),
                        ],
                      );
                    case TtsProviderType.gemini:
                      return Column(
                        key: const ValueKey('gemini_options'),
                        children: [
                          TtsOptionRow(
                            icon: Icons.auto_awesome_rounded,
                            title: '모델',
                            value: geminiModels
                                .firstWhere(
                                  (m) =>
                                      m.id ==
                                      (provider.modelId ??
                                          defaultGeminiTtsModelId),
                                  orElse: () => geminiModels.first,
                                )
                                .name,
                            accentColor: StudioColors.geminiPurple,
                            isGemini: true,
                            onTap: () => _showGeminiModelSelectionSheet(
                                context, provider),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TtsOptionRow(
                            icon: Icons.record_voice_over_rounded,
                            title: '목소리',
                            value: geminiVoices
                                .firstWhere(
                                  (v) =>
                                      v.id ==
                                      (provider.voiceId.isEmpty
                                          ? 'Aoede'
                                          : provider.voiceId),
                                  orElse: () => geminiVoices.first,
                                )
                                .name,
                            accentColor: StudioColors.geminiPurple,
                            isGemini: true,
                            onTap: () => _showGeminiVoiceSelectionSheet(
                                context, provider),
                          ),
                        ],
                      );
                  }
                }(),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            // 만들기 전에는 '미리 듣기' 머리말과 빈 재생 칸('아직 만든 음성이
            // 없어요')을 두지 않는다(12-28). 들을 것이 없는 칸이 자리를 차지해,
            // 처음 열면 '음성 만들기' 단추가 아래 탭 줄 밑에 깔려 있었다.
            TtsPanel(
              title: hasPreview ? '미리 듣기' : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasPreview) TtsAudioPlayerWidget(provider: provider),
                  if (provider.errorMessage != null) ...[
                    if (hasPreview) const SizedBox(height: AppSpacing.sm),
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                      child: Text(
                        provider.errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                  if (hasPreview || provider.errorMessage != null)
                    const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: context.tokens.primarySubtle,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded,
                                size: 18, color: theme.colorScheme.primary),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              // 적기 전에는 '예상 0 패롯'이라 얼마가 드는지
                              // 알 수 없었다(12-26).
                              provider.text.isEmpty
                                  ? '${provider.charsPerParrot}자에 1 패롯'
                                  : '예상 ${provider.estimatedCost} 패롯',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: context.tokens.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // 모자라면 누른 뒤에야 시트가 떴다. 누르기 전에 알려 준다
                  // (5차, 자동 자막과 같은 말).
                  if (parrotShortfallLine(
                    cost: provider.estimatedCost,
                    coins: context.watch<UserProvider>().coins,
                  )
                      case final short?) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      short,
                      key: const ValueKey('tts-short-line'),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.error),
                    ),
                  ],
                  // 목록을 못 불러와도 만들 수는 있다. 서버가 그 언어의 기본
                  // 목소리를 고른다(contentStudioAi의 defaultVoice). 버튼만
                  // 켜져 있으면 눌러도 되는지 몰라 망설인다(5차).
                  if (provider.voicesFailed) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      ttsDefaultVoiceNotice,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                  // 꺼진 단추 바로 위에 까닭을 적는다(5차 499). 빨강은
                  // '다 썼다'에만 쓰므로 여기는 그냥 안내다.
                  if (!provider.isGenerating && provider.text.trim().isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        ttsNeedsTextMessage,
                        key: const ValueKey('tts-needs-text'),
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    height: 50,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      gradient:
                          provider.providerType == TtsProviderType.gemini &&
                                  !(provider.isGenerating ||
                                      provider.text.trim().isEmpty)
                              ? AppColors.geminiGradient
                              : null,
                    ),
                    child: FilledButton.icon(
                      onPressed:
                          provider.isGenerating || provider.text.trim().isEmpty
                              ? null
                              : () => provider.generateTts(),
                      style: ButtonStyle(
                        backgroundColor:
                            WidgetStateProperty.resolveWith((states) {
                          if (states.contains(WidgetState.disabled)) {
                            return theme.disabledColor.withValues(alpha: 0.1);
                          }
                          if (provider.providerType == TtsProviderType.gemini) {
                            return Colors.transparent;
                          }
                          return provider.providerType == TtsProviderType.google
                              ? theme.colorScheme.primary
                              : context.tokens.secondary;
                        }),
                        shadowColor: provider.providerType ==
                                TtsProviderType.gemini
                            ? const WidgetStatePropertyAll(Colors.transparent)
                            : null,
                      ),
                      icon: provider.isGenerating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white70,
                              ),
                            )
                          : const Icon(Icons.auto_awesome_rounded),
                      // 화면 제목·아래 탭·보관함 추가 시트와 같은 이름으로(5차).
                      label: const Text('음성 만들기'),
                    ),
                  ),
                ],
              ),
            ),
            if (provider.generatedFilePath != null) ...[
              const SizedBox(height: AppSpacing.lg),
              TtsPanel(
                // '생성 결과 관리'는 무엇을 할 수 있는지 말하지 않았다.
                // 다음에 할 일을 이름으로 적는다(5차 411, 사용자 요청).
                title: '만든 음성으로 할 일',
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const ValueKey('tts-make-clip'),
                        onPressed: () {
                          final hubProvider = context.read<StudioHubProvider>();
                          hubProvider.sendAudioToCaptioning(
                              provider.generatedFilePath!);
                        },
                        icon: const Icon(Icons.subtitles_rounded),
                        // 전에는 '자막 생성'이라 눌러도 어디로 가는지 몰랐다.
                        label: const Text('자막 넣어 클립 만들기'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey('tts-save-mp3'),
                        onPressed: () async {
                          try {
                            // 휴대폰은 시스템 저장 창, 데스크톱은 FileSaver
                            // (안드로이드 점검 51번 — tts_download.dart).
                            final saved = await downloadTtsAudio(
                                provider.generatedFilePath!);
                            // 저장 창을 그냥 닫으면 false. 알리지 않는다.
                            if (saved && context.mounted) {
                              showToast('음성 파일을 저장했어요.');
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showToast(userErrorMessage(e,
                                  fallback: saveFailedMessage));
                            }
                          }
                        },
                        icon: const Icon(Icons.save_alt_rounded),
                        // '저장'만으로는 어디에 저장되는지 몰랐다.
                        label: const Text('mp3 파일로 내려받기'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        key: const ValueKey('tts-clear'),
                        onPressed: () => provider.clearGeneratedAudio(),
                        icon: const Icon(Icons.refresh_rounded),
                        // '지우기'는 무엇이 지워지는지 몰랐다. 다시 만들려고
                        // 누르는 자리다.
                        label: const Text('지우고 다시 만들기'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 적은 글이 고른 언어와 다르면 그 언어로 바꾸는 단추(12-26).
///
/// 언어가 영어인 채 한국어 글로 만들면 패롯은 들고 못 쓸 소리가 나왔다. 문장
/// 추가의 '일본어로 바꾸기'와 같은 것이고, 여기는 한국어도 읽는다.
class _LanguageChips extends StatelessWidget {
  const _LanguageChips({required this.provider});

  final TtsProvider provider;

  @override
  Widget build(BuildContext context) {
    final languages =
        ttsLanguagesFor(provider.text, ttsCode: provider.language);
    if (languages.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final language in languages)
            ActionChip(
              key: ValueKey('tts-language-${language.mlKitCode}'),
              avatar: const Icon(Icons.language_rounded),
              label: Text('${language.name}로 바꾸기'),
              onPressed: () {
                provider.updateLanguage(language.ttsCode);
                provider.fetchAvailableVoices();
              },
            ),
        ],
      ),
    );
  }
}

/// 자주 바꾸지 않는 설정을 접어 둔다(5차 411, 사용자 요청).
///
/// 전에는 속도·높낮이·안정성·유사도·스타일·부스트가 모두 펼쳐져 있어서,
/// 글을 쓰고 목소리만 고르면 되는 사람도 슬라이더 여섯 개를 지나야 했다.
class _MoreOptions extends StatelessWidget {
  const _MoreOptions({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      // 접기 줄에 테두리를 두지 않는다.
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: const ValueKey('tts-more-options'),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: AppSpacing.sm),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        // 접고 펴는 줄은 단추라고 적어 줘야 아이폰의 화면 읽기가 단추로 읽는다.
        title: Semantics(
          button: true,
          child: Text(
            '자세한 설정',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: context.tokens.textSecondary,
            ),
          ),
        ),
        children: children,
      ),
    );
  }
}
