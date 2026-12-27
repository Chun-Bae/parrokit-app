// ============================================================================
// lib/features/_content/editor/data/services/audio_to_video.dart
// ============================================================================
//
// [역할]
// 오디오 파일을 비디오(mp4)로 변환하는 서비스.
// FFmpeg 기반 구현. 검은 화면에 오디오 트랙 합성.
//
// [레이어]
// Data Layer > Services
// ============================================================================

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'dart:io';
import 'package:path/path.dart' as p;

import 'package:parrokit/core/shared/utils/write_whole_file.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/video_picker_files.dart'
    show pickableAudioExtensions;

abstract class AudioToVideoService {
  /// mp3 → mp4 변환하고 mp4 경로를 반환
  Future<String> convertToMp4(String mp3Path);

  /// 음성이면(이름이 영상이어도 그림이 없으면) 변환하고, 영상이면 그대로 반환
  Future<String> ensureMp4(String path);
}

/// 오디오 길이(초, 글)를 재는 일. 모르면 null.
typedef ProbeAudioDuration = Future<String?> Function(String path);

/// 파일에 움직이는 그림이 있는지. 모르면 null.
typedef ProbeHasPicture = Future<bool?> Function(String path);

/// ffmpeg 명령 한 줄을 돌린다. 실패면 [ok]가 false, [detail]에 코드와 로그.
typedef RunFfmpegCommand = Future<({bool ok, String detail})> Function(
    String command);

/// ffmpeg 기반 mp3 → mp4 변환 서비스 구현
///
/// 길이 재기와 ffmpeg 돌리기는 바꿔 끼울 수 있다(정리 잡 반복 237의 자막 굽기와
/// 같은 까닭, 반복 238). 전에는 `FFprobeKit`·`FFmpegKit`을 직접 불러 이 파일이
/// 테스트에서 한 줄도 안 돌았다. 앱은 기본값(플러그인)을 그대로 쓴다.
class FfmpegAudioToVideoService implements AudioToVideoService {
  FfmpegAudioToVideoService({
    ProbeAudioDuration? probeDuration,
    ProbeHasPicture? probeHasPicture,
    RunFfmpegCommand? runFfmpeg,
    bool? isAndroid,
  })  : _probeDuration = probeDuration ?? _ffprobeDuration,
        _probeHasPicture = probeHasPicture ?? _ffprobeHasPicture,
        _runFfmpeg = runFfmpeg ?? _ffmpegRun,
        _isAndroid = isAndroid ?? Platform.isAndroid;

  final ProbeAudioDuration _probeDuration;
  final ProbeHasPicture _probeHasPicture;
  final RunFfmpegCommand _runFfmpeg;

  /// 안드로이드는 영상 인코더를 libx264로 정한다(안드로이드 점검 102번, 12-21).
  /// 정하지 않으면 ffmpeg가 하드웨어 인코더(`h264_mediacodec`)를 골라, 에뮬레이터
  /// 에서는 그림이 한 장도 없는 mp4가 나왔다 - 음성 파일로 만든 클립이 길이 0초로
  /// 읽혀 0.2초 만에 재생이 끝났다. 자막 굽기(46번)와 같은 까닭이다.
  final bool _isAndroid;

  /// 검은 화면은 가장 빠른 설정으로 구워도 똑같이 검다. 소프트웨어로 굽는 동안
  /// 손님은 '불러오는 중'만 보고 기다린다. 1초에 5장이면 자막을 구워 내보낼 때도
  /// 0.2초 안에 맞게 바뀐다. 전(10장, veryfast)의 절반쯤 걸린다 - 맥 한 코어로
  /// 4분 음성 4.8초→2.6초('코2', 12-26).
  static const _androidVideoCodec = [
    '-c:v',
    'libx264',
    '-preset',
    'ultrafast',
    '-pix_fmt',
    'yuv420p',
  ];

  static Future<String?> _ffprobeDuration(String path) async {
    final mediaInfoSession = await FFprobeKit.getMediaInformation(path);
    return mediaInfoSession.getMediaInformation()?.getDuration();
  }

  static Future<bool?> _ffprobeHasPicture(String path) async {
    final session = await FFprobeKit.getMediaInformation(path);
    final streams = session.getMediaInformation()?.getStreams();
    if (streams == null || streams.isEmpty) return null;
    return hasMovingPicture([
      for (final s in streams) s.getAllProperties() ?? const {},
    ]);
  }

