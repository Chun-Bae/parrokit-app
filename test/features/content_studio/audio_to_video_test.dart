// 오디오를 검은 화면 mp4로 바꾸기(정리 잡 반복 238).
//
// `audio_to_video.dart`는 38줄 중 0줄이 돌았다. `FFprobeKit`·`FFmpegKit`을 직접 불러서다.
// 반복 238에서 길이 재기·ffmpeg 돌리기를 바꿔 끼울 수 있게 했다(기본값은 그대로 플러그인).
//
// 묶는 약속:
// - mp4는 그대로, 오디오 여섯 가지(대소문자 무관)는 바꾸고, 그 밖은 그대로 통과
// - 입력이 없으면 던진다 / 같은 폴더에 `<이름>_a2v.mp4`, 있던 파일은 먼저 지운다
// - 길이를 재면 `-t 길이`를 넣고, 못 재거나(실패·숫자 아님·null) 넣지 않는다. `-shortest`는 늘
// - 경로는 따옴표로 감싼다(공백) / ffmpeg가 실패하면 코드·로그를 담아 던진다
//
// 실행: flutter test test/features/content_studio/audio_to_video_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/audio_to_video.dart';

void main() {
  late Directory dir;
  late List<String> commands;
  late List<String> probed;
  String? duration;
  Object? probeError;
  ({bool ok, String detail}) result = (ok: true, detail: '');

  FfmpegAudioToVideoService make() => FfmpegAudioToVideoService(
        probeDuration: (path) async {
          probed.add(path);
          if (probeError != null) throw probeError!;
          return duration;
        },
        runFfmpeg: (command) async {
          commands.add(command);
          return result;
        },
      );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('a2v dir');
    commands = [];
    probed = [];
    duration = '12.5';
    probeError = null;
    result = (ok: true, detail: '');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File audio(String name) => File('${dir.path}/$name')..writeAsBytesSync([0]);

  group('정규화(ensureMp4)', () {
    test('mp4는 그대로, 아무것도 안 부른다', () async {
      expect(await make().ensureMp4('/x/a.MP4'), '/x/a.MP4');
      expect(commands, isEmpty);
    });

    test('오디오 여섯 가지는 대소문자 없이 바꾼다', () async {
      for (final ext in ['.mp3', '.M4A', '.aac', '.wav', '.Flac', '.ogg']) {
        final path = audio('s$ext').path;
        final out = await make().ensureMp4(path);
        expect(out, '${dir.path}/s_a2v.mp4', reason: ext);
      }
      expect(commands, hasLength(6));
    });

    test('그 밖의 확장자는 그대로 통과', () async {
      expect(await make().ensureMp4('/x/a.mov'), '/x/a.mov');
      expect(await make().ensureMp4('/x/noext'), '/x/noext');
      expect(commands, isEmpty);
    });
  });

  group('바꾸기(convertToMp4)', () {
    test('입력이 없으면 던지고 아무것도 안 부른다', () async {
      await expectLater(
          make().convertToMp4('${dir.path}/none.mp3'), throwsException);
      expect(probed, isEmpty);
      expect(commands, isEmpty);
    });

    test('같은 폴더에 _a2v.mp4, 있던 파일은 먼저 지운다', () async {
      final input = audio('voice.mp3');
      final old = File('${dir.path}/voice_a2v.mp4')..writeAsStringSync('old');
      final out = await make().convertToMp4(input.path);
      expect(out, old.path);
      expect(old.existsSync(), isFalse, reason: 'ffmpeg가 만들 자리를 비운다');
    });

    test('길이를 재면 -t를 넣고, 경로는 따옴표로 감싼다(공백 폴더)', () async {
      final input = audio('voice.mp3');
      await make().convertToMp4(input.path);
      expect(probed, [input.path]);
      final cmd = commands.single;
      expect(cmd, contains('-i "${input.path}"'));
      expect(cmd, contains('-t 12.5 -shortest'));
      expect(cmd, contains('color=c=black:s=1280x720'));
      expect(cmd, endsWith('"${dir.path}/voice_a2v.mp4"'));
    });

    test('길이를 못 재면 -t 없이 -shortest만', () async {
      for (final setup in <void Function()>[
        () => duration = null,
        () => duration = 'N/A',
        () => probeError = Exception('probe'),
      ]) {
        commands.clear();
        duration = '12.5';
        probeError = null;
        setup();
        await make().convertToMp4(audio('v.mp3').path);
        expect(commands.single, isNot(contains(' -t ')));
        expect(commands.single, contains('-shortest'));
      }
    });

    test('ffmpeg가 실패하면 코드·로그를 담아 던진다', () async {
      result = (ok: false, detail: '(code: 1)\nInvalid data');
      await expectLater(
          make().convertToMp4(audio('v.mp3').path),
          throwsA(predicate((e) =>
              '$e'.contains('mp3 -> mp4 변환 실패 (code: 1)') &&
              '$e'.contains('Invalid data'))));
    });
  });

  // 안드로이드는 영상 인코더를 정하지 않으면 하드웨어 인코더가 골라져 그림 없는
  // mp4가 나왔다(안드로이드 점검 102번 — 음성 클립이 0초로 읽혀 바로 끝남).
  group('영상 인코더', () {
    test('안드로이드는 libx264로 굽는다', () async {
      final path = audio('voice.mp3').path;
      await FfmpegAudioToVideoService(
        probeDuration: (_) async => '12.5',
        runFfmpeg: (command) async {
          commands.add(command);
          return (ok: true, detail: '');
        },
        isAndroid: true,
      ).convertToMp4(path);
      expect(commands.single, contains('-c:v libx264'));
      expect(commands.single, contains('-pix_fmt yuv420p'));
      // 검은 화면은 1초에 10장으로 굽는다(소프트웨어 인코딩이라 빠르게).
      expect(commands.single, contains('color=c=black:s=1280x720:r=10'));
    });

    test('아이폰은 지금대로 둔다', () async {
      final path = audio('voice.mp3').path;
      await FfmpegAudioToVideoService(
        probeDuration: (_) async => '12.5',
        runFfmpeg: (command) async {
          commands.add(command);
          return (ok: true, detail: '');
        },
        isAndroid: false,
      ).convertToMp4(path);
      expect(commands.single, isNot(contains('-c:v')));
      expect(commands.single, isNot(contains(':r=10')));
    });
  });
}
