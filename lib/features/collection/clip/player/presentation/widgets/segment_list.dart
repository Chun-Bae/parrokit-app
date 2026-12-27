import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/shared/widgets/pronunciation_line.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import '../clip_time_format.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

/// 플레이어 아래의 구간 목록. 재생이 넘어가면 지금 줄이 보이게 따라 내려간다.
///
/// 전에는 줄이 열 개만 돼도 재생이 화면 밖 줄로 내려가, 손으로 밀며 쫓아가야
/// 했다(손님 눈 목록 28 '초2', 12-26).
class SegmentList extends StatefulWidget {
  const SegmentList({
    super.key,
    required this.segments,
    required this.currentIndex,
    required this.onTapItem,
    this.onSaveWord,
    this.onSaveSentence,
    this.isSavedSentence,
  });

  final List<Segment> segments;
  final int currentIndex;
  final ValueChanged<int> onTapItem;

  /// 줄의 '단어 저장'을 눌렀을 때. 없으면 단추를 두지 않는다.
  final ValueChanged<int>? onSaveWord;

  /// 줄의 책갈피를 눌렀을 때. 없으면 단추를 두지 않는다.
  final ValueChanged<int>? onSaveSentence;

  /// 내 문장에 담아 둔 줄인지. 책갈피를 채워 그린다.
  final bool Function(Segment segment)? isSavedSentence;

  /// 손으로 민 뒤 이만큼은 따라가지 않는다. 다른 줄을 찾아보는 중이다.
  static const holdAfterTouch = Duration(seconds: 4);

  @override
  State<SegmentList> createState() => _SegmentListState();
}

class _SegmentListState extends State<SegmentList> {
  final _scroll = ScrollController();

