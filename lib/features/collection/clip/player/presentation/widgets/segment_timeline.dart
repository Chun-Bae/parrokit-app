import '../clip_time_format.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'seek_gesture_layer.dart';

class SegmentTimeline extends StatelessWidget {
  const SegmentTimeline({
    super.key,
    required this.engine,
    required this.start,
    required this.end,
    required this.onSeek,
    this.segmentScope = false,
  });

  final ClipPlayerEngine engine;

  /// 지금 구간의 시작·끝. 막대는 영상 전체를 그리지만(다른 구간으로 건너뛸
  /// 수 있게), 시계의 잣대는 여기서 가져온다.
  final Duration start;
  final Duration end;
  final ValueChanged<Duration> onSeek;

  /// 구간 재생인지. 구간 재생이면 시계가 0.1초까지 보일지를 영상 길이가
  /// 아니라 지금 구간의 길이로 가른다 - 구간 칩과 같은 잣대라야 한 화면에서
  /// 말이 엇갈리지 않는다(5차).
  final bool segmentScope;

  @override
  Widget build(BuildContext context) {
    final pos = engine.position;
    final total = engine.duration;

    double frac(double v, double max) =>
        (max <= 0 ? 0.0 : (v / max).clamp(0.0, 1.0));

    final posFrac =
        frac(pos.inMilliseconds.toDouble(), total.inMilliseconds.toDouble());

    final cs = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;

    final track = isLight
        ? cs.outlineVariant.withValues(alpha: 0.5)
        : Colors.white10; // 회색 트랙
    final prog = isLight ? cs.inversePrimary : Colors.white; // 채워지는 진행색

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        children: [
          // 화면 읽기가 이름 없이 '버튼'으로만 읽었다(안드로이드 점검 67번).
          Semantics(
            label: '재생 위치',
            value: '${_fmt(pos)} / ${_fmt(total)}',
            child: SizedBox(
              height: 22,
              child: LayoutBuilder(
                builder: (context, c) {
                  return Stack(
                    children: [
                      // 전체 회색 트랙
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: track,
                            borderRadius: BorderRadius.circular(AppRadius.full),
                          ),
                        ),
                      ),
                      // 진행 채움 (왼쪽부터 현재 위치까지)
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: posFrac),
                            duration:
                                const Duration(milliseconds: 100), // 부드러움 정도
                            builder: (context, animatedFrac, _) {
                              return FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: animatedFrac.clamp(0.0, 1.0),
                                child: RepaintBoundary(
                                  // 불필요한 리페인트 줄이기(선택)
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: prog,
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.full),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                      // 제스처(탭/드래그)로 전체 길이 기준 시킹
                      Positioned.fill(
                        child: SeekGestureLayer(
                          onSeek: (dx, width) {
                            final f = (dx / width).clamp(0.0, 1.0);
                            onSeek(Duration(
                              milliseconds: (total.inMilliseconds * f).round(),
                            ));
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),

          const SizedBox(height: 8),

          // 라벨: 현재 위치 / 전체 길이 (중앙 세그먼트 표시는 제거)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _timeLabel(engine.position, isLight),
              _timeLabel(engine.duration, isLight),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timeLabel(Duration d, bool isLight) {
    return Builder(
      builder: (context) => Text(
        _fmt(d),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isLight ? Colors.black54 : Colors.white70,
            ),
      ),
    );
  }

  String _fmt(Duration d) => clipPlayClock(
        d.inMilliseconds,
        totalMs: engine.duration.inMilliseconds,
        segmentMs: segmentScope ? (end - start).inMilliseconds : null,
      );
}
