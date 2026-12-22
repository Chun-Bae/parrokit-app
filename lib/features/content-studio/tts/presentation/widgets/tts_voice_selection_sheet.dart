import 'package:parrokit/features/content-studio/tts/presentation/tts_error_text.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:just_audio/just_audio.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_google_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

/// 커스텀 큐레이션 대상 등급(Standard/WaveNet)에 속하는 구글 보이스 1개.
class _GoogleVoiceEntry {
  const _GoogleVoiceEntry({
    required this.voiceId,
    required this.tier,
    required this.gender,
  });

  final String voiceId;
  final String tier;
  final String gender;
}

/// 미리듣기를 못 들려줄 때 쓰는 말.
const String voicePreviewFailed = '미리듣기를 재생하지 못했어요.';

class TtsVoiceSelectionSheet extends StatefulWidget {
  const TtsVoiceSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  State<TtsVoiceSelectionSheet> createState() => _TtsVoiceSelectionSheetState();
}

class _TtsVoiceSelectionSheetState extends State<TtsVoiceSelectionSheet> {
  List<_GoogleVoiceEntry> _entries = [];
  String? _selectedTier;
  String? _selectedGender;

  late final AudioPlayer _previewPlayer;
  String? _previewLoadingVoiceId;
  String? _previewPlayingVoiceId;

