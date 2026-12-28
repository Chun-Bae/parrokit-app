// 내 문장을 둘러보기에 공유하는 시트(5차 340, 사용자 요청).
//
// 전에는 문장 상세에 들어가거나 목록에서 밀어야만 공유할 수 있었다. 커뮤니티
// 문장 탭의 단추로 바로 고를 수 있게 한다. 묻는 말은 다른 곳과 같은 것을 쓴다
// (`sentence_share_text.dart`).

import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

import 'sentence_collection_preview.dart' show sentencePublishBlockedReason;

/// 내 문장 공유 시트를 연다.
Future<void> showShareMySentenceSheet(
  BuildContext context, {
  SharedSentenceRepository? repository,
}) {
  final user = context.read<UserProvider?>()?.currentUser;
  return showAppSheet<void>(
    context: context,
    builder: (_) => ShareMySentenceSheet(
      accountId: user?.id ?? guestAccountId,
      authorName: user?.displayName ?? '',
      repository: repository,
    ),
  );
}

class ShareMySentenceSheet extends StatefulWidget {
  const ShareMySentenceSheet({
    super.key,
    required this.accountId,
    required this.authorName,
    this.repository,
  });

  final String accountId;
  final String authorName;

  /// 비우면 Firestore를 쓴다. 테스트에서 가짜를 넣는다.
  final SharedSentenceRepository? repository;

  @override
  State<ShareMySentenceSheet> createState() => _ShareMySentenceSheetState();
}

class _ShareMySentenceSheetState extends State<ShareMySentenceSheet> {
  /// 로그인하지 않았으면 공유할 수 없다(공유 문장은 서버에 올라간다).
  bool get _guest =>
      widget.accountId.trim().isEmpty || widget.accountId == guestAccountId;

  List<DefaultConversationSentence> mine = [];
  Set<String> published = {};
  bool loading = true;

  /// 문장을 못 읽은 까닭. 전에는 그때도 '아직 내 문장이 없어요'라고 했다.
  Object? failure;
  final query = TextEditingController();

  /// 문장이 이만큼은 있어야 찾는 칸을 보인다. 그 밑으로는 거의 한눈에 들어온다.
  static const _manySentences = 8;

  /// '공유 중'만 볼 때, 누른 순간 공유 중이던 것. 여기서 내린 문장도 목록에 남아
  /// 있어야 잘못 내린 것을 바로 다시 올릴 수 있다.
  Set<String>? onlyShared;

  SharedSentenceRepository? _repository;
  String? working;

