import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/starter_sentences.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 처음 온 사람에게 첫 문장을 고르게 한다(사용자 요청 2026-12-25).
///
/// 전에는 로그인하면 바로 빈 보관함이었고, 홈이 처음 띄우는 것은 자막 정확도와
/// 백업 주의 글이었다. 이제 언어를 고르고 문장 몇 개를 담으면 앵무새가 바로 말한다.

/// 이 계정에 고르기 창을 띄운 적이 있는지.
String _offeredKey(String accountId) =>
    'parrokit.home.starter_offered.v1.$accountId';

/// 문장이 하나도 없는 계정이면 창을 한 번 띄운다.
///
/// 띄웠으면 고른 언어(그대로 닫았으면 [language])를, 띄우지 않았으면 null을
/// 돌려준다. 문장이 있는지 서버에 확인하지 못하면 띄우지 않고 다음에 다시 본다 -
/// 쓰던 사람이 새 폰에서 인터넷 없이 켰을 때 처음 온 사람으로 보면 안 된다.
Future<String?> offerStarterSentences(
  BuildContext context, {
  required String accountId,
  required String language,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_offeredKey(accountId)) ?? false) return null;
  final empty = await MySentenceStore.confirmedEmpty(accountId);
  if (empty == null) return null;
  await prefs.setBool(_offeredKey(accountId), true);
  if (!empty || !context.mounted) return null;
  return await openStarterSentences(context,
          accountId: accountId, language: language) ??
      language;
}

/// 이 창을 여는 단추의 이름(보관함 문장 탭, 학습하기).
const String firstSentencesLabel = '첫 문장 고르기';

/// 첫 문장 고르기 창을 연다. 담았으면 고른 언어를, 아니면 null을 돌려준다.
Future<String?> openStarterSentences(
  BuildContext context, {
  required String accountId,
  required String language,
}) =>
    showAppSheet<String>(
      context: context,
      builder: (_) =>
          StarterSentencesSheet(accountId: accountId, language: language),
    );

/// 창을 열었을 때 미리 골라 두는 수. 바로 '담고 시작'만 눌러도 된다.
const int starterPreselected = 3;

class StarterSentencesSheet extends StatefulWidget {
  const StarterSentencesSheet({
    super.key,
    required this.accountId,
    required this.language,
  });

  final String accountId;
  final String language;

  @override
  State<StarterSentencesSheet> createState() => _StarterSentencesSheetState();
}

class _StarterSentencesSheetState extends State<StarterSentencesSheet> {
  late String _language = learningLanguageFor(widget.language).label;
  late List<DefaultConversationSentence> _sentences;
  late Set<String> _picked;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _sentences = starterSentencesFor(_language);
    _picked = {for (final s in _sentences.take(starterPreselected)) s.id};
  }

  void _changeLanguage(String language) {
    if (language == _language || _saving) return;
    setState(() {
      _language = language;
      _failed = false;
      _load();
    });
  }

  void _toggle(String id) {
    if (_saving) return;
    setState(() {
      if (!_picked.remove(id)) _picked.add(id);
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await MySentenceStore.addMany(widget.accountId, [
        for (final s in _sentences)
          if (_picked.contains(s.id)) s,
      ]);
      if (mounted) Navigator.of(context).pop(_language);
    } catch (error) {
      AppLogger.w('[Starter] 첫 문장을 담지 못함: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        // 가로로 눕힌 폰은 낮아서, 위아래로 쌓으면 고를 문장이 하나도 안 보였다
        // (손님 눈 목록 20 '셔', 12-25). 그때는 문장을 오른쪽에 둔다.
        child: isShortScreen(context)
            ? Row(children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(child: SingleChildScrollView(child: _head())),
                      ..._foot(),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(child: _list()),
              ])
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _head(),
                  const SizedBox(height: AppSpacing.sm),
                  Flexible(child: _list()),
                  ..._foot(),
                ],
              ),
      ),
    );
  }

  /// 제목, 이 앱으로 하는 일 셋, 언어.
  Widget _head() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('첫 문장을 골라 보세요',
              key: const ValueKey('starter-title'),
              style: context.texts.titleLarge),
          const SizedBox(height: AppSpacing.lg),
          // 글로 풀지 않고 차례만 보인다.
          const Row(children: [
            Expanded(child: _Step(Icons.format_quote_rounded, '문장 담기')),
            _StepArrow(),
            Expanded(child: _Step(Icons.mic_rounded, '따라 말하기')),
            _StepArrow(),
            Expanded(child: _Step(Icons.style_rounded, '복습')),
          ]),
          const SizedBox(height: AppSpacing.lg),
          // 늘 한 줄이다. 좁은 폰에 큰 글씨면 두 줄로 꺾여 고를 문장이 둘밖에 안
          // 보였다(손님 눈 목록 18 '펴', 12-25).
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final language in availableLearningLanguages) ...[
                if (language != availableLearningLanguages.first)
                  const SizedBox(width: AppSpacing.sm),
                ChoiceChip(
                  key: ValueKey('starter-language-${language.code}'),
                  label: Text('${language.flag} ${language.label}'),
                  selected: language.label == _language,
                  showCheckmark: false,
                  onSelected: (_) => _changeLanguage(language.label),
                ),
              ],
            ]),
          ),
        ],
      );

  Widget _list() => ListView(
        key: const ValueKey('starter-list'),
        shrinkWrap: true,
        children: [
          for (final sentence in _sentences)
            CheckboxListTile(
              key: ValueKey(sentence.id),
              value: _picked.contains(sentence.id),
              onChanged: (_) => _toggle(sentence.id),
              title: Text(sentence.text),
              subtitle: Text(sentence.translation),
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md)),
            ),
        ],
      );

  /// 실패한 까닭과 단추 둘.
  List<Widget> _foot() => [
        if (_failed) ...[
          const SizedBox(height: AppSpacing.sm),
          // 화면 읽기로 쓰는 사람에게도 바로 알린다. 전에는 글만 떠서, 담긴 줄
          // 알고 기다리게 됐다(손님 눈 목록 19 '랴', 12-25).
          Semantics(
            liveRegion: true,
            child: Text('담지 못했어요. 다시 눌러 주세요.',
                key: const ValueKey('starter-failed'),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall
                    .copyWith(color: Theme.of(context).colorScheme.error)),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey('starter-save'),
          onPressed:
              _picked.isEmpty || _saving ? null : () => unawaited(_save()),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Text('${_picked.length}개 담고 시작'),
        ),
        const SizedBox(height: 4),
        TextButton(
          key: const ValueKey('starter-skip'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('건너뛰기'),
        ),
      ];
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(children: [
      Icon(icon, size: 28, color: colors.primary),
      const SizedBox(height: 6),
      FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label,
              style:
                  context.texts.labelLarge.copyWith(color: colors.onSurface))),
    ]);
  }
}

class _StepArrow extends StatelessWidget {
  const _StepArrow();

  @override
  Widget build(BuildContext context) => Icon(Icons.chevron_right_rounded,
      color: Theme.of(context).colorScheme.outline);
}
