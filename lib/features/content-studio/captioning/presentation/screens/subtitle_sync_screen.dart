import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/widgets/paused_video.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import 'package:video_player/video_player.dart';

import '../../domain/utils/subtitle_file.dart';

const String subtitleSyncTitle = '자막 시각 맞추기';

/// 자막 파일의 줄 [lines]가 [player]의 영상 어디에서 나오는지 맞추게 한다.
/// 자막 파일의 시각에 더할 값(ms)을 준다. 그만두면 null.
Future<int?> openSubtitleSync(
  BuildContext context, {
  required VideoPlayerController player,
  required List<SubtitleLine> lines,
  required int toClipMs,
  required int lengthMs,
}) =>
    pushAppScreen<int>(
      context,
      SubtitleSyncScreen(
          player: player, lines: lines, toClipMs: toClipMs, lengthMs: lengthMs),
    );

/// 영상을 듣다가 말이 시작될 때 멈추고 그 줄을 누르면, 자막 전체가 거기 맞는다.
///
/// 다른 앱에서 잘라 온 영상은 원래 영상의 어디였는지 앱이 모른다. 시각을 셈해
/// 숫자로 적게 하지 않고, 들리는 말로 맞춘다(손님 눈 목록 50 '티3', 12-27).
class SubtitleSyncScreen extends StatefulWidget {
  const SubtitleSyncScreen({
    super.key,
    required this.player,
    required this.lines,
    required this.toClipMs,
    required this.lengthMs,
  });

  final VideoPlayerController player;
  final List<SubtitleLine> lines;
  final int toClipMs;
  final int lengthMs;

  @override
  State<SubtitleSyncScreen> createState() => _SubtitleSyncScreenState();
}

class _SubtitleSyncScreenState extends State<SubtitleSyncScreen> {
  final _query = TextEditingController();
  final _scroll = ScrollController();

  late final List<SubtitleLine> _lines = [
    for (final line in widget.lines)
      if (line.hasText) line,
  ];
  late List<SubtitleLine> _shown = _lines;
  late int _toClipMs = widget.toClipMs;

  /// 목록을 여는 자리. 두 시간짜리 자막에서 이 영상의 줄부터 보이게 한다.
  late int _from = math.max(
      0, _lines.indexWhere((line) => line.endMs + widget.toClipMs > 0));
  late int _fitting = _countFitting();

  /// 누른 줄. 조금씩 당기고 밀 때마다 이 줄을 다시 들려준다.
  SubtitleLine? _anchor;
  int? _dragMs;

  VideoPlayerController get _player => widget.player;

  int get _positionMs => _dragMs ?? _player.value.position.inMilliseconds;

  @override
  void initState() {
    super.initState();
    _player.addListener(_onPlayer);
    unawaited(_player.pause());
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayer);
    unawaited(_player.pause());
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  int _countFitting() =>
      cutSubtitle(_lines, fromMs: -_toClipMs, lengthMs: widget.lengthMs)
          .inside
          .length;

  SubtitleLine? _lineAt(int clipMs) {
    final ms = clipMs - _toClipMs;
    for (final line in _lines) {
      if (line.startMs <= ms && ms < line.endMs) return line;
    }
    return null;
  }