  /// 줄마다 하나. 지금 줄에만 붙여 옮겨 다니면 누른 줄의 물결이 끊긴다.
  final _rows = <int, GlobalKey>{};
  Timer? _hold;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    // '듣는 중'에서 돌아오면 가운데 줄부터 열린다.
    if (widget.currentIndex > 0) _followSoon(animate: false);
  }

  @override
  void didUpdateWidget(SegmentList old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex) _followSoon();
  }

  @override
  void dispose() {
    _hold?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _followSoon({bool animate = true}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _follow(animate: animate);
      });

  /// 지금 줄이 다 보이게 목록만 민다. 이미 보이면 가만히 둔다.
  ///
  /// `Scrollable.ensureVisible`은 바깥 화면까지 밀어, 짧은 창(분할 화면)에서
  /// 영상이 위로 사라진다. 그래서 목록의 자리만 옮긴다.
  void _follow({bool animate = true, int tries = 4}) {
    final index = widget.currentIndex;
    if (index < 0 || index >= widget.segments.length) return;
    if (_touching || _hold != null || !_scroll.hasClients) return;
    // 화면 읽기는 읽던 줄을 놓치지 않게 저절로 움직이지 않는다.
    if (MediaQuery.accessibleNavigationOf(context)) return;

    final position = _scroll.position;
    final row = _rows[index]?.currentContext?.findRenderObject();
    if (row == null) {
      // 아직 그려지지 않은 먼 줄이다. 어림한 자리로 가서 다시 찾는다.
      if (tries == 0) return;
      final full = position.maxScrollExtent + position.viewportDimension;
      final guess = full * index / widget.segments.length;
      _scroll.jumpTo(guess.clamp(0.0, position.maxScrollExtent));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _follow(animate: false, tries: tries - 1);
      });
      return;
    }
    final viewport = RenderAbstractViewport.of(row);
    final top = viewport.getOffsetToReveal(row, 0).offset;
    final bottom = viewport.getOffsetToReveal(row, 1).offset;
    // 줄이 목록보다 크면 줄의 처음이 보이게 한다.
    final low = bottom < top ? bottom : top;
    if (position.pixels >= low && position.pixels <= top) return;
    final target = top.clamp(0.0, position.maxScrollExtent);
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      unawaited(_scroll.animateTo(target,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
    } else {
      _scroll.jumpTo(target);
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _touching = true;
      _hold?.cancel();
      _hold = null;
    } else if (n is ScrollEndNotification && _touching) {
      _touching = false;
      _hold = Timer(SegmentList.holdAfterTouch, () {
        _hold = null;
        if (mounted) _follow();
      });
    }
    return false;
  }

  /// 줄을 직접 골랐으면 찾아보기가 끝난 것이다.
  void _pick(int index) {
    _hold?.cancel();
    _hold = null;
    widget.onTapItem(index);
  }

  Widget _saveSentenceButton(int i, Segment seg, ValueChanged<int> save) {
    final saved = widget.isSavedSentence?.call(seg) ?? false;
    return IconButton(
      key: ValueKey('segment-save-sentence-$i'),
      tooltip: saved ? '내 문장 보기' : saveToMineTooltip(saved: false),
      visualDensity: VisualDensity.compact,
      onPressed: () => save(i),
      icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
          size: 20,
          color: saved
              ? context.tokens.primary
              : Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final segments = widget.segments;

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ListView.separated(
        controller: _scroll,
        // 세로 플레이어에선 이 목록이 화면 아래 끝까지 찬다. 아래 시스템 줄
        // (세 단추 48dp·홈 막대 34pt)만큼 더 비워야 마지막 구간을 그 위로 올려
        // 누를 수 있다(안드로이드 점검 174 — 셸이 이제 그 높이를 넘겨준다).
        padding: EdgeInsets.fromLTRB(
            12, 0, 12, 12 + MediaQuery.paddingOf(context).bottom),
        itemCount: segments.length,
        separatorBuilder: (_, __) =>
            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
        itemBuilder: (ctx, i) {
          final seg = segments[i];
          final active = i == widget.currentIndex;

          final chip = Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: active
                  ? cs.primary.withValues(alpha: 0.12)
                  : cs.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child:
                Text('#${i + 1}  ${segmentRangeLabel(seg.startMs, seg.endMs)}',
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: active
                              ? context.tokens.primary
                              : cs.onSurface.withValues(alpha: 0.7),
                        )),
          );

          return ListTile(
            key: _rows.putIfAbsent(i, GlobalKey.new),
            dense: true,
            onTap: () => _pick(i),
            title: Row(children: [
              // 시각이 길고 글씨가 크면 단추 자리를 남기고 줄인다.
              Expanded(
                  child: Align(alignment: Alignment.centerLeft, child: chip)),
              if (widget.onSaveSentence case final save?
                  when seg.original.trim().isNotEmpty)
                _saveSentenceButton(i, seg, save),
              if (widget.onSaveWord case final save?
                  when seg.original.trim().isNotEmpty) ...[
                IconButton(
                  key: ValueKey('segment-save-word-$i'),
                  tooltip: '단어 저장',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => save(i),
                  // 책갈피는 앱 어디서나 문장을 담는 그림이다. 단어는 보관함
                  // 단어 탭과 같은 그림을 쓴다.
                  icon: Icon(Icons.spellcheck_rounded,
                      size: 20, color: cs.onSurfaceVariant),
                ),
              ],
            ]),
            subtitle: Padding(
              // 단추가 있으면 그 여백이 사이를 띄운다.
              padding: EdgeInsets.only(
                  top:
                      widget.onSaveWord == null && widget.onSaveSentence == null
                          ? AppSpacing.sm
                          : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 원문·발음·해석이 같은 크기라 어느 줄이 무엇인지 헷갈렸다(5차).
                  // 원문은 크게, 발음은 작고 흐리게, 해석은 보통 크기로. 빈 줄은 뺀다.
                  Text(seg.original,
                      style: Theme.of(ctx).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          )),
                  if (seg.pron.trim().isNotEmpty)
                    PronunciationLine(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(seg.pron,
                            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                )),
                      ),
                    ),
                  if (seg.trans.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(seg.trans,
                        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                              color: cs.onSurface.withValues(alpha: 0.85),
                            )),
                  ],
                ],
              ),
            ),
            trailing: active
                ? Icon(Icons.play_arrow_rounded, color: context.tokens.primary)
                : const Icon(Icons.play_arrow_rounded,
                    color: Colors.transparent),
          );
        },
      ),
    );
  }
}
