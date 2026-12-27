import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';

/// 홈의 언어 고르기 옆. 지금 고르지 않은 언어에 오늘 복습할 것이 있으면 그 수를
/// 보여 주고, 누르면 그 언어로 바꾼다.
///
/// 홈은 고른 언어의 복습만 보여 준다. 영어와 일본어를 같이 배우는 사람은 영어를
/// 보는 동안 일본어 복습이 밀린 것을 알 길이 없었다(손님 눈 목록 38 '제2', 12-26).
class OtherLanguageReviews extends StatefulWidget {
  const OtherLanguageReviews({
    super.key,
    required this.accountId,
    required this.language,
    required this.onPick,
    this.refresh,
  });

  final String accountId;

  /// 지금 고른 언어. 이 언어는 아래 기록 카드가 보여 준다.
  final String language;
  final ValueChanged<String> onPick;

  /// 서버에서 새로 받아 왔을 때 울리는 것. 여기서는 받아 둔 것만 읽어서, 새
  /// 폰에서 처음 켜면 아래 카드가 받아 온 뒤에야 셀 수 있다.
  final Listenable? refresh;

  @override
  State<OtherLanguageReviews> createState() => _OtherLanguageReviewsState();
}

class _OtherLanguageReviewsState extends State<OtherLanguageReviews>
    with NewDayOnResume {
  /// 언어마다 오늘 복습할 문장과 단어를 더한 수.
  Map<String, int> due = const {};
  Timer? _soon;

  late final _changes = Listenable.merge([
    SentenceActivityStore.revision,
    SentenceReviewStore.revision,
    MyWordStore.revision,
    widget.refresh,
  ]);

  @override
  void initState() {
    super.initState();
    _changes.addListener(_loadSoon);
    unawaited(_load());
  }

  @override
  void dispose() {
    _soon?.cancel();
    _changes.removeListener(_loadSoon);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OtherLanguageReviews oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId == widget.accountId) return;
    due = const {};
    unawaited(_load());
  }

  @override
  void onNewDay(DateTime before) => unawaited(_load());

  /// 복습은 한 장마다 알린다. 몰아서 한 번만 센다.
  void _loadSoon() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), () => unawaited(_load()));
  }

  Future<void> _load() async {
    final accountId = widget.accountId;
    try {
      final now = DateTime.now();
      final sentences = SentenceReviewStore.dueSentences(
          await MySentenceStore.loadCached(accountId),
          await SentenceReviewStore.loadAll(accountId),
          now);
      // 세는 곳은 단어 창·홈 카드와 같은 한 곳이다. 따로 세면 숫자가 갈라진다.
      final words = dueFrom(
              words: await MyWordStore.loadCached(accountId),
              reviews: await WordReviewStore.loadAll(accountId),
              now: now)
          .words;
      if (!mounted || accountId != widget.accountId) return;
      final counts = <String, int>{};
      for (final language in [
        for (final s in sentences) s.language,
        for (final w in words) w.language,
      ]) {
        counts[language] = (counts[language] ?? 0) + 1;
      }
      setState(() => due = counts);
    } catch (_) {
      // 못 세면 아무것도 안 보인다. 기록은 언어를 바꾸면 그대로 있다.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final language in availableLearningLanguages)
          if (due[language.label] case final count?
              when language.label != widget.language)
            Semantics(
              container: true,
              button: true,
              label: '${language.label} 오늘 복습 $count개, ${language.label}로 바꾸기',
              child: Material(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: InkWell(
                  onTap: () => widget.onPick(language.label),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(language.flag, style: context.texts.headlineSmall),
                        const SizedBox(width: AppSpacing.sm),
                        Text('복습 $count', style: context.texts.bodyLarge),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