  SharedSentenceRepository? get repository =>
      // 만드는 일은 shared_sentence_repository.dart 한 곳에 있다(반복 112).
      // Firebase가 준비되지 않았으면 그 자리를 비워 둔다.
      _repository ??= sharedSentenceRepositoryOrNull(widget.repository);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sentences = await MySentenceStore.load(widget.accountId);
      final ids = await MySentenceStore.publishedIds(widget.accountId);
      if (!mounted) return;
      setState(() {
        // 남의 문장을 저장한 것은 공유할 수 없다. 전에는 여기에도 '공유'가
        // 있어, 눌러도 처리하지 못했다고만 했다(손님 눈 목록 42 '저3', 12-27).
        mine = [
          for (final s in sentences.reversed)
            if (sentencePublishBlockedReason(
                  sentenceId: s.id,
                  authorId: s.authorId,
                  accountId: widget.accountId,
                  hasRepository: true,
                ) ==
                null)
              s,
        ];
        published = ids;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failure = e;
      });
    }
  }

  /// 알린 글. 시트 맨 위 안내 자리에 적는다(5차 369).
  ///
  /// 전에는 SnackBar로 알렸는데 이 화면은 바텀시트라 시트가 아래를 덮어
  /// 보이지 않았다(368에서 단어 시트로 확인).
  String? note;
  bool noteBad = false;

  void _say(String message, {bool bad = true}) {
    if (!mounted) return;
    setState(() {
      note = message;
      noteBad = bad;
    });
  }

  Future<void> _toggle(DefaultConversationSentence sentence) async {
    final repo = repository;
    if (repo == null) {
      _say('지금은 공유할 수 없어요. 잠시 뒤 다시 해 주세요.');
      return;
    }
    final isPublished = published.contains(sentence.id);
    if (!isPublished && widget.authorName.trim().isEmpty) {
      _say(sentenceShareNeedsNickname);
      return;
    }
    // 공개하기 전에 거를 말과 커뮤니티 약속 동의(애플 1.2).
    if (!isPublished &&
        (!await passCommunityWriteGate(context,
                uid: widget.accountId,
                texts: sharedSentenceTexts(sentence),
                onBlocked: _say) ||
            !mounted)) {
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(sentenceShareTitle(published: isPublished)),
        content: Text(sentenceShareBody(
            published: isPublished, authorName: widget.authorName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(sentenceShareCancelLabel(published: isPublished)),
          ),
          FilledButton(
            key: const ValueKey('share-sentence-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(sentenceShareConfirmLabel(published: isPublished)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => working = sentence.id);
    try {
      if (isPublished) {
        await repo.unpublish(sentenceId: sentence.id);
      } else {
        await repo.publish(
            sentenceId: sentence.id, authorName: widget.authorName);
      }
      if (!mounted) return;
      setState(() {
        working = null;
        if (isPublished) {
          published.remove(sentence.id);
        } else {
          published.add(sentence.id);
        }
      });
      _say(isPublished ? sentenceShareCanceledMessage : sentenceSharedMessage,
          bad: false);
    } on ShareLimitReachedException {
      if (!mounted) return;
      setState(() => working = null);
      _say(sentenceShareLimitMessage(SharedSentenceRepository.dailyShareLimit));
    } catch (e) {
      if (!mounted) return;
      setState(() => working = null);
      _say(sentenceShareFailedMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sharing = {
      for (final s in mine)
        if (published.contains(s.id)) s.id
    };
    final pool = [
      for (final s in mine)
        if (onlyShared?.contains(s.id) ?? true) s
    ];
    final shown = searchTyping(
            query.text,
            (has) => [
                  for (final s in pool)
                    if (has(s.text) || has(s.translation)) s
                ],
            isEmpty: (found) => found.isEmpty) ??
        pool;
    final line = note ?? (_guest ? sentenceShareNeedsLogin : null);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: SheetSearchLayout(
          fill: false,
          headGap: 12,
          head: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(shareMySentenceLabel,
                  style: context.texts.titleLarge
                      .copyWith(fontWeight: FontWeight.w900)),
              // 전에는 늘 "고른 문장이 둘러보기에 올라가요. 언제든 다시 눌러 내릴 수
              // 있어요."가 적혀 있었다. '공유'를 누르면 뜨는 창이 같은 말을 더
              // 자세히 한다(12-28). 알릴 것(로그인, 결과, 못 한 까닭)이 있을 때만
              // 이 줄이 생긴다.
              if (line != null) ...[
                const SizedBox(height: 4),
                Text(line,
                    key: const ValueKey('share-sheet-note'),
                    style: context.texts.bodySmall.copyWith(
                        color: note != null
                            ? (noteBad ? colors.error : context.tokens.primary)
                            : colors.error)),
              ],
            ],
          ),
          field: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (mine.length > _manySentences)
                TextField(
                  key: const ValueKey('share-search'),
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: '문장 검색',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '지우기',
                            onPressed: () => setState(query.clear),
                            icon: const Icon(Icons.close_rounded),
                          ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              // 전에는 내 문장 수백 개를 다 내려 봐야 무엇을 공유했는지 알았다.
              if (sharing.isNotEmpty || onlyShared != null)
                FilterChip(
                  key: const ValueKey('share-only-shared'),
                  label: Text('공유 중 ${sharing.length}개'),
                  selected: onlyShared != null,
                  onSelected: (value) =>
                      setState(() => onlyShared = value ? sharing : null),
                ),
            ],
          ),
          results: SizedBox(
            height: isSideBySide(context)
                ? null
                : MediaQuery.sizeOf(context).height * 0.5,
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : failure != null
                    ? LoadFailedState(
                        offline: looksOffline(failure!),
                        onRetry: () {
                          setState(() {
                            loading = true;
                            failure = null;
                          });
                          _load();
                        })
                    : shown.isEmpty
                        ? Center(
                            child: Text(
                                mine.isEmpty
                                    ? '아직 내 문장이 없어요. 먼저 문장을 추가해 보세요.'
                                    : '검색 결과가 없어요.',
                                style: context.texts.bodyMedium
                                    .copyWith(color: colors.onSurfaceVariant)),
                          )
                        : ListView.separated(
                            itemCount: shown.length,
                            separatorBuilder: (_, __) => Divider(
                                height: 1, color: colors.outlineVariant),
                            itemBuilder: (context, index) =>
                                _row(context, shown[index]),
                          ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, DefaultConversationSentence sentence) =>
      ListTile(
        key: ValueKey('share-pick-${sentence.id}'),
        contentPadding: EdgeInsets.zero,
        title: Text(sentence.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                context.texts.bodyLarge.copyWith(fontWeight: FontWeight.w700)),
        // 둘러보기는 언어별로 보여 주므로 어떤 언어로 올라가는지 함께
        // 적는다(5차 341). 뜻을 안 적은 문장은 '영어 · '처럼 가운뎃점만 남았다.
        subtitle: Text(
            [
              sentence.language,
              if (sentence.translation.trim().isNotEmpty) sentence.translation,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        trailing: working == sentence.id
            ? const SizedBox.square(
                dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : published.contains(sentence.id)
                ? TextButton(
                    onPressed: () => _toggle(sentence),
                    child: const Text('공유 중'),
                  )
                : FilledButton.tonal(
                    // 게스트는 눌러도 안 되니 꺼 둔다. 까닭은 위 줄에 적혀
                    // 있다(5차 346).
                    onPressed: _guest ? null : () => _toggle(sentence),
                    child: const Text('공유'),
                  ),
      );
}
