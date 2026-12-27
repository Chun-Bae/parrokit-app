import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/data/local/app_database.dart';

/// 소리만 이어 틀 때 넘길 자막 줄(알림·이어폰의 '이전/다음'이 옮겨 다닌다).
List<ClipLine> clipLinesOf(List<Segment> segments) => [
      for (final s in segments)
        (
          start: Duration(milliseconds: s.startMs),
          end: Duration(milliseconds: s.endMs),
        ),
    ];

/// [start]에서 시작하는 구간의 번호. 없거나 [start]가 null이면 null.
int? segmentIndexStartingAt(List<Segment> segments, Duration? start) {
  if (start == null) return null;
  final index = segments.indexWhere((s) => s.startMs == start.inMilliseconds);
  return index < 0 ? null : index;
}

/// 이보다 오래 들은 줄이면 줄 처음이 아니라 듣던 자리에서 잇는다. 한 줄이 몇
/// 분인 클립도 있다.
const resumeInsideLineAfter = Duration(seconds: 15);

/// 보던 자리([place])에서 이어 볼 줄과 자리. 처음부터 볼 것이면 null.
///
/// 말 중간에서 이으면 알아듣기 어려워 듣던 줄의 처음으로 간다. 말 없는 사이에서
/// 나갔으면 다음 줄, 마지막 줄까지 다 봤으면 처음부터다.
({int index, Duration at})? resumePoint(
    List<Segment> segments, Duration? place) {
  if (place == null || segments.isEmpty) return null;
  final ms = place.inMilliseconds;
  final lastEnd = segments.map((s) => s.endMs).reduce((a, b) => a > b ? a : b);
  if (ms >= lastEnd - 300) return null;

  var index = segments.indexWhere((s) => s.startMs <= ms && ms < s.endMs);
  if (index < 0) index = segments.indexWhere((s) => s.startMs > ms);
  if (index < 0) return null;
  final start = Duration(milliseconds: segments[index].startMs);
  final inside = place - start;
  if (inside > resumeInsideLineAfter) return (index: index, at: place);
  return index == 0 ? null : (index: index, at: start);
}

/// [position]에 보이는 줄. 말 없는 사이면 방금 지난 줄, 첫 줄 앞이면 0.
int lineShownAt(List<Segment> segments, Duration position) {
  final ms = position.inMilliseconds;
  final inside = segments.indexWhere((s) => s.startMs <= ms && ms < s.endMs);
  if (inside >= 0) return inside;
  final passed = segments.lastIndexWhere((s) => s.startMs <= ms);
  return passed < 0 ? 0 : passed;
}
