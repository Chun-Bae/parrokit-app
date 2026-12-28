import 'package:parrokit/core/content/typed_tags.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/db_clip_segment_source.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_tagging.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/collection/library/presentation/folder_tree.dart';
import 'package:parrokit/data/local/app_database.dart';

import 'widgets/sentence_collection_preview.dart';
import 'widgets/word_collection_preview.dart';

/// 검색이 어디를 뒤지는지(5차 485).
///
/// 전에는 빈 칸일 때만 적고 있었다. 결과가 하나도 없을 때는 '검색 결과가 없어요.'
/// 한 줄뿐이라, 무엇을 더 해 볼지도 어디까지 찾은 것인지도 알 수 없었다.
/// 커뮤니티 글은 여기서 찾지 않는데 그것도 알 길이 없었다.
const String librarySearchScopeHint = '내 문장·메모·단어와 클립의 제목·폴더·태그·자막에서 찾아요.';

/// 결과가 하나도 없을 때 아래에 덧붙이는 줄.
const String librarySearchNoResultHint = '다른 말로 찾아보세요. $librarySearchScopeHint';

/// 보관함 검색이 찾는 대상. 화면을 열 때 한 번 읽어 두고, 글자를 칠 때마다
/// 메모리에서 거른다.
class LibrarySearchData {
  const LibrarySearchData({
    this.sentences = const [],
    this.words = const [],
    this.clips = const [],
    this.segments = const [],
    this.folders = const {},
    this.tags = const {},
    this.memos = const {},
  });

  final List<DefaultConversationSentence> sentences;

  /// 문장 id → 상세에 적어 둔 메모.
  final Map<String, String> memos;
  final List<MyWord> words;

  /// (클립 id, 제목)
  final List<(int, String)> clips;

  /// 클립 id → 들어 있는 폴더('여행/일본').
  final Map<int, String> folders;

  /// 클립 id → 붙인 태그.
  final Map<int, List<String>> tags;
  final List<ClipSegmentRef> segments;

  LibrarySearchData withMemos(Map<String, String> memos) => LibrarySearchData(
        sentences: sentences,
        words: words,
        clips: clips,
        segments: segments,
        folders: folders,
        tags: tags,
        memos: memos,
      );
}

/// 찾은 클립 하나. 제목이 맞으면 [line]은 비어 있고, 폴더·태그·자막이 맞으면
/// 맞은 그것.
class LibraryClipHit {
  const LibraryClipHit({
    required this.clipId,
    required this.title,
    this.line,
    this.segment,
  });

  final int clipId;
  final String title;
  final String? line;

  /// 자막이 맞았으면 그 줄(0부터). 플레이어를 이 줄에서 연다.
  final int? segment;
}

class LibrarySearchResults {
  const LibrarySearchResults({
    this.sentences = const [],
    this.words = const [],
    this.clips = const [],
    this.memoLines = const {},
    this.moreSentences = false,
    this.moreWords = false,
    this.moreClips = false,
  });

  final List<DefaultConversationSentence> sentences;
  final List<MyWord> words;
  final List<LibraryClipHit> clips;

  /// 메모만 맞은 문장의 id → 보여 줄 메모.
  final Map<String, String> memoLines;

  /// [limit]보다 많이 맞아서 잘랐는지. 화면에 '20+'로 보인다.
  final bool moreSentences;
  final bool moreWords;
  final bool moreClips;

  bool get isEmpty => sentences.isEmpty && words.isEmpty && clips.isEmpty;
}

/// 찾은 말이 든 줄. 길면 찾은 말 가까이에서 시작한다. 앞에서부터 보이면 줄이
/// 잘려, 왜 나왔는지 알 수 없다.
String? _memoHit(String memo, bool Function(String text) has) {
  final line = memo.split('\n').where(has).firstOrNull ??
      (has(memo) ? memo.replaceAll(RegExp(r'\s+'), ' ') : null);
  if (line == null || line.length <= 40) return line?.trim();
  final words = line.trim().split(RegExp(r'\s+'));
  var start = 0;
  while (start + 1 < words.length && has(words.sublist(start + 1).join(' '))) {
    start++;
  }
  start = start < 3 ? 0 : start - 2;
  return '${start == 0 ? '' : '…'}${words.sublist(start).join(' ')}';
}

