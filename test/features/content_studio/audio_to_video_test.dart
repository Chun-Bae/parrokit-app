// 오디오를 검은 화면 mp4로 바꾸기(정리 잡 반복 238).
//
// `audio_to_video.dart`는 38줄 중 0줄이 돌았다. `FFprobeKit`·`FFmpegKit`을 직접 불러서다.
// 반복 238에서 길이 재기·ffmpeg 돌리기를 바꿔 끼울 수 있게 했다(기본값은 그대로 플러그인).
//
// 묶는 약속:
// - 음성 확장자(대소문자 무관)와 그림 없는 영상 파일은 바꾸고, 그 밖은 그대로 통과
// - 입력이 없으면 던진다 / 같은 폴더에 `<이름>_a2v.mp4`, 있던 파일은 먼저 지운다
// - 길이를 재면 `-t 길이`를 넣고, 못 재거나(실패·숫자 아님·null) 넣지 않는다. `-shortest`는 늘
// - 경로는 따옴표로 감싼다(공백) / ffmpeg가 실패하면 코드·로그를 담아 던진다
//
// 실행: flutter test test/features/content_studio/audio_to_video_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/video_picker_files.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/audio_to_video.dart';

void main() {
  late Directory dir;
  late List<String> commands;
  late List<String> probed;
  String? duration;
  Object? probeError;
  ({bool ok, String detail}) result = (ok: true, detail: '');
  Future<bool?> Function(String path) hasPicture = (_) async => true;

  FfmpegAudioToVideoService make() => FfmpegAudioToVideoService(
        probeHasPicture: (path) => hasPicture(path),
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
    hasPicture = (_) async => true;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File audio(String name) => File('${dir.path}/$name')..writeAsBytesSync([0]);

  group('정규화(ensureMp4)', () {
    test('그림이 있는 mp4는 그대로 둔다', () async {
      expect(await make().ensureMp4('/x/a.MP4'), '/x/a.MP4');
      expect(commands, isEmpty);
    });

    // 전에는 여섯 가지만 바꿔서 opus·amr는 그대로 담겼다(손님 눈 목록 28 '코2').
    test('고를 수 있는 음성은 모두 대소문자 없이 바꾼다', () async {
      final all = [...pickableAudioExtensions, 'M4A', 'Opus'];
      for (final ext in all) {
        final path = audio('s.$ext').path;
        final out = await make().ensureMp4(path);
        expect(out, '${dir.path}/s_a2v.mp4', reason: ext);
      }
      expect(commands, hasLength(all.length));
    });

    // 통화·음성 녹음 앱이 이렇게 저장한다. 플레이어에 흰 네모가 떴다('코2').
    test('이름은 영상이어도 그림이 없으면 바꾼다', () async {
      hasPicture = (_) async => false;
      for (final name in ['call.mp4', 'memo.3gp', 'noext']) {
        final path = audio(name).path;
        expect(await make().ensureMp4(path), endsWith('_a2v.mp4'));
      }
      expect(commands, hasLength(3));
    });

    test('그림이 있는지 모르면 그대로 둔다', () async {
      hasPicture = (_) async => null;
      expect(await make().ensureMp4('/x/a.mp4'), '/x/a.mp4');
      hasPicture = (_) async => throw Exception('probe');
      expect(await make().ensureMp4('/x/a.mp4'), '/x/a.mp4');
      expect(commands, isEmpty);
    });

    test('붙은 표지 한 장은 그림으로 치지 않는다', () {
      const sound = {'codec_type': 'audio'};
      const cover = {
        'codec_type': 'video',
        'disposition': {'attached_pic': 1}
      };
      const video = {
        'codec_type': 'video',
        'disposition': {'attached_pic': 0}
      };
      expect(hasMovingPicture([sound]), isFalse);
      expect(hasMovingPicture([sound, cover]), isFalse);
      expect(hasMovingPicture([sound, cover, video]), isTrue);
      expect(
          hasMovingPicture([
            {'codec_type': 'video'}
          ]),
          isTrue);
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

    // 폰이 꽉 차 멈춘 것이면('마3', 12-26) 반쯤 만든 영상이 자리를 더 먹는다.
    test('폰이 꽉 차 멈추면 만들던 영상을 치우고, 화면은 공간 탓을 한다', () async {
      final service = FfmpegAudioToVideoService(
        probeHasPicture: (_) async => false,
        probeDuration: (_) async => '1',
        runFfmpeg: (_) async {
          File('${dir.path}/v_a2v.mp4').writeAsStringSync('half');
          return (
            ok: false,
            detail:
                '(code: 228)\nError writing trailer: No space left on device'
          );
        },
      );
      Object? error;
      try {
        await service.convertToMp4(audio('v.mp3').path);
      } catch (e) {
        error = e;
      }
      expect(userErrorMessage(error!, fallback: 'x'), diskFullMessage);
      expect(File('${dir.path}/v_a2v.mp4').existsSync(), isFalse);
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
      // 검은 화면은 가볍게 굽는다(소프트웨어 인코딩이라 기다리는 시간이 된다).
      expect(commands.single, contains('color=c=black:s=1280x720:r=5 '));
      expect(commands.single, contains('-preset ultrafast'));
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
