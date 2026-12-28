import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/db_clip_segment_source.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';

/// 문장 상세에서 이 문장이 나오는 클립 자막을 찾아 보여주는 구역.
class ClipSentenceMatchesSection extends StatefulWidget {
  const ClipSentenceMatchesSection({
    super.key,
    required this.sentence,
    this.finder,
    this.searchAtOnce = false,
    this.onBackFromClip,
  });

  final String sentence;

  /// 열자마자 찾아 보이고, 이 구역이 보이게 내린다. 클립을 보고 돌아와 다시
  /// 띄울 때 쓴다.
  final bool searchAtOnce;

  /// 찾은 클립을 보고 돌아왔을 때 부른다. 이 구역이 든 창은 클립을 열 때
  /// 닫히므로(플레이어가 창 밑에 깔린다), 부르는 쪽이 여기서 창을 다시 띄운다.
  final VoidCallback? onBackFromClip;

  /// 비우면 기기 클립 DB에서 찾는다(앱에 클립 DB가 있을 때).
  final ClipSentenceFinder? finder;

  @override
  State<ClipSentenceMatchesSection> createState() =>
      _ClipSentenceMatchesSectionState();
}

enum _SearchState { idle, loading, done, unavailable, failed }

class _ClipSentenceMatchesSectionState
    extends State<ClipSentenceMatchesSection> {
  _SearchState state = _SearchState.idle;
  List<ClipSentenceMatch> matches = const [];

  @override
  void initState() {
    super.initState();
    if (!widget.searchAtOnce) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await search();
      // 결과가 그려진 뒤에 이 구역이 보이게 내린다.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // 찾은 줄이 많아도 구역 머리부터 보이게 맨 위에 맞춘다.
        if (mounted) Scrollable.ensureVisible(context);
      });
    });
  }

  /// 앱의 클립 DB로 찾는다. 클립 DB가 없는 곳(일부 테스트)에서는 '준비 중'.
  ClipSentenceFinder get _finder {
    final given = widget.finder;
    if (given != null) return given;
    final db = context.read<AppDatabase?>();
    final clips = context.read<ClipProvider?>();
    if (db == null || clips == null) {
      return const ClipSentenceFinder(UnavailableClipSegmentSource());
    }
    return ClipSentenceFinder(
        DbClipSegmentSource(db, clips.service.getAllVisibleClips));
  }

  Future<void> search() async {
    final finder = _finder;
    setState(() => state = _SearchState.loading);
    try {
      final found = await finder.find(widget.sentence);
      if (!mounted) return;
      setState(() {
        matches = found;
        state = _SearchState.done;
      });
    } on ClipSearchUnavailable {
      if (mounted) setState(() => state = _SearchState.unavailable);
    } catch (_) {
      if (mounted) setState(() => state = _SearchState.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted =
        context.texts.labelMedium.copyWith(color: colors.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.smart_display_rounded, size: 18),
          const SizedBox(width: 8),
          const Expanded(
              child: Text('이 문장이 나오는 클립',
                  style: TextStyle(fontWeight: FontWeight.w800))),
          TextButton(
            key: const ValueKey('search-clips'),
            onPressed: state == _SearchState.loading ? null : search,
            child: state == _SearchState.loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(state == _SearchState.idle ? '클립에서 찾기' : '다시 찾기'),
          ),
        ]),
        switch (state) {
          _SearchState.unavailable => Text(
              '클립 검색은 아직 준비 중이에요.',
              key: const ValueKey('clip-search-message'),
              style: muted,
            ),
          _SearchState.failed => Text(
              '클립을 찾지 못했어요. 다시 시도해 주세요.',
              key: const ValueKey('clip-search-message'),
              style: muted,
            ),
          _SearchState.done when matches.isEmpty => Text(
              '이 문장이 들어간 클립이 없어요.',
              key: const ValueKey('clip-search-message'),
              style: muted,
            ),
          _SearchState.done => Column(children: [
              for (final match in matches)
                _ClipMatchTile(match: match, onBack: widget.onBackFromClip),
            ]),
          // 누르기 전에는 '눌러 보면 내 클립 자막에서 이 문장을 찾아 줘요.'라고
          // 적었다(5차). 제목 '이 문장이 나오는 클립'과 단추 '클립에서 찾기'가 이미
          // 그 말이라 뺐다(군더더기 덜기, 12-28).
          _ => const SizedBox.shrink(),
        },
      ],
    );
  }
}