/// [query]가 들어 있는 내 문장(문장·뜻·발음·메모), 내 단어(단어·뜻·예문),
/// 클립(제목·폴더·태그·자막 원문·해석)을 종류마다 [limit]개까지 찾는다. 대소문자,
/// 띄어쓰기, 문장 부호는 안 본다([searchMatcher]). 치는 중인 한글도 찾는다
/// ([searchTyping]).
LibrarySearchResults searchLibrary(
  String query,
  LibrarySearchData data, {
  int limit = 20,
}) =>
    searchTyping(query, (has) => _searchLibrary(has, data, limit),
        isEmpty: (r) => r.isEmpty) ??
    const LibrarySearchResults();

LibrarySearchResults _searchLibrary(
  bool Function(String text) has,
  LibrarySearchData data,
  int limit,
) {
  bool inSentence(DefaultConversationSentence s) =>
      has(s.text) || has(s.translation) || has(s.pronunciation);
  // 보관함 탭과 같이 최근에 넣은 것이 먼저다. 저장된 차례(옛것부터)로 두면 방금
  // 넣은 문장이 맨 끝에 나오고, 맞는 것이 limit개를 넘으면 아예 안 보였다
  // (군더더기 덜기, 12-28). 문장이 맞은 것이 뜻·발음만 맞은 것보다 먼저다.
  final newestSentences = data.sentences.reversed.toList();
  final sentences = [
    ...newestSentences.where((s) => has(s.text)),
    ...newestSentences.where((s) => !has(s.text) && inSentence(s)),
  ].take(limit + 1).toList();
  // 메모만 맞은 것은 뒤에 둔다. 찾는 문장이 메모에 밀리지 않는다.
  final memoLines = <String, String>{};
  for (final s in data.memos.isEmpty
      ? const <DefaultConversationSentence>[]
      : newestSentences) {
    if (sentences.length > limit) break;
    final memo = data.memos[s.id];
    if (memo == null || inSentence(s)) continue;
    final line = _memoHit(memo, has);
    if (line == null) continue;
    sentences.add(s);
    memoLines[s.id] = line;
  }
  // 단어가 맞은 것, 뜻이 맞은 것, 예문이 맞은 것 차례다. 섞어 두면 찾는 단어가
  // 예문에만 그 말이 든 단어들 뒤로 밀렸다(손님 눈 목록 41 '거3', 12-27). 단어가
  // 맞은 것끼리는 짧은 것(찾은 말에 가까운 것)이 먼저다 - go가 good·ago보다 앞.
  // 길이가 같으면, 그리고 뜻·예문으로 맞은 것끼리는 최근에 넣은 것이 먼저다
  // (문장과 같다, 12-28).
  final newestWords = data.words.reversed.toList();
  final named = [
    for (final (index, w) in newestWords.indexed)
      if (has(w.word)) (index, w),
  ]..sort((a, b) {
      final byLength = a.$2.word.length.compareTo(b.$2.word.length);
      return byLength != 0 ? byLength : a.$1.compareTo(b.$1);
    });
  final words = [
    for (final (_, w) in named) w,
    for (final part in [
      (MyWord w) => !has(w.word) && has(w.meaning),
      // 예문은 여러 개일 수 있다(5차). 첫 예문만 보면 뒤 예문으로 못 찾는다.
      (MyWord w) =>
          !has(w.word) &&
          !has(w.meaning) &&
          w.examples.any((e) => has(e.text) || has(e.translation)),
    ])
      ...newestWords.where(part).take(limit + 1),
  ].take(limit + 1).toList();

  final clips = <LibraryClipHit>[];
  final seen = <int>{};
  for (final (id, title) in data.clips) {
    if (clips.length > limit) break;
    if (has(title)) {
      clips.add(LibraryClipHit(clipId: id, title: title));
      seen.add(id);
    }
  }
  // 폴더 이름으로 찾아도 그 안의 클립이 하나도 안 나왔다(손님 눈 목록 38
  // '헤2', 12-26 에뮬레이터).
  for (final (id, title) in data.clips) {
    if (clips.length > limit) break;
    if (seen.contains(id)) continue;
    final folder = data.folders[id];
    // 태그는 화면에 '#여행'으로 나오니 그렇게 적어도 찾는다.
    final tag = (data.tags[id] ?? const <String>[])
        .where((tag) => has(tagLabel(tag)))
        .firstOrNull;
    final line = folder != null && folder.split('/').any(has)
        ? '폴더 · ${folder.replaceAll('/', ' › ')}'
        : tag == null
            ? null
            : '태그 · $tag';
    if (line == null) continue;
    clips.add(LibraryClipHit(clipId: id, title: title, line: line));
    seen.add(id);
  }
  for (final s in data.segments) {
    if (clips.length > limit) break;
    if (seen.contains(s.clipId)) continue;
    if (has(s.original) || has(s.translation)) {
      clips.add(LibraryClipHit(
          clipId: s.clipId,
          title: s.clipTitle,
          line: s.original,
          segment: s.line));
      seen.add(s.clipId);
    }
  }
  List<T> cut<T>(List<T> list) =>
      list.length > limit ? list.sublist(0, limit) : list;
  return LibrarySearchResults(
    sentences: cut(sentences),
    words: cut(words),
    clips: cut(clips),
    memoLines: memoLines,
    moreSentences: sentences.length > limit,
    moreWords: words.length > limit,
    moreClips: clips.length > limit,
  );
}

