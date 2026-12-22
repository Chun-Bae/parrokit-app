// 자막 굽기 서비스: 파일을 놓고 ffmpeg를 돌려 결과를 알린다(정리 잡 반복 237).
//
// `subtitle_burn_service.dart`는 51줄 중 2줄만 돌았다. ffmpeg를 직접 불러서다. 반복 237에서 부르는
// 일만 `BurnRunner`로 떼어 냈다(앱은 기본값 `FfmpegBurnRunner`를 그대로 쓴다). 자막 글자·명령
// 조립은 `subtitle_burn_test.dart`가 묶었다.
//
// 묶는 약속:
// - 넣을 자막이 없거나 영상 파일이 없으면 ffmpeg를 부르지 않고 까닭을 돌려준다
// - 부르기 전에 자막 파일과 **앱 글꼴 파일**을 작업 폴더에 놓고, 그 경로로 명령을 만든다
// - 성공이면 결과 경로와 진행 1 / 취소면 canceled / 실패면 다시 하라는 말
// - 진행은 처리한 시간 ÷ 영상 길이, 끝나기 전에는 0.99를 넘지 않고, 길이를 모르면 알리지 않는다
// - 취소는 부르는 쪽에 넘기고, 작업 폴더는 통째로 지울 수 있다
//
// 실행: flutter test test/features/collection/subtitle_burn_service_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/data/subtitle_burn_service.dart';
import 'package:parrokit/features/collection/clip/missing_video_text.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getTemporaryPath() async => dir;
}

class _Runner implements BurnRunner {
  List<String>? arguments;
  BurnOutcome outcome = BurnOutcome.success;
  List<int> times = const [];
  int cancels = 0;

  @override
  Future<void> start(
    List<String> arguments, {
    required void Function(BurnOutcome outcome) onDone,
    required void Function(int timeMs) onTime,
  }) async {
    this.arguments = arguments;
    for (final t in times) {
      onTime(t);
    }
    onDone(outcome);
  }

  @override
  Future<void> cancel() async => cancels++;
}

Segment _seg(int start, int end, String text) => Segment(
    id: start,
    clipId: 1,
    startMs: start,
    endMs: end,
    original: text,
    pron: '',
    trans: '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late File video;
  late _Runner runner;
  late SubtitleBurnService service;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('burn');
    PathProviderPlatform.instance = _Paths(tmp.path);
    video = File('${tmp.path}/in.mp4')..writeAsBytesSync([0]);
    runner = _Runner();
    service = SubtitleBurnService(runner: runner);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<SubtitleBurnResult> burn({
    List<Segment>? segments,
    String? path,
    Duration length = const Duration(seconds: 10),
    void Function(double)? onProgress,
  }) =>
      service.burn(
        videoPath: path ?? video.path,
        segments: segments ?? [_seg(0, 1000, 'Hello')],
        clipTitle: '여행 클립',
        videoLength: length,
        onProgress: onProgress,
      );

  test('넣을 자막이 없으면 부르지 않는다', () async {
    final result = await burn(segments: [_seg(0, 1000, '   ')]);
    expect(result.isSuccess, isFalse);
    expect(result.message, '넣을 자막이 없어요.');
    expect(runner.arguments, isNull);
  });

  test('영상 파일이 없으면 부르지 않는다', () async {
    final result = await burn(path: '${tmp.path}/gone.mp4');
    expect(result.message, videoMissingHint);
    expect(runner.arguments, isNull);
  });

  test('자막·글꼴 파일을 작업 폴더에 놓고 그 경로로 명령을 만든다', () async {
    final result = await burn();
    final work = '${tmp.path}/subtitle-burn';
    final srt = File('$work/subtitle.srt');
    expect(srt.readAsStringSync(), contains('Hello'));
    expect(File('$work/fonts/IBMPlexSansKR-SemiBold.ttf').lengthSync(),
        greaterThan(1000),
        reason: '앱 글꼴을 파일로 꺼내 둔다(ffmpeg는 자산을 못 읽는다)');
    expect(runner.arguments, contains(video.path));
    expect(runner.arguments!.join(' '), contains('subtitle.srt'));
    expect(runner.arguments!.join(' '), contains('$work/fonts'));
    expect(result.path, startsWith('$work/'));
    expect(runner.arguments, contains(result.path));
    expect(result.path, contains('여행 클립'));
  });

  // 안드로이드 ffmpeg가 스스로 고른 h264_mediacodec은 영상 프레임 0개로 성공해
  // 소리만 든 파일이 나왔다(안드로이드 점검 46번). 안드로이드에선 libx264를
  // 정해 주고, 아이폰은 지금대로 둔다.
  test('안드로이드면 libx264로 굽고, 아니면 인코더를 정하지 않는다', () async {
    final android = _Runner();
    await SubtitleBurnService(runner: android, isAndroid: true).burn(
      videoPath: video.path,
      segments: [_seg(0, 1000, 'Hi')],
      clipTitle: 'c',
      videoLength: const Duration(seconds: 1),
    );
    expect(android.arguments, containsAllInOrder(['-c:v', 'libx264']));
    expect(android.arguments, containsAllInOrder(['-pix_fmt', 'yuv420p']));

    final other = _Runner();
    await SubtitleBurnService(runner: other, isAndroid: false).burn(
      videoPath: video.path,
      segments: [_seg(0, 1000, 'Hi')],
      clipTitle: 'c',
      videoLength: const Duration(seconds: 1),
    );
    expect(other.arguments, isNot(contains('-c:v')));
  });

  test('성공이면 결과 경로와 진행 1', () async {
    final progress = <double>[];
    final result = await burn(onProgress: progress.add);
    expect(result.isSuccess, isTrue);
    expect(progress.last, 1);
  });

  test('취소면 canceled, 실패면 다시 하라는 말', () async {
    runner.outcome = BurnOutcome.canceled;
    final canceled = await burn();
    expect(canceled.canceled, isTrue);
    expect(canceled.isSuccess, isFalse);

    runner.outcome = BurnOutcome.failed;
    final failed = await burn();
    expect(failed.isSuccess, isFalse);
    expect(failed.canceled, isFalse);
    expect(failed.message, '자막을 넣지 못했어요. 다시 시도해 주세요.');
  });

  test('진행은 처리한 시간 ÷ 길이, 끝나기 전에는 0.99까지', () async {
    runner.times = [2500, 5000, 20000];
    runner.outcome = BurnOutcome.failed;
    final progress = <double>[];
    await burn(onProgress: progress.add);
    expect(progress, [0.25, 0.5, 0.99]);
  });

  test('길이를 모르면 진행을 알리지 않는다', () async {
    runner.times = [1000];
    final progress = <double>[];
    await burn(length: Duration.zero, onProgress: progress.add);
    expect(progress, [1], reason: '끝났을 때의 1만');
  });

  test('취소는 부르는 쪽에 넘긴다', () async {
    await service.cancel();
    expect(runner.cancels, 1);
  });

  test('작업 폴더는 통째로 지운다', () async {
    await burn();
    expect(Directory('${tmp.path}/subtitle-burn').existsSync(), isTrue);
    await SubtitleBurnService.clearWorkDir();
    expect(Directory('${tmp.path}/subtitle-burn').existsSync(), isFalse);
  });

  test('앱은 기본으로 ffmpeg 부르는 쪽을 쓴다', () {
    final src = File(
            'lib/features/collection/clip/export/data/subtitle_burn_service.dart')
        .readAsStringSync();
    expect(src, contains('_runner = runner ?? FfmpegBurnRunner()'));
  });
}