  static Future<({bool ok, String detail})> _ffmpegRun(String command) async {
    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();
    if (ReturnCode.isSuccess(returnCode)) return (ok: true, detail: '');
    final logs = await session.getAllLogs();
    final logText = logs.map((l) => l.getMessage()).join('\n');
    return (ok: false, detail: '(code: $returnCode)\n$logText');
  }

  /// mp3 -> mp4 변환
  ///
  /// - input: mp3 파일 경로
  /// - output: 같은 디렉토리에 `<원래이름>_a2v.mp4` 생성 후 그 경로 반환
  @override
  Future<String> convertToMp4(String mp3Path) async {
    final inputFile = File(mp3Path);
    if (!await inputFile.exists()) {
      throw Exception('입력 mp3 파일이 존재하지 않습니다: $mp3Path');
    }

    final dir = inputFile.parent.path;
    final baseName = p.basenameWithoutExtension(mp3Path);
    final outputPath = p.join(dir, '${baseName}_a2v.mp4');

    // 이미 동일 이름의 mp4가 있다면 먼저 삭제 (원하면 덮어쓰기 옵션만으로도 가능)
    final outputFile = File(outputPath);
    if (await outputFile.exists()) {
      await outputFile.delete();
    }

    // 1. 오디오 길이 측정 (ffprobe)
    String? durationStr;
    try {
      final d = await _probeDuration(mp3Path);
      if (d != null && double.tryParse(d) != null) {
        durationStr = d;
      }
    } catch (e) {
      AppLogger.w(
          'AudioToVideo: Duration probe failed. Fallback to -shortest. $e');
    }

    // ffmpeg 명령:
    // - 검은 화면(1280x720)을 비디오 트랙으로 생성
    // - 오디오(mp3)를 함께 mux해서 mp4 컨테이너로 출력
    //
    // -t <duration>: 오디오 길이만큼만 영상 생성 (가장 정확)
    // -shortest: 혹시 모를 오차 대비 안전장치
    final cmd = [
      '-y', // 기존 파일 덮어쓰기
      '-i', _wrapPath(mp3Path),
      '-f',
      'lavfi',
      '-i',
      _isAndroid ? 'color=c=black:s=1280x720:r=5' : 'color=c=black:s=1280x720',
      if (durationStr != null) ...['-t', durationStr],
      '-shortest',
      if (_isAndroid) ..._androidVideoCodec,
      '-c:a',
      'aac',
      _wrapPath(outputPath),
    ].join(' ');

    final run = await _runFfmpeg(cmd);

    if (!run.ok) {
      // 반쯤 만든 영상은 바로 치운다. 공간이 모자라 멈춘 것이면 더 채운다.
      await deleteFileQuietly(outputFile);
      throw Exception(
        'mp3 -> mp4 변환 실패 ${run.detail}',
      );
    }

    return outputPath;
  }

  /// 음성이면 검은 화면 mp4로 바꾸고, 영상이면 그대로 돌려준다.
  ///
  /// 전에는 여섯 가지 확장자만 바꿨다. 고르기 창이 받아 주는 opus·amr 같은 음성과,
  /// 이름은 mp4·3gp인데 소리만 든 파일(통화·음성 녹음 앱)은 그대로 담겨서,
  /// 플레이어에 흰 네모가 뜨고 자막이 안 보였다(손님 눈 목록 28 '코2', 12-26).
  @override
  Future<String> ensureMp4(String path) async {
    final ext = p.extension(path).toLowerCase();
    if (ext.isNotEmpty && pickableAudioExtensions.contains(ext.substring(1))) {
      return convertToMp4(path);
    }

    bool? hasPicture;
    try {
      hasPicture = await _probeHasPicture(path);
    } catch (e) {
      AppLogger.w('AudioToVideo: picture probe failed. $e');
    }
    // 모르면 그대로 둔다. 못 여는 파일은 재생기가 알린다.
    return hasPicture == false ? convertToMp4(path) : path;
  }

  /// 공백/특수문자 경로를 위해 ffmpeg 인자에서 쓸 수 있게 래핑
  String _wrapPath(String path) {
    // 단순하게 큰따옴표로 감싸기
    return '"$path"';
  }
}

/// ffprobe가 준 줄기들([streams]) 가운데 움직이는 그림이 있는지. 음악 파일에 붙은
/// 표지 한 장(attached_pic)은 그림으로 치지 않는다.
bool hasMovingPicture(List<Map<dynamic, dynamic>> streams) => streams.any((s) {
      if (s['codec_type'] != 'video') return false;
      final disposition = s['disposition'];
      return disposition is! Map || disposition['attached_pic'] != 1;
    });