/// 자르지 않고 다 찾을 때 넘기는 수. 칩의 수와, 한 종류만 골랐을 때의 목록에
/// 쓴다.
const int librarySearchNoLimit = 1 << 20;

/// 보관함 머리의 검색 창. 예전에는 입력칸만 있고 아무것도 찾지 않았다(5차).
/// 검색 결과에서 볼 종류(5차). 문장이 많으면 단어·클립이 한참 아래로
/// 밀려서, 위에서 종류를 골라 그것만 볼 수 있게 한다.
enum LibrarySearchKind {
  all('전체'),
  sentences('문장'),
  words('단어'),
  clips('클립');

  const LibrarySearchKind(this.label);
  final String label;
}

/// [kind]가 고른 종류만 남긴 결과. '전체'면 그대로.
LibrarySearchResults filterByKind(
    LibrarySearchResults results, LibrarySearchKind kind) {
  switch (kind) {
    case LibrarySearchKind.all:
      return results;
    case LibrarySearchKind.sentences:
      return LibrarySearchResults(
          sentences: results.sentences,
          memoLines: results.memoLines,
          moreSentences: results.moreSentences);
    case LibrarySearchKind.words:
      return LibrarySearchResults(
          words: results.words, moreWords: results.moreWords);
    case LibrarySearchKind.clips:
      return LibrarySearchResults(
          clips: results.clips, moreClips: results.moreClips);
  }
}

/// 종류 칩에 보일 수. 전체는 모두 더한 값.
int kindCount(LibrarySearchResults results, LibrarySearchKind kind) =>
    switch (kind) {
      LibrarySearchKind.all =>
        results.sentences.length + results.words.length + results.clips.length,
      LibrarySearchKind.sentences => results.sentences.length,
      LibrarySearchKind.words => results.words.length,
      LibrarySearchKind.clips => results.clips.length,
    };

/// 그 종류를 [limit]보다 많이 찾아 잘랐는지.
bool kindHasMore(LibrarySearchResults results, LibrarySearchKind kind) =>
    switch (kind) {
      LibrarySearchKind.all =>
        results.moreSentences || results.moreWords || results.moreClips,
      LibrarySearchKind.sentences => results.moreSentences,
      LibrarySearchKind.words => results.moreWords,
      LibrarySearchKind.clips => results.moreClips,
    };

/// 칩과 구역 머리가 같은 수를 말하게 한다(5차 393).
///
/// 전에는 구역 머리만 '문장 20+'라 하고 칩은 '문장 20개'라 해서, 더 있는데도
/// 딱 20개만 있는 것처럼 보였다.
String kindCountText(LibrarySearchResults results, LibrarySearchKind kind) =>
    '${kindCount(results, kind)}${kindHasMore(results, kind) ? '+' : ''}';

/// 검색 창이 닫혔다 다시 뜰 때 이어 갈 것(적은 낱말, 고른 종류).
///
/// 클립은 검색 창을 닫고 연다(플레이어가 창 밑에 깔리기 때문이다). 전에는 클립
/// 하나를 보고 뒤로 누르면 검색이 사라져, 다른 클립을 보려면 검색을 다시 열고
/// 낱말을 다시 적어야 했다(12-28). 부르는 쪽이 이것을 들고 있다가 클립에서
/// 돌아오면 같은 내용으로 다시 띄운다.
class LibrarySearchMemory {
  String query = '';
  LibrarySearchKind kind = LibrarySearchKind.all;
}

