import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/player/preview_video_controller.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart' as toast;
import 'package:parrokit/core/shared/widgets/paused_video.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';

import '../../domain/models/video_part.dart';
import '../../domain/validators/clip_validator.dart';

const String videoPartTitle = '쓸 부분 고르기';

/// [source]에서 클립 하나로 쓸 부분을 고르게 한다. 그만두면 null.
Future<VideoPart?> openVideoPart(
  BuildContext context,
  VideoSource source,
  int fromMs, {
  VideoPart? now,
}) =>
    pushAppScreen<VideoPart>(
      context,
      VideoPartScreen(source: source, fromMs: fromMs, now: now),
    );

/// 긴 영상을 훑으며 시작과 끝을 찍는 화면.
class VideoPartScreen extends StatefulWidget {
  const VideoPartScreen(
      {super.key, required this.source, this.fromMs = 0, this.now});

  final VideoSource source;

  /// 여기부터 담아 둔 채로 연다. 앞 클립을 만들고 이어 고를 때는 그 끝.
  final int fromMs;

  /// 지금 쓰고 있는 부분. 고쳐 고를 때는 시작과 끝이 찍힌 채로 연다. 전에는 끝이
  /// 풀려 있어, 시작만 당기려 해도 끝을 다시 찾아야 했다(12-27).
  final VideoPart? now;

  @override
  State<VideoPartScreen> createState() => _VideoPartScreenState();
}

class _VideoPartScreenState extends State<VideoPartScreen> {
  late final PreviewVideoController _player =
      PreviewVideoController.file(File(widget.source.path));
  late final int _totalMs = widget.source.lengthMs!;
  late VideoPart _part =
      widget.now ?? VideoPart.from(widget.fromMs, totalMs: _totalMs);

  bool _ready = false;
  bool _failed = false;

  /// 막대를 끄는 동안의 자리. 놓으면 null.
  int? _dragMs;
  bool _seeking = false;

  /// 바로 앞에 본 재생 자리. 끝을 지나는 때를 안다.
  int _lastMs = 0;

  /// 손으로 찍은 쪽. 5분에 맞추느라 옮겨지면 알린다.
  late bool _startSet = widget.now != null;
  late bool _endSet = widget.now != null;

