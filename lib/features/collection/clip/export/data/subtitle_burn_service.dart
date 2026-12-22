// 클립에 자막을 구워 새 영상 파일을 만든다(5차, 사용자 요청).
//
// 계산(자막 글자·명령 조립)은 domain/subtitle_burn.dart에 있고, 여기서는
// 파일을 놓고 ffmpeg를 돌리는 일만 한다.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';
import 'package:parrokit/features/collection/clip/missing_video_text.dart';

/// 구운 결과. 실패하면 [path]가 null이고 [message]에 까닭이 있다.
class SubtitleBurnResult {
  const SubtitleBurnResult({this.path, this.message, this.canceled = false});

  final String? path;
  final String? message;
  final bool canceled;

  bool get isSuccess => path != null;
}

/// ffmpeg 한 번 돌린 결과.
enum BurnOutcome { success, canceled, failed }

/// ffmpeg를 돌리는 자리(정리 잡 반복 237).
///
/// 전에는 [SubtitleBurnService.burn]이 `FFmpegKit`을 직접 불러, 성공·취소·실패와
/// 진행 표시가 테스트에서 한 줄도 돌 수 없었다. 부르는 일만 여기로 떼어 내고,
/// 앱은 기본값([FfmpegBurnRunner])을 그대로 쓴다.
abstract class BurnRunner {
  /// [arguments]로 돌린다. 끝나면 [onDone], 도는 동안 [onTime](처리한 ms).
  Future<void> start(
    List<String> arguments, {
    required void Function(BurnOutcome outcome) onDone,
    required void Function(int timeMs) onTime,
  });

  /// 돌고 있는 작업을 멈춘다. 없으면 아무것도 안 한다.
  Future<void> cancel();
}

class FfmpegBurnRunner implements BurnRunner {
  /// 지금 돌고 있는 작업. 취소할 때 쓴다.
  FFmpegSession? _session;

  @override
  Future<void> start(
    List<String> arguments, {
    required void Function(BurnOutcome outcome) onDone,
    required void Function(int timeMs) onTime,
  }) async {
    _session = await FFmpegKit.executeWithArgumentsAsync(
      arguments,
      (session) async {
        _session = null;
        final code = await session.getReturnCode();
        if (ReturnCode.isSuccess(code)) {
          onDone(BurnOutcome.success);
          return;
        }
        if (ReturnCode.isCancel(code)) {
          onDone(BurnOutcome.canceled);
          return;
        }
        final logs = await session.getAllLogsAsString();
        AppLogger.w('[SubtitleBurn] 실패: ${logs?.split('\n').last}');
        onDone(BurnOutcome.failed);
      },
      null,
      (statistics) => onTime(statistics.getTime()),
    );
  }

  @override
  Future<void> cancel() async {
    final session = _session;
    if (session == null) return;
    await FFmpegKit.cancel(session.getSessionId());
  }
}

class SubtitleBurnService {
  SubtitleBurnService({BurnRunner? runner, bool? isAndroid})
      : _runner = runner ?? FfmpegBurnRunner(),
        _isAndroid = isAndroid ?? Platform.isAndroid;

  final BurnRunner _runner;

  /// 안드로이드면 인코더를 정해 준다(`androidBurnVideoCodec`). 테스트가 두
  /// 길을 다 보도록 받는다.
  final bool _isAndroid;

  /// 글꼴은 앱이 들고 있는 것을 쓴다. 기기 글꼴에 맡기면 한글이 깨진다.
  static const _fontAsset =
      'assets/fonts/IBMPlexSansKR/IBMPlexSansKR-SemiBold.ttf';
  static const _fontFileName = 'IBMPlexSansKR-SemiBold.ttf';

  /// 자막을 구운 새 영상을 만든다. [onProgress]는 0~1.
  Future<SubtitleBurnResult> burn({
    required String videoPath,
    required List<Segment> segments,
    required String clipTitle,
    required Duration videoLength,
    SubtitleBurnOptions options = const SubtitleBurnOptions(),
    void Function(double progress)? onProgress,
  }) async {
    final srt = buildSrt(segments, options);
    if (srt.isEmpty) {
      return const SubtitleBurnResult(message: '넣을 자막이 없어요.');
    }
    if (!await File(videoPath).exists()) {
      return const SubtitleBurnResult(message: videoMissingHint);
    }

    final workDir =
        Directory('${(await getTemporaryDirectory()).path}/subtitle-burn');
    if (!await workDir.exists()) await workDir.create(recursive: true);

    final subtitlePath = '${workDir.path}/subtitle.srt';
    await File(subtitlePath).writeAsString(srt);
    final fontsDir = await _ensureFontDir(workDir.path);
    final outputPath = '${workDir.path}/${exportFileName(clipTitle)}';

    final arguments = burnArguments(
      inputPath: videoPath,
      subtitlePath: subtitlePath,
      fontsDir: fontsDir,
      outputPath: outputPath,
      videoCodec: _isAndroid ? androidBurnVideoCodec : const [],
    );

    final totalMs = videoLength.inMilliseconds;
    final completer = Completer<SubtitleBurnResult>();
    await _runner.start(
      arguments,
      onDone: (outcome) {
        switch (outcome) {
          case BurnOutcome.success:
            onProgress?.call(1);
            completer.complete(SubtitleBurnResult(path: outputPath));
          case BurnOutcome.canceled:
            completer.complete(const SubtitleBurnResult(canceled: true));
          case BurnOutcome.failed:
            completer.complete(
                const SubtitleBurnResult(message: '자막을 넣지 못했어요. 다시 시도해 주세요.'));
        }
      },
      onTime: (done) {
        if (totalMs <= 0 || onProgress == null) return;
        onProgress((done / totalMs).clamp(0.0, 0.99));
      },
    );
    return completer.future;
  }

  /// 돌고 있는 작업을 멈춘다. 멈추면 burn이 canceled로 끝난다.
  Future<void> cancel() => _runner.cancel();

  /// 앱 안의 글꼴을 파일로 꺼내 둔다. ffmpeg는 자산 번들을 읽지 못한다.
  Future<String> _ensureFontDir(String workDirPath) async {
    final dir = Directory('$workDirPath/fonts');
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('${dir.path}/$_fontFileName');
    if (!await file.exists()) {
      final bytes = await rootBundle.load(_fontAsset);
      await file.writeAsBytes(bytes.buffer.asUint8List());
    }
    return dir.path;
  }

  /// 내보내고 남은 파일을 지운다. 영상이라 꽤 크다.
  static Future<void> clearWorkDir() async {
    try {
      final dir =
          Directory('${(await getTemporaryDirectory()).path}/subtitle-burn');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (error) {
      AppLogger.w('[SubtitleBurn] 임시 파일을 지우지 못했어요: $error');
    }
  }

  /// FFmpegKit 로그를 앱 로그로 넘긴다(진단용). 켜 두면 로그가 많다.
  static void enableLogs() {
    FFmpegKitConfig.enableLogCallback(
        (log) => AppLogger.d('[SubtitleBurn] ${log.getMessage()}'));
  }
}