class LibrarySearchSheet extends StatefulWidget {
  const LibrarySearchSheet({
    super.key,
    required this.accountId,
    required this.onOpenClip,
    this.head,
    this.load,
    this.memory,
    this.showSentence,
  });

  /// 있으면 여기 적힌 낱말·종류로 시작하고, 바뀔 때마다 여기에 적는다.
  final LibrarySearchMemory? memory;

  final String accountId;

  /// 검색 칸 위에 놓는 제목. 가로로 눕힌 폰에서는 검색 칸과 함께 왼쪽으로 간다.
  final Widget? head;

  /// 검색 창을 닫은 뒤 클립 플레이어를 연다. 자막으로 찾았으면 그 줄에서.
  final void Function(int clipId, {int? segment}) onOpenClip;

  /// 테스트에서 데이터를 넣을 때 쓴다. 없으면 기기·계정 저장소와 클립 DB에서 읽는다.
  final Future<LibrarySearchData> Function()? load;

  /// 테스트에서 문장 상세 대신 띄울 것. 없으면 진짜 문장 상세를 연다.
  final Future<void> Function(
      BuildContext context, DefaultConversationSentence sentence)? showSentence;

  @override
  State<LibrarySearchSheet> createState() => _LibrarySearchSheetState();
}

class _LibrarySearchSheetState extends State<LibrarySearchSheet> {
  late final _controller =
      TextEditingController(text: widget.memory?.query ?? '');
  LibrarySearchData? _data;
  bool _failed = false;
  late LibrarySearchKind _kind = widget.memory?.kind ?? LibrarySearchKind.all;

