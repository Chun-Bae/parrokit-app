import 'package:flutter/material.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/db_clip_segment_source.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_places.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import 'package:provider/provider.dart';

import 'clip_sentence_matches_section.dart' show openClipLineFromSheet;
import 'sentence_collection_preview.dart' show showSentenceDetails;

/// 단어 상세에서 그 단어가 나온 내 문장과 클립 자막 줄을 보이고, 누르면 그리로
/// 가는 구역. 나온 곳이 없으면 아무것도 보이지 않는다.
class WordPlacesSection extends StatefulWidget {
  const WordPlacesSection({
    super.key,
    required this.word,
    required this.accountId,
    this.loadSentences,
    this.lineSource,
    this.initialShown,
    this.revealLine,
    this.onBackFromClip,
  });

  final MyWord word;
  final String accountId;

  /// 클립을 보고 돌아와 다시 띄울 때, 그때 펴 둔 줄 수. 있으면 그만큼 펴고
  /// 이 구역이 보이게 내린다.
  final int? initialShown;

  /// 다시 띄울 때 보이게 내릴 줄(방금 보고 온 클립의 줄). 없으면 구역 머리가
  /// 보이게 내린다.
  final ClipSegmentRef? revealLine;

  /// 자막 줄의 클립을 보고 돌아왔을 때 부른다(그때 펴 둔 줄 수와 그 줄을
  /// 넘긴다). 이 구역이 든 창은 클립을 열 때 닫히므로, 부르는 쪽이 창을 다시
  /// 띄운다.
  final void Function(int shown, ClipSegmentRef line)? onBackFromClip;

  /// 테스트에서 넣는 자리. 비우면 내 문장과 기기 클립 DB에서 읽는다.
  final Future<List<DefaultConversationSentence>> Function()? loadSentences;
  final ClipSegmentSource? lineSource;

  /// 처음에 보일 줄 수와, '더 보기'를 누를 때마다 더할 수.
  static const firstCount = 3;
  static const moreCount = 20;

  @override
  State<WordPlacesSection> createState() => _WordPlacesSectionState();
}

class _WordPlacesSectionState extends State<WordPlacesSection> {
  WordPlaces _places = const WordPlaces();
  late int _shown = widget.initialShown ?? WordPlacesSection.firstCount;

  /// 늦게 끝난 앞의 찾기가 뒤의 것을 덮지 않게 센다.
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(WordPlacesSection old) {
    super.didUpdateWidget(old);
    if (old.word.word != widget.word.word ||
        old.word.language != widget.word.language) {
      _shown = WordPlacesSection.firstCount;
      _find();
    }
  }

  Future<List<ClipSegmentRef>> _lines() async {
    final given = widget.lineSource;
    if (given != null) return given.loadSegments();
    final db = context.read<AppDatabase?>();
    final clips = context.read<ClipProvider?>();
    if (db == null || clips == null) return const [];
    return DbClipSegmentSource(db, clips.service.getAllVisibleClips)
        .loadSegments();
  }

  Future<void> _find() async {
    final asked = ++_asked;
    // 한쪽을 못 읽어도 다른 쪽은 보인다.
    final lines = _lines().catchError((_) => <ClipSegmentRef>[]);
    final sentences = (widget.loadSentences ??
            () => MySentenceStore.loadSoon(widget.accountId))()
        .catchError((_) => <DefaultConversationSentence>[]);
    final places = await findWordPlaces(widget.word,
        sentences: await sentences, lines: await lines);
    if (!mounted || asked != _asked) return;
    setState(() => _places = places);
    // 클립을 보고 돌아온 때는 보던 자리가 보이게 내린다.
    if (widget.initialShown != null && !_revealed && places.length > 0) {
      _revealed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // 보고 온 줄이 있으면 그 줄이 가운데쯤 오게, 없으면 구역 머리가 위에
        // 오게 내린다.
        final line = _revealKey.currentContext;
        Scrollable.ensureVisible(line ?? context,
            alignment: line == null ? 0 : 0.4);
      });
    }
  }

  bool _revealed = false;
  final _revealKey = GlobalKey();

  bool _isRevealLine(ClipSegmentRef line) {
    final target = widget.revealLine;
    return target != null &&
        target.clipId == line.clipId &&
        target.startMs == line.startMs;
  }

  Future<void> _openSentence(DefaultConversationSentence sentence) async {
    await showSentenceDetails(context,
        sentence: sentence, accountId: widget.accountId);
    // 상세에서 고치거나 지웠을 수 있다.
    if (mounted) await _find();
  }

  @override
  Widget build(BuildContext context) {
    final total = _places.length;
    if (total == 0) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final muted =
        context.texts.bodySmall.copyWith(color: colors.onSurfaceVariant);
    final rest = total - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text('나온 문장·클립 $total',
            key: const ValueKey('word-places-title'), style: muted),
        for (final sentence in _places.sentences.take(_shown))
          _PlaceTile(
            key: ValueKey('word-place-${sentence.id}'),
            icon: Icons.format_quote_rounded,
            text: sentence.text,
            note: sentence.translation,
            onTap: () => _openSentence(sentence),
          ),
        for (final line in _places.lines
            .take((_shown - _places.sentences.length).clamp(0, _shown)))
          _PlaceTile(
            key: _isRevealLine(line)
                ? _revealKey
                : ValueKey('word-place-${line.clipId}-${line.startMs}'),
            icon: Icons.play_circle_outline_rounded,
            text: line.original,
            note: '${line.clipTitle} · ${clipClock(line.startMs)}',
            // 클립을 보고 뒤로 누르면 이 창으로 돌아온다. 전에는 보관함이 나와
            // 단어를 다시 열고 줄을 다시 찾아야 했다(12-28).
            onTap: () {
              final back = widget.onBackFromClip;
              final shown = _shown;
              openClipLineFromSheet(context, line,
                  onBack: back == null ? null : () => back(shown, line));
            },
          ),
        if (rest > 0)
          TextButton(
            key: const ValueKey('word-places-more'),
            onPressed: () =>
                setState(() => _shown += WordPlacesSection.moreCount),
            child: Text('더 보기 $rest'),
          ),
      ],
    );
  }
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    super.key,
    required this.icon,
    required this.text,
    required this.note,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      minLeadingWidth: 24,
      horizontalTitleGap: 10,
      leading: Icon(icon, color: colors.primary, size: 22),
      onTap: onTap,
      title: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: note.isEmpty
          ? null
          : Text(note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.bodySmall
                  .copyWith(color: colors.onSurfaceVariant)),
    );
  }
}
