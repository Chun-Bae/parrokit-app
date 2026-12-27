import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_path_utils.dart';
import 'package:parrokit/core/shared/utils/write_whole_file.dart';
import 'package:path/path.dart' as p;

import '../../domain/models/video_part.dart';

/// ffmpeg를 돌린다. 실패면 [ok]가 false, [detail]에 까닭.
typedef RunFfmpegArguments = Future<({bool ok, String detail})> Function(
    List<String> arguments);

/// 고른 영상에서 쓸 부분만 잘라 낸다.
///
/// 다시 굽지 않고 그대로 옮긴다. 5분짜리도 몇 초면 끝나고 화질이 그대로다.
/// 대신 영상은 아무 데서나 끊을 수 없어(그림이 온전한 자리에서만 시작할 수 있다)
/// 고른 시작보다 몇 초 앞에서 시작할 수 있다. 고른 부분이 빠지는 일은 없다.
class VideoCutService {
  const VideoCutService({this.run = _runFfmpeg});

  final RunFfmpegArguments run;

  /// [source]의 [part]를 같은 폴더에 새 파일로 만들고, 그 경로와 원래 영상의
  /// 어디서부터 들었는지(`fromMs`)를 돌려준다. 앞이 늘어나 담을 수 있는 길이를
  /// 넘으면 넘은 만큼 뒤를 줄여 다시 자른다.
  Future<({String path, int fromMs})> cut(
    VideoSource source,
    VideoPart part, {
    required Future<int?> Function(String path) durationOf,
  }) async {
    final path = await _cut(source, part.startMs, part.lengthMs);
    final ms = await durationOf(path);
    // 못 읽으면 어림한다. 달라고 한 것보다 긴 만큼이 앞에 더 든 것이다. 뒤에도
    // 몇 장이 더 들어 0.1~0.4초 빗나간다.
    final extra = math.max(0, (ms ?? 0) - part.lengthMs);
    final fromMs = await _startOf(source, part.startMs) ??
        math.max(0, part.startMs - extra);
    if (ms == null || ms <= VideoPart.maxMs) {
      return (path: path, fromMs: fromMs);
    }
    await deleteFileQuietly(File(path));
    final over = ms - VideoPart.maxMs + 100;
    return (
      path: await _cut(source, part.startMs, part.lengthMs - over),
      fromMs: fromMs,
    );
  }

  /// [startMs]에서 자른 영상의 0초가 [source]의 어디인지. 못 읽으면 null.
  ///
  /// 자를 때와 똑같이 찾아가, 처음 나오는 조각의 시각을 적게 한다. 어림하면 구간이
  /// 말보다 늦게 시작해 되풀이해 들을 때 첫소리가 잘린다.
  Future<int?> _startOf(VideoSource source, int startMs) async {
    final list = File('${source.path}_start.txt');
    try {
      final result = await run([
        '-y',
        '-ss', _seconds(startMs),
        '-i', source.path,
        '-t', '0.1',
        ..._streams(source),
        '-f', 'framecrc',
        list.path, //
      ]);
      if (!result.ok) return null;
      final first = firstPacketMs(await list.readAsString());
      return first == null ? null : (startMs + first).clamp(0, startMs);
    } catch (_) {
      return null;
    } finally {
      await deleteFileQuietly(list);
    }
  }

  /// ffmpeg의 framecrc 목록에서 가장 이른 조각의 시각. 고른 시작이 0이라, 그보다
  /// 앞이면 음수다.
  @visibleForTesting
  static int? firstPacketMs(String list) {
    final unit = <String, double>{};
    int? first;
    for (final row in list.split('\n')) {
      final base = RegExp(r'^#tb (\d+): (\d+)/(\d+)').firstMatch(row);
      if (base != null) {
        unit[base[1]!] = int.parse(base[2]!) / int.parse(base[3]!);
        continue;
      }
      final cells = row.split(',');
      final seconds = unit[cells.first.trim()];
      final ticks = cells.length > 1 ? int.tryParse(cells[1].trim()) : null;
      if (seconds == null || ticks == null) continue;
      final ms = (ticks * seconds * 1000).round();
      if (first == null || ms < first) first = ms;
    }
    return first;
  }

  /// 아이폰 영상에는 위치 같은 딴 줄기도 있어 그림과 소리만 옮긴다. 음악 파일의
  /// 표지 그림은 뺀다.
  static List<String> _streams(VideoSource source) => [
        if (!source.isAudio) ...['-map', '0:v:0?'],
        '-map',
        '0:a:0?',
        '-c',
        'copy',
      ];

  Future<String> _cut(VideoSource source, int startMs, int lengthMs) async {
    final out = p.join(
      p.dirname(source.path),
      '${DateTime.now().microsecondsSinceEpoch}_part'
      '${ClipPathUtils.videoExtensionOf(source.path)}',
    );
    final result = await run([
      '-y',
      '-ss',
      _seconds(startMs),
      '-i',
      source.path,
      '-t',
      _seconds(lengthMs),
      ..._streams(source),
      '-avoid_negative_ts',
      'make_zero',
      out,
    ]);
    if (!result.ok) {
      await deleteFileQuietly(File(out));
      throw Exception('영상 자르기 실패 ${result.detail}');
    }
    return out;
  }

  static String _seconds(int ms) => (ms / 1000).toStringAsFixed(3);

  static Future<({bool ok, String detail})> _runFfmpeg(
      List<String> arguments) async {
    final session = await FFmpegKit.executeWithArguments(arguments);
    final code = await session.getReturnCode();
    if (ReturnCode.isSuccess(code)) return (ok: true, detail: '');
    return (
      ok: false,
      detail: '($code)\n${await session.getAllLogsAsString()}'
    );
  }
}