  /// 지우면 맞춘 줄부터 보인다.
  void _search(String text) {
    final found = searchTyping(
      text,
      (has) => [
        for (final line in _lines)
          if (has(line.original) ||
              has(line.ko) ||
              has(clipClock(line.startMs)))
            line,
      ],
      isEmpty: (found) => found.isEmpty,
    );
    final anchor = _anchor;
    setState(() {
      _shown = found ?? _lines;
      _from = found != null || anchor == null ? 0 : _lines.indexOf(anchor);
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// 지금 자리에서 [line]이 시작한다.
  void _match(SubtitleLine line) {
    FocusManager.instance.primaryFocus?.unfocus();
    _anchor = line;
    _shift(_positionMs - line.startMs);
    // 찾은 줄만 남아 있으면 앞뒤 줄이 맞는지 볼 수 없다.
    if (_query.text.isEmpty) return;
    _query.clear();
    _search('');
  }

  void _nudge(int byMs) {
    if (_anchor == null) {
      final ms = _positionMs - _toClipMs;
      _anchor = _lineAt(_positionMs) ??
          _lines.where((line) => line.startMs >= ms).firstOrNull;
    }
    _shift(_toClipMs + byMs);
  }

  /// 옮기고, 맞춘 줄의 조금 앞부터 들려준다. 맞는지 바로 듣는다.
  void _shift(int toClipMs) {
    setState(() {
      _toClipMs = toClipMs;
      _fitting = _countFitting();
    });
    final anchor = _anchor;
    if (anchor == null) return;
    unawaited(_playFrom(anchor.startMs + toClipMs - 1000));
  }

  Future<void> _playFrom(int ms) async {
    await _seek(ms);
    await AudioFocus.instance.claim();
    if (mounted) await _player.play();
  }

  Future<void> _seek(int ms) => _player
      .seekTo(Duration(milliseconds: ms.clamp(0, widget.lengthMs).toInt()));

  Future<void> _togglePlay() async {
    if (_player.value.isPlaying) return _player.pause();
    await AudioFocus.instance.claim();
    if (mounted) await _player.play();
  }

  Future<void> _drop(double value) async {
    await _seek(value.round());
    if (mounted) setState(() => _dragMs = null);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final sideways = size.width > size.height;
    // 글을 치는 동안에는 찾은 줄이 보여야 한다.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final player = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _picture(size, sideways: sideways),
        _controls(),
        _nudges(),
      ],
    );
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        title: const Text(subtitleSyncTitle),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: sideways
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: SingleChildScrollView(child: player)),
                        Expanded(child: _list()),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!typing) player,
                        Expanded(child: _list()),
                      ],
                    ),
            ),
            if (!typing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: ElevatedButton(
                  key: const ValueKey('subtitle-sync-use'),
                  onPressed: _fitting == 0
                      ? null
                      : () => Navigator.of(context).pop(_toClipMs),
                  child: Text('이대로 쓰기 · 자막 $_fitting개'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _picture(Size screen, {required bool sideways}) {
    final line = _lineAt(_positionMs);
    final size = _player.value.size;
    final width = sideways ? screen.width / 2 : screen.width;
    return Container(
      color: Colors.black,
      height: math.min(width * 9 / 16, screen.height * (sideways ? 0.4 : 0.27)),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (size.isEmpty)
            const Icon(Icons.graphic_eq_rounded,
                size: 48, color: Colors.white54)
          else
            AspectRatio(
              aspectRatio: _player.value.aspectRatio,
              child: PausedVideo(_player),
            ),
          if (line != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 8,
              child: Center(
                child: Container(
                  key: const ValueKey('subtitle-sync-now'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: Colors.black.withValues(alpha: 0.7),
                  child: Text(
                    [line.original, line.ko]
                        .where((text) => text.isNotEmpty)
                        .join('\n'),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _controls() {
    final cs = Theme.of(context).colorScheme;
    final playing = _player.value.isPlaying;
    final position = _positionMs.clamp(0, widget.lengthMs).toInt();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('subtitle-sync-play'),
            tooltip: playing ? '일시정지' : '재생',
            onPressed: _togglePlay,
            iconSize: 32,
            style: IconButton.styleFrom(
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
            ),
            icon:
                Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
          Expanded(
            child: Slider(
              key: const ValueKey('subtitle-sync-seek'),
              max: widget.lengthMs.toDouble(),
              value: position.toDouble(),
              semanticFormatterCallback: (value) =>
                  clipClock(value.round(), tenths: true),
              onChanged: (value) => setState(() => _dragMs = value.round()),
              onChangeEnd: _drop,
            ),
          ),
          Text(clipClock(position, tenths: true),
              style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }

  Widget _nudges() {
    Widget button(String name, String label, IconData icon, int byMs) =>
        Expanded(
          child: TextButton.icon(
            key: ValueKey('subtitle-sync-$name'),
            onPressed: () => _nudge(byMs),
            icon: Icon(icon, size: 18),
            label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          button('earlier', '자막 0.2초 빨리', Icons.fast_rewind_rounded, -200),
          button('later', '자막 0.2초 늦게', Icons.fast_forward_rounded, 200),
        ],
      ),
    );
  }

  Widget _list() {
    final cs = Theme.of(context).colorScheme;
    final texts = Theme.of(context).textTheme;
    final now = _lineAt(_positionMs);
    Widget row(SubtitleLine line) => ListTile(
          dense: true,
          selected: identical(line, now),
          selectedTileColor: cs.primaryContainer,
          selectedColor: cs.onPrimaryContainer,
          leading: Text(clipClock(line.startMs), style: texts.labelMedium),
          title: Text(line.original.isEmpty ? line.ko : line.original,
              maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: line.original.isEmpty || line.ko.isEmpty
              ? null
              : Text(line.ko, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => _match(line),
        );
    const start = ValueKey('subtitle-sync-from');
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 작은 폰에서 글씨를 키우면 줄이 보일 자리부터 남긴다.
          _searchField(texts, guide: box.maxHeight > 240),
          Expanded(
            child: _shown.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('찾는 줄이 없어요.',
                        textAlign: TextAlign.center,
                        style: texts.bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant)),
                  )
                // 고른 줄의 바탕색은 가장 가까운 Material에 칠해진다. 여기 두지
                // 않으면 화면 맨 아래까지 새어 나온다.
                : Material(
                    color: cs.surface,
                    clipBehavior: Clip.hardEdge,
                    child: CustomScrollView(
                      controller: _scroll,
                      center: start,
                      slivers: [
                        SliverList.builder(
                          itemCount: _from,
                          itemBuilder: (context, i) =>
                              row(_shown[_from - 1 - i]),
                        ),
                        SliverList.builder(
                          key: start,
                          itemCount: _shown.length - _from,
                          itemBuilder: (context, i) => row(_shown[_from + i]),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// 줄이 이보다 많을 때만 찾는 칸을 둔다. 몇 줄이면 한눈에 다 보인다. 전에는
  /// 세 줄짜리 자막에도 찾는 칸이 있었다(에뮬레이터, 12-28). 문장 공유 창과
  /// 같은 수다.
  static const _manyLines = 8;

  Widget _searchField(TextTheme texts, {required bool guide}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (guide)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child:
                    Text('말이 시작될 때 멈추고 그 줄을 누르세요.', style: texts.labelMedium),
              ),
            if (widget.lines.length > _manyLines)
              TextField(
                controller: _query,
                onChanged: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '말이나 시각으로 찾기',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '지우기',
                          onPressed: () {
                            _query.clear();
                            _search('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
          ],
        ),
      );
}