  int get _positionMs => _dragMs ?? _player.value.position.inMilliseconds;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await _player.initialize();
      await _player.seekTo(Duration(milliseconds: _part.startMs));
    } catch (e) {
      AppLogger.w('[VideoPart] 영상을 못 열었어요: $e');
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    _lastMs = _part.startMs;
    _player.addListener(_onPlayer);
    setState(() => _ready = true);
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayer);
    unawaited(_player.dispose());
    super.dispose();
  }

  /// 틀어 두고 끝에 닿으면 멈춘다. 어디서 끝나는지 들어 볼 수 있다.
  void _onPlayer() {
    final now = _player.value.position.inMilliseconds;
    final end = _part.endMs;
    if (_player.value.isPlaying &&
        _lastMs < end &&
        now >= end &&
        now - _lastMs < 2000) {
      unawaited(_player.pause());
    }
    _lastMs = now;
    if (mounted) setState(() {});
  }

  Future<void> _togglePlay() async {
    if (!_ready) return;
    if (_player.value.isPlaying) {
      await _player.pause();
      return;
    }
    await AudioFocus.instance.claim();
    if (mounted) await _player.play();
  }

  Future<void> _seek(int ms) async {
    if (!_ready) return;
    final to = ms.clamp(0, _totalMs).toInt();
    _lastMs = to;
    await _player.seekTo(Duration(milliseconds: to));
  }

  /// 끄는 동안에도 그림이 따라온다. 앞의 옮기기가 끝나야 다음 것을 시켜, 큰
  /// 영상에서 밀리지 않게 한다.
  void _drag(double value) {
    setState(() => _dragMs = value.round());
    if (_seeking) return;
    _seeking = true;
    unawaited(_seek(value.round()).whenComplete(() => _seeking = false));
  }

  Future<void> _drop(double value) async {
    await _seek(value.round());
    if (mounted) setState(() => _dragMs = null);
  }

  void _setStart(int ms, {bool look = false}) {
    final next = _part.withStart(ms, totalMs: _totalMs);
    if (_endSet && next.endMs != _part.endMs && ms < _part.endMs) {
      _say('끝');
    }
    setState(() {
      _part = next;
      _startSet = true;
    });
    if (look) unawaited(_seek(next.startMs));
  }

  void _setEnd(int ms, {bool look = false}) {
    final next = _part.withEnd(ms, totalMs: _totalMs);
    if (_startSet && next.startMs != _part.startMs && ms > _part.startMs) {
      _say('시작');
    }
    setState(() {
      _part = next;
      _endSet = true;
    });
    if (look) unawaited(_seek(next.endMs));
  }

  void _say(String edge) => toast.showToast(
      '클립 하나에 ${ClipValidator.maxDurationMs ~/ 60000}분까지라 $edge도 옮겼어요.');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        title: const Text(videoPartTitle),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _failed
            ? const Center(child: Text('이 파일은 재생할 수 없어요.'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: [
                        _picture(cs),
                        const SizedBox(height: 16),
                        _timeline(cs),
                        _controls(cs),
                        const SizedBox(height: 8),
                        _edge(
                          name: '시작',
                          ms: _part.startMs,
                          here: '여기부터',
                          onHere: () => _setStart(_positionMs),
                          onMove: (by) =>
                              _setStart(_part.startMs + by, look: true),
                        ),
                        _edge(
                          name: '끝',
                          ms: _part.endMs,
                          here: '여기까지',
                          onHere: () => _setEnd(_positionMs),
                          onMove: (by) => _setEnd(_part.endMs + by, look: true),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: ElevatedButton(
                      key: const ValueKey('video-part-use'),
                      onPressed: _ready
                          ? () => Navigator.of(context).pop(_part)
                          : null,
                      child:
                          Text('이 부분 쓰기 · ${partLengthText(_part.lengthMs)}'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _picture(ColorScheme cs) {
    final size = _ready ? _player.value.size : Size.zero;
    final screen = MediaQuery.sizeOf(context);
    return Semantics(
      label: '미리보기',
      image: true,
      child: GestureDetector(
        // 화면 읽기에는 바로 아래 재생 단추가 있어 누르기를 또 두지 않는다.
        excludeFromSemantics: true,
        onTap: _togglePlay,
        child: Container(
          color: Colors.black,
          // 눕힌 폰에서는 그림이 화면을 다 차지하지 않게 한다.
          height: math.min(screen.width * 9 / 16, screen.height * 0.45),
          alignment: Alignment.center,
          child: !_ready
              ? const CircularProgressIndicator()
              : size.isEmpty
                  ? const Icon(Icons.graphic_eq_rounded,
                      size: 56, color: Colors.white54)
                  : AspectRatio(
                      aspectRatio: _player.value.aspectRatio,
                      child: PausedVideo(_player),
                    ),
        ),
      ),
    );
  }

  Widget _timeline(ColorScheme cs) {
    final position = _positionMs.clamp(0, _totalMs).toInt();
    final texts = Theme.of(context).textTheme;
    // 손잡이가 화면 끝에 붙으면, 처음에서 끌 때 폰의 '뒤로' 밀기가 먼저 먹어
    // 화면이 닫혔다(12-27 에뮬레이터).
    final edge = math.max(20.0, MediaQuery.systemGestureInsetsOf(context).left);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: edge),
      child: Column(
        children: [
          // 막대의 줄은 양 끝에서 20씩 들어와 있다. 그 줄과 자리를 맞춘다.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _PartBand(part: _part, totalMs: _totalMs),
          ),
          SizedBox(
            height: 40,
            child: Slider(
              key: const ValueKey('video-part-seek'),
              max: _totalMs.toDouble(),
              value: position.toDouble(),
              semanticFormatterCallback: (value) => clipClock(value.round()),
              onChanged: _ready ? _drag : null,
              onChangeEnd: _ready ? _drop : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(clipClock(position), style: texts.labelMedium),
                Text(clipClock(_totalMs),
                    style: texts.labelMedium
                        ?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls(ColorScheme cs) {
    final playing = _ready && _player.value.isPlaying;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: '10초 전',
          onPressed: _ready ? () => _seek(_positionMs - 10000) : null,
          icon: const Icon(Icons.replay_10_rounded),
        ),
        const SizedBox(width: 12),
        IconButton(
          key: const ValueKey('video-part-play'),
          tooltip: playing ? '일시정지' : '재생',
          onPressed: _ready ? _togglePlay : null,
          iconSize: 32,
          style: IconButton.styleFrom(
            backgroundColor: cs.primary,
            foregroundColor: cs.onPrimary,
          ),
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
        const SizedBox(width: 12),
        IconButton(
          tooltip: '10초 후',
          onPressed: _ready ? () => _seek(_positionMs + 10000) : null,
          icon: const Icon(Icons.forward_10_rounded),
        ),
      ],
    );
  }

  Widget _edge({
    required String name,
    required int ms,
    required String here,
    required VoidCallback onHere,
    required ValueChanged<int> onMove,
  }) {
    final cs = Theme.of(context).colorScheme;
    final texts = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
      child: Row(
        children: [
          Expanded(
            // 단추를 누르면 바뀐 시각을 화면 읽기가 바로 말한다.
            child: Semantics(
              container: true,
              liveRegion: true,
              label: '$name ${clipClock(ms)}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: texts.labelMedium
                          ?.copyWith(color: cs.onSurfaceVariant)),
                  Text(clipClock(ms), style: texts.titleMedium),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: '$name 1초 앞으로',
            onPressed: _ready ? () => onMove(-1000) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          IconButton(
            tooltip: '$name 1초 뒤로',
            onPressed: _ready ? () => onMove(1000) : null,
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
          OutlinedButton(
            onPressed: _ready ? onHere : null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: Text(here),
          ),
        ],
      ),
    );
  }
}

/// 영상 전체에서 고른 부분이 어디인지 보이는 띠.
class _PartBand extends StatelessWidget {
  const _PartBand({required this.part, required this.totalMs});

  final VideoPart part;
  final int totalMs;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      // 한 시간짜리에서 몇 초를 골라도 보이게 한다.
      final band = math.max(4.0, width * part.lengthMs / totalMs);
      final left = math.min(width * part.startMs / totalMs, width - band);
      return Container(
        height: 10,
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Container(
          key: const ValueKey('video-part-band'),
          width: band,
          margin: EdgeInsets.only(left: math.max(0, left)),
          decoration: BoxDecoration(
            color: cs.primary,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      );
    });
  }
}
