import 'dart:math' as math;

import '../validators/clip_validator.dart';

/// 고른 영상(자르기 전). 여기서 쓸 부분을 골라 클립을 여러 개 만든다.
class VideoSource {
  const VideoSource({
    required this.path,
    required this.name,
    required this.size,
    required this.lengthMs,
    this.isAudio = false,
  });

  final String path;
  final String name;
  final int size;

  /// 못 재면 null. 그때는 쓸 부분을 고를 수 없다.
  final int? lengthMs;
  final bool isAudio;
}

/// 긴 영상에서 클립 하나로 쓸 부분. 클립 길이([maxMs])를 넘지 않는다.
class VideoPart {
  const VideoPart(this.startMs, this.endMs);

  /// [fromMs]부터 담을 수 있는 만큼. 남은 것이 거의 없으면 처음부터.
  factory VideoPart.from(int fromMs, {required int totalMs}) {
    final start = totalMs - fromMs < minMs ? 0 : math.max(0, fromMs);
    return VideoPart(start, math.min(start + maxMs, totalMs));
  }

  static const int maxMs = ClipValidator.maxDurationMs;
  static const int minMs = 1000;

  final int startMs;
  final int endMs;

  int get lengthMs => endMs - startMs;

  /// 자를 것 없이 영상 전체인지.
  bool covers(int totalMs) => startMs <= 0 && endMs >= totalMs;

  /// 시작을 [ms]로. 끝이 너무 가깝거나 멀어지면 끝도 따라 옮긴다.
  VideoPart withStart(int ms, {required int totalMs}) {
    final start = ms.clamp(0, math.max(0, totalMs - minMs)).toInt();
    final length = endMs - start;
    return VideoPart(
      start,
      length < minMs || length > maxMs
          ? math.min(start + maxMs, totalMs)
          : endMs,
    );
  }

  /// 끝을 [ms]로. 시작이 너무 가깝거나 멀어지면 시작도 따라 옮긴다.
  VideoPart withEnd(int ms, {required int totalMs}) {
    final end = ms.clamp(math.min(minMs, totalMs), totalMs).toInt();
    final length = end - startMs;
    return VideoPart(
      length < minMs || length > maxMs ? math.max(0, end - maxMs) : startMs,
      end,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoPart && other.startMs == startMs && other.endMs == endMs;

  @override
  int get hashCode => Object.hash(startMs, endMs);

  @override
  String toString() => 'VideoPart($startMs, $endMs)';
}

/// '40초', '5분', '1분 40초'.
String partLengthText(int ms) {
  final seconds = (ms / 1000).round();
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return [if (m > 0) '$m분', if (s > 0 || m == 0) '$s초'].join(' ');
}

/// 쓸 부분을 묻는다. 그만두면 null.
typedef ChooseVideoPart = Future<VideoPart?> Function(
    VideoSource source, int fromMs);