  void _remember() {
    widget.memory
      ?..query = _controller.text
      ..kind = _kind;
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_remember);
    SentenceActivityStore.activityRevision.addListener(_reloadMemos);
    _reload();
  }

  @override
  void dispose() {
    SentenceActivityStore.activityRevision.removeListener(_reloadMemos);
    _controller.dispose();
    super.dispose();
  }

  Future<Map<String, String>> _loadMemos() async {
    try {
      return {
        for (final MapEntry(:key, :value)
            in (await SentenceActivityStore.loadAll(widget.accountId)).entries)
          if (value.memo.isNotEmpty) key: value.memo,
      };
    } catch (_) {
      return const {};
    }
  }

  /// 여기서 연 문장 상세의 메모는 창이 닫힌 뒤에 저장되기도 한다.
  Future<void> _reloadMemos() async {
    if (widget.load != null) return;
    final memos = await _loadMemos();
    if (mounted) setState(() => _data = _data?.withMemos(memos));
  }

  Future<LibrarySearchData> _defaultLoad() async {
    final db = context.read<AppDatabase?>();
    final clipProvider = context.read<ClipProvider?>();
    final accountId = widget.accountId;
    final results = await Future.wait([
      MySentenceStore.loadSoon(accountId)
          .catchError((_) => <DefaultConversationSentence>[]),
      MyWordStore.loadSoon(accountId).catchError((_) => <MyWord>[]),
    ]);
    var clips = const <(int, String)>[];
    var segments = const <ClipSegmentRef>[];
    var folders = const <int, String>{};
    var tags = const <int, List<String>>{};
    if (db != null && clipProvider != null) {
      final visible = await clipProvider.service.getAllVisibleClips();
      clips = [for (final c in visible) (c.id, c.title)];
      segments =
          await DbClipSegmentSource(db, () async => visible).loadSegments();
      final names = {
        for (final c in await db.collectionsDao.fetchAll())
          c.id: normalizeFolderPath(c.name),
      };
      folders = {
        for (final c in visible)
          if (names[c.collectionId] case final name?) c.id: name,
      };
      tags = {
        for (final MapEntry(:key, :value)
            in (await tagsByClipId(db, visible.map((c) => c.id))).entries)
          key: [for (final tag in value) tag.name],
      };
    }
    return LibrarySearchData(
      sentences: results[0] as List<DefaultConversationSentence>,
      words: results[1] as List<MyWord>,
      clips: clips,
      segments: segments,
      folders: folders,
      tags: tags,
      memos: await _loadMemos(),
    );
  }

  Future<void> _reload() async {
    try {
      final data = await (widget.load ?? _defaultLoad)();
      if (!mounted) return;
      setState(() {
        _data = data;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// 결과를 열기 전에 검색 칸에서 손을 뗀다. 그대로 두면 상세를 닫고 돌아올
  /// 때 칸이 다시 잡혀 자판이 올라오고, 보던 결과를 가린다(12-28 에뮬레이터).
  /// 다시 치려면 칸을 누르면 된다.
  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _openSentence(DefaultConversationSentence sentence) async {
    _dropKeyboard();
    final show = widget.showSentence;
    if (show != null) {
      await show(context, sentence);
    } else {
      await showSentenceDetails(context,
          sentence: sentence, accountId: widget.accountId);
    }
    // 상세에서 지웠을 수 있으니 다시 읽는다.
    if (mounted) await _reload();
  }

  Future<void> _openWord(MyWord word) async {
    _dropKeyboard();
    await showWordDetails(context, word: word, accountId: widget.accountId);
    if (mounted) await _reload();
  }

  void _openClip(LibraryClipHit clip) {
    Navigator.pop(context);
    widget.onOpenClip(clip.clipId, segment: clip.segment);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted =
        context.texts.bodyMedium.copyWith(color: colors.onSurfaceVariant);
    final query = _controller.text;
    final data = _data;
    // 많이 모은 사람은 흔한 말을 찾으면 20개에서 잘리고 그 뒤를 볼 길이
    // 없었다(손님 눈 목록 5 '커', 12-24: 문장 346개에서 'coffees'). '전체'에서는
    // 종류마다 20개만 보여 주고, 종류 칩을 고르면 그 종류는 다 보여 준다.
    // 칩에는 자르기 전의 수를 적는다.
    final full = data == null
        ? const LibrarySearchResults()
        : searchLibrary(query, data, limit: librarySearchNoLimit);
    final all = data == null
        ? const LibrarySearchResults()
        : searchLibrary(query, data);
    // 찾은 것이 있는 종류만 칩으로 둔다. 전에는 '단어 0개'·'클립 0개'도 늘
    // 있어, 눌러도 '없어요'만 나오는 칩이 자리를 차지했다(12-28).
    final found = [
      for (final kind in const [
        LibrarySearchKind.sentences,
        LibrarySearchKind.words,
        LibrarySearchKind.clips,
      ])
        if (kindCount(full, kind) > 0) kind,
    ];
    // 한 종류에서만 찾았으면 '전체'가 곧 그 종류다. 칩을 두지 않고, 20개에서
    // 자르지도 않는다(자른 나머지를 볼 칩이 없다).
    final onlyKind = found.length == 1 ? found.single : null;
    final showKinds = onlyKind == null ||
        (_kind != LibrarySearchKind.all && _kind != onlyKind);
    final results = _kind == LibrarySearchKind.all
        ? (onlyKind != null ? full : all)
        : filterByKind(full, _kind);

    Widget body;
    if (_failed) {
      // 전에는 '창을 닫고 다시 열어 주세요.'라고만 했다. 다시 읽을 수
      // 있는데도 길을 주지 않았다(5차 393).
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(loadFailedMessage, style: muted),
          const SizedBox(height: 10),
          OutlinedButton(
            key: const ValueKey('library-search-retry'),
            onPressed: () {
              setState(() => _failed = false);
              _reload();
            },
            child: const Text('다시 시도'),
          ),
        ],
      );
    } else if (data == null) {
      body = const Center(
          child: Padding(
              padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
    } else if (query.trim().isEmpty) {
      // 무엇을 찾는지는 칸 안에 적혀 있다. 자세한 범위는 못 찾았을 때만
      // 적는다(12-29).
      body = const SizedBox.shrink();
    } else if (results.isEmpty) {
      // 한 줄만 적어 두면 무엇을 더 해 볼지 알 수 없었다. 다른 빈 화면처럼
      // 할 일과 찾는 범위를 함께 적는다(5차 485).
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              // 어디에도 없으면 거르기 칩을 숨기므로(아래 참조) 고른 종류를
              // 탓하지 않는다. 전에는 '단어'를 골라 둔 채 아무 데도 없는 말을
              // 찾으면 "'zzqq'에 맞는 단어가 없어요"라고만 하고, 그 말이
              // 나온 까닭인 칩은 보이지 않았다(5차 485).
              _kind == LibrarySearchKind.all ||
                      kindCount(all, LibrarySearchKind.all) == 0
                  ? "'${query.trim()}' 검색 결과가 없어요."
                  // '문장이(가)'처럼 두 가지를 함께 쓰지 않는다(5차).
                  : "'${query.trim()}'에 맞는 ${iGa(_kind.label)} 없어요.",
              key: const ValueKey('library-search-empty'),
              style: muted),
          const SizedBox(height: 6),
          Text(librarySearchNoResultHint,
              key: const ValueKey('library-search-empty-hint'), style: muted),
        ],
      );
    } else {
      body = ListView(
        key: const ValueKey('library-search-results'),
        padding: EdgeInsets.zero,
        children: [
          if (results.sentences.isNotEmpty) ...[
            _SectionLabel(
                '문장 ${_count(results.sentences.length, results.moreSentences)}'),
            for (final s in results.sentences)
              _ResultTile(
                icon: Icons.format_quote_rounded,
                title: s.text,
                subtitle: switch (results.memoLines[s.id]) {
                  final memo? => '메모 · $memo',
                  null => s.translation,
                },
                subtitleLines: results.memoLines.containsKey(s.id) ? 2 : 1,
                onTap: () => _openSentence(s),
              ),
          ],
          if (results.words.isNotEmpty) ...[
            _SectionLabel(
                '단어 ${_count(results.words.length, results.moreWords)}'),
            for (final w in results.words)
              _ResultTile(
                icon: Icons.spellcheck_rounded,
                title: w.word,
                subtitle: w.meaning,
                onTap: () => _openWord(w),
              ),
          ],
          if (results.clips.isNotEmpty) ...[
            _SectionLabel(
                '클립 ${_count(results.clips.length, results.moreClips)}'),
            for (final c in results.clips)
              _ResultTile(
                icon: Icons.play_circle_outline_rounded,
                title: c.title,
                subtitle: c.line ?? '',
                // 폴더 안의 폴더는 길이 길어 한 줄이면 찾은 이름이 잘린다.
                subtitleLines: 2,
                onTap: () => _openClip(c),
              ),
          ],
        ],
      );
    }

    return SheetSearchLayout(
      head: widget.head,
      headGap: isShortScreen(context) ? 8 : 14,
      field: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('library-search-field'),
            controller: _controller,
            // 클립에서 돌아와 찾던 결과를 다시 볼 때는 자판을 올리지 않는다.
            autofocus: (widget.memory?.query ?? '').isEmpty,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '문장, 단어, 클립 검색',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '지우기',
                      onPressed: () => setState(_controller.clear),
                      icon: const Icon(Icons.close_rounded),
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
          // 하나도 못 찾았으면 거르기 칩을 숨긴다. 전에는 '문장 0개 · 단어
          // 0개 · 클립 0개'만 남아 고를 것이 없는 칩이 자리를 차지했다(5차).
          if (query.trim().isNotEmpty &&
              data != null &&
              !_failed &&
              showKinds &&
              kindCount(all, LibrarySearchKind.all) > 0) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView(
                key: const ValueKey('library-search-kinds'),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final kind in LibrarySearchKind.values)
                    // 고른 종류는 찾은 것이 없어도 둔다 - 무엇을 골라 두었는지
                    // 보여야 다른 종류로 옮길 수 있다.
                    if (kind == LibrarySearchKind.all ||
                        kind == _kind ||
                        found.contains(kind))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: ValueKey('library-search-kind-${kind.name}'),
                          // 섹션 머리('문장 3')와 헷갈리지 않게 '개'를 붙인다.
                          label: Text(
                              '${kind.label} ${kindCountText(full, kind)}개'),
                          selected: _kind == kind,
                          onSelected: (_) => setState(() {
                            _kind = kind;
                            _remember();
                          }),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ],
      ),
      results: body,
    );
  }
}

String _count(int shown, bool more) => more ? '$shown+' : '$shown';

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(text,
            style: context.texts.labelLarge.copyWith(
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.subtitleLines = 1,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int subtitleLines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: subtitle.isEmpty
            ? null
            : Text(subtitle,
                maxLines: subtitleLines, overflow: TextOverflow.ellipsis),
        onTap: onTap,
      );
}