/// 창 안에서 자막 줄 [line]을 눌렀을 때, 떠 있는 창을 **모두** 닫고 그 클립을 그
/// 줄에서 연다. 맨 위 창만 닫으면 검색 창이나 단어 상세 위에서 연 문장 상세일 때
/// 밑의 창이 남아 플레이어를 가린다(12-27).
///
/// [onBack]은 그 클립을 보고 돌아왔을 때 부른다. 전에는 뒤로 누르면 보던 창이
/// 사라져 있어, 찾은 클립이 여럿이면 문장을 다시 열고 다시 찾아야 했다(12-28).
///
/// 검색 창 위에서 연 상세라면 [reopenSearchAfterClip]이 채워져 있다. 그러면 검색
/// 창부터 다시 띄우고 그 위에 [onBack]으로 상세를 띄운다.
void openClipLineFromSheet(BuildContext context, ClipSegmentRef line,
    {VoidCallback? onBack}) {
  final router = GoRouter.of(context);
  // 아래에서 창을 닫으면 비워지므로 먼저 집어 둔다.
  final search = reopenSearchAfterClip;
  Navigator.of(context).popUntil((route) => route is! PopupRoute);
  final closed =
      router.push(AppRoutes.clipsPlayPathOf(line.clipId, segment: line.line));
  if (onBack == null) return;
  unawaited(closed.then((_) {
    search?.call();
    onBack();
  }));
}

/// 지금 떠 있는 보관함 검색 창을 같은 낱말로 다시 띄우는 일. 검색 창이 떠 있는
/// 동안에만 채워져 있다.
///
/// 검색에서 문장이나 단어를 열고 거기서 클립을 보러 가면 창이 다 닫힌다. 전에는
/// 돌아왔을 때 상세만 다시 뜨고 밑의 검색은 사라져 있었다(12-28).
VoidCallback? reopenSearchAfterClip;

class _ClipMatchTile extends StatelessWidget {
  const _ClipMatchTile({required this.match, this.onBack});
  final ClipSentenceMatch match;
  final VoidCallback? onBack;

  /// 자막이 시작하는 시각. 플레이어의 시계와 같은 함수로 적는다 - 전에는
  /// 같은 'm:ss'를 여기서 손으로 다시 지었다(정리 잡 반복 326). 클립은 5분을
  /// 넘지 않아 두 글은 늘 같다.
  String get time => clipClock(match.segment.startMs);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey(
          'clip-match-${match.segment.clipId}-${match.segment.startMs}'),
      contentPadding: EdgeInsets.zero,
      dense: true,
      trailing: Icon(Icons.play_circle_outline_rounded, color: colors.primary),
      // 누르면 이 상세 창을 닫고 그 클립 플레이어를 연다. 창을 연 채로 열면
      // 플레이어가 창 아래에 깔린다.
      // 찾은 그 줄에서 연다. 전에는 첫 줄이 열려 문장을 다시 찾아야 했다
      // (손님 눈 목록 40 '자3', 12-26).
      onTap: () =>
          openClipLineFromSheet(context, match.segment, onBack: onBack),
      title: Text(match.segment.original,
          maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${match.segment.clipTitle} · $time · ${match.kind.label}',
          style:
              context.texts.bodySmall.copyWith(color: colors.onSurfaceVariant)),
    );
  }
}