  @override
  void initState() {
    super.initState();
    _previewPlayer = AudioPlayer();
    _previewPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ProcessingState.completed) {
        setState(() => _previewPlayingVoiceId = null);
      }
    });
    _parseVoices();
    _initSelection();
    // 시트는 provider를 보기만 하고 듣지는 않았다. 목록을 다 읽어도,
    // '다시 시도'로 다시 읽어도 시트가 그대로였다(5차 395).
    widget.provider.addListener(_onProviderChanged);
  }

  /// 목록이 들어오면 다시 그리고 고른 값을 맞춘다.
  void _onProviderChanged() {
    if (!mounted) return;
    setState(() {
      _parseVoices();
      _initSelection();
    });
  }

  @override
  void didUpdateWidget(covariant TtsVoiceSelectionSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider.availableVoices != oldWidget.provider.availableVoices) {
      _parseVoices();
      _initSelection();
    }
  }

  @override
  void dispose() {
    widget.provider.removeListener(_onProviderChanged);
    _previewPlayer.dispose();
    super.dispose();
  }

  void _parseVoices() {
    final curatedTierIds = googleModels.map((m) => m.id).toSet();
    _entries = widget.provider.availableVoices
        .map((v) {
          final name = (v['name'] ?? '').toString();
          final parts = name.split('-');
          if (parts.length < 2) return null;
          final tier = parts[parts.length - 2];
          if (!curatedTierIds.contains(tier)) return null;
          return _GoogleVoiceEntry(
            voiceId: name,
            tier: tier,
            gender: (v['ssmlGender'] ?? '').toString(),
          );
        })
        .whereType<_GoogleVoiceEntry>()
        .toList()
      ..sort((a, b) => a.voiceId.compareTo(b.voiceId));
  }

  List<String> _tiersInOrder() {
    final available = _entries.map((e) => e.tier).toSet();
    return googleModels.map((m) => m.id).where(available.contains).toList();
  }

  List<String> _gendersFor(String tier) {
    final genders = _entries
        .where((e) => e.tier == tier)
        .map((e) => e.gender)
        .toSet()
        .toList();
    genders.sort();
    return genders;
  }

  List<_GoogleVoiceEntry> _candidatesFor(String tier, String gender) {
    return _entries.where((e) => e.tier == tier && e.gender == gender).toList();
  }

  void _initSelection() {
    final tiers = _tiersInOrder();
    if (tiers.isEmpty) {
      _selectedTier = null;
      _selectedGender = null;
      return;
    }

    final currentVoice = widget.provider.voiceId;
    final currentEntry =
        _entries.where((e) => e.voiceId == currentVoice).firstOrNull;

    _selectedTier = currentEntry?.tier ?? tiers.first;
    final genders = _gendersFor(_selectedTier!);
    _selectedGender =
        currentEntry?.gender ?? (genders.isNotEmpty ? genders.first : null);
  }

  void _selectTier(String tier) {
    setState(() {
      _selectedTier = tier;
      final genders = _gendersFor(tier);
      _selectedGender = genders.isNotEmpty ? genders.first : null;
    });
  }

  void _selectGender(String gender) {
    setState(() => _selectedGender = gender);
  }

  /// 미리듣기가 안 될 때 시트 안에 적는 말. 비어 있으면 아무것도 적지 않는다.
  String? _previewError;

  Future<void> _onPreviewTap(String voiceId) async {
    if (_previewPlayingVoiceId == voiceId) {
      await _previewPlayer.pause();
      if (mounted) setState(() => _previewPlayingVoiceId = null);
      return;
    }

    setState(() => _previewLoadingVoiceId = voiceId);
    final path = await widget.provider.previewGoogleVoice(voiceId);
    if (!mounted) return;

    // 재생 버튼은 "그 보이스가 로딩 중일 때"만 꺼진다. 그래서 A를 누른 뒤
    // 바로 B를 누를 수 있고, 두 생성이 겹친다. A가 늦게 끝나면 B가 재생 중
    // 표시된 채로 A 음성이 나온다. 기다리는 동안 다른 보이스를 눌렀으면
    // 이 결과는 버린다.
    if (_previewLoadingVoiceId != voiceId) return;

    setState(() => _previewLoadingVoiceId = null);

    if (path == null) {
      // 토스트는 시트 뒤에 깔려 보이지 않았다. 시트 안에 적는다(5차 391).
      setState(() => _previewError = voicePreviewFailed);
      return;
    }
    setState(() => _previewError = null);

    await _previewPlayer.setFilePath(path);
    // 이어 듣던 클립이 있으면 멈춘다. 둘이 겹쳐 울리지 않게(5차).
    await AudioFocus.instance.claim();
    await _previewPlayer.play();
    if (mounted) setState(() => _previewPlayingVoiceId = voiceId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedText = context.tokens.textSecondary;

    final tiers = _tiersInOrder();
    final genders =
        _selectedTier == null ? <String>[] : _gendersFor(_selectedTier!);
    final candidates = (_selectedTier == null || _selectedGender == null)
        ? <_GoogleVoiceEntry>[]
        : _candidatesFor(_selectedTier!, _selectedGender!);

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
            if (_previewError case final message?)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
                child: Text(
                  message,
                  key: const ValueKey('voice-preview-error'),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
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
            else if (tiers.isEmpty)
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
              // 영어 이름을 괄호로 덧붙이지 않는다(5차 412).
              _SectionLabel(text: '목소리 종류', mutedColor: mutedText),
              const SizedBox(height: AppSpacing.sm),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: tiers.map((tier) {
                    final model = googleModels.firstWhere((m) => m.id == tier);
                    final isSelected = _selectedTier == tier;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _ModelChoiceTile(
                        name: model.name,
                        description: model.description,
                        isSelected: isSelected,
                        onTap: () => _selectTier(tier),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _SectionLabel(text: '성별', mutedColor: mutedText),
              const SizedBox(height: AppSpacing.sm),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Wrap(
                  spacing: AppSpacing.sm,
                  children: genders.map((gender) {
                    final isSelected = _selectedGender == gender;
                    return ChoiceChip(
                      label: Text(googleGenderLabel(gender)),
                      selected: isSelected,
                      onSelected: (_) => _selectGender(gender),
                      selectedColor:
                          theme.colorScheme.primary.withValues(alpha: 0.15),
                      labelStyle: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected
                            ? theme.colorScheme.primary
                            : context.tokens.textPrimary,
                      ),
                      side: isSelected
                          ? BorderSide(color: theme.colorScheme.primary)
                          : null,
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _SectionLabel(text: '목소리', mutedColor: mutedText),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: candidates.isEmpty
                    ? Center(
                        child: Text(
                          '그 조합의 목소리가 없어요.',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: mutedText),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md),
                        itemCount: candidates.length,
                        itemBuilder: (context, index) {
                          final entry = candidates[index];
                          final isSelected =
                              widget.provider.voiceId == entry.voiceId;
                          final isLoading =
                              _previewLoadingVoiceId == entry.voiceId;
                          final isPlaying =
                              _previewPlayingVoiceId == entry.voiceId;

                          return ListTile(
                            title: Text(
                              // '목소리 1, 2, 3…'은 무엇인지 말해 주지
                              // 않는다. 성별과 끝 글자로 부른다(5차 412).
                              googleVoiceLabel(entry.voiceId,
                                  ssmlGender: entry.gender),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                            leading: IconButton(
                              tooltip: '목소리 미리 듣기',
                              onPressed: isLoading
                                  ? null
                                  : () => _onPreviewTap(entry.voiceId),
                              icon: isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : Icon(
                                      isPlaying
                                          ? Icons.pause_circle_filled_rounded
                                          : Icons.play_circle_fill_rounded,
                                    ),
                              color: theme.colorScheme.primary,
                            ),
                            trailing: isSelected
                                ? Icon(Icons.check_circle_rounded,
                                    color: theme.colorScheme.primary)
                                : null,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            onTap: () {
                              widget.provider.updateVoiceId(entry.voiceId);
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, required this.mutedColor});

  final String text;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: mutedColor,
            ),
      ),
    );
  }
}

class _ModelChoiceTile extends StatelessWidget {
  const _ModelChoiceTile({
    required this.name,
    required this.description,
    required this.isSelected,
    required this.onTap,
  });

  final String name;
  final String description;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.1)
              : (isDark
                  ? context.tokens.surfaceContainerHigh
                  : context.tokens.surfaceContainer),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: isSelected ? theme.colorScheme.primary : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isSelected ? theme.colorScheme.primary : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: context.tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle_rounded,
                  color: theme.colorScheme.primary, size: 20),
          ],
        ),
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
