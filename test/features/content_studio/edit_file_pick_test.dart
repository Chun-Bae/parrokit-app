// 자막 만들기의 영상 고르기·지우기와 파형 셈(정리 잡 반복 235).
//
// `edit_file_mixin.dart`는 132줄 중 41줄만 돌았다. 고르기는 사진·파일 두 길이 같은
// 뒷일(`_afterPick`)을 하고, 오디오면 mp4로 바꾸되 **바꾸기 전 경로를 자동 자막용으로
// 남긴다**. 파형 셈(`waveformFromPcm`)은 private static이라 테스트로 부를 수 없어서
// 반복 235에서 위로 꺼냈다(셈은 그대로).
//
// 실행: flutter test test/features/content_studio/edit_file_pick_test.dart
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/features/content-studio/captioning/data/ports/video_picker_port.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/audio_to_video.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/file_staging_service.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/video_cut_service.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/video_meta_service.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/extract_duration_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/extract_thumbnail_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/pick_video_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/video_part.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/mixins/edit_file_mixin.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

final _log = <String>[];

class _Staging extends FileStagingService {
  final staged = <String>{};
  Object? failWith;
  @override
  Future<String> stageFromPath(String srcPath, {String? suggestedName}) async {
    _log.add('stage $srcPath');
    if (failWith != null) throw failWith!;
    final path = '/staging/$suggestedName';
    staged.add(path);
    return path;
  }

  @override
  Future<String> adoptPickerCopy(String pickedPath,
      {String? suggestedName}) async {
    _log.add('adopt $pickedPath');
    final path = '/staging/$suggestedName';
    staged.add(path);
    return path;
  }

  @override
  bool isInStaging(String path) => staged.contains(path);

  @override
  Future<void> discard(String stagedPath) async {
    _log.add('discard $stagedPath');
    staged.remove(stagedPath);
  }

  @override
  Future<void> discardPickerCopy(String pickedPath) async =>
      _log.add('drop copy $pickedPath');
}

class _Audio implements AudioToVideoService {
  Object? failWith;
  @override
  Future<String> ensureMp4(String path) async {
    _log.add('mp4 $path');
    if (failWith != null) throw failWith!;
    return path.endsWith('.mp3') ? path.replaceAll('.mp3', '.mp4') : path;
  }

  @override
  Future<String> convertToMp4(String mp3Path) => throw UnimplementedError();
}

class _Meta implements VideoMetaService {
  int? duration = 4200;
  @override
  Future<Uint8List?> thumbnail(String path) async {
    _log.add('thumb $path');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<int?> durationMs(String path) async {
    _log.add('duration $path');
    return duration;
  }
}

class _Picker implements VideoPickerPort {
  _Picker(this.name);
  final String name;
  PickedVideo? next;
  Object? failWith;

  /// 고른 영상을 베끼는 동안을 흉내 낸다.
  Completer<void>? copying;
  @override
  Future<PickedVideo?> pick(PickSource from) async {
    _log.add('pick $name');
    await copying?.future;
    if (failWith != null) throw failWith!;
    return next;
  }
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getTemporaryPath() async => dir;
  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

/// 자른 조각을 진짜 파일로 남긴다(크기를 재므로).
class _Cutter extends VideoCutService {
  _Cutter(this.staging, this.dir);
  final _Staging staging;
  final String dir;
  Object? failWith;
  var count = 0;
  @override
  Future<({String path, int fromMs})> cut(VideoSource source, VideoPart part,
      {required Future<int?> Function(String path) durationOf}) async {
    _log.add('cut ${source.path} $part');
    if (failWith != null) throw failWith!;
    final ext = source.path.substring(source.path.lastIndexOf('.'));
    final path = '$dir/part${++count}$ext';
    File(path).writeAsBytesSync([1, 2, 3]);
    staging.staged.add(path);
    return (path: path, fromMs: part.startMs);
  }
}

class _Vm extends ChangeNotifier with EditFileMixin {
  _Vm(this.staging, this.audioToVideo, this.meta, this.files, this.gallery);
  @override
  final FileStagingService staging;
  @override
  final AudioToVideoService audioToVideo;
  final _Meta meta;
  final _Picker files;
  final _Picker gallery;
  @override
  late final ExtractThumbnailUseCase extractThumb =
      ExtractThumbnailUseCase(meta);
  @override
  late final ExtractDurationUseCase extractDuration =
      ExtractDurationUseCase(meta);
  @override
  late final PickVideoUseCase pickVideo =
      PickVideoUseCase(files: files, gallery: gallery);
  @override
  final TextEditingController durationCtl = TextEditingController();
  @override
  late final _Cutter videoCut = _Cutter(staging as _Staging,
      Directory.systemTemp.createTempSync('edit_cut').path);

  /// 알림은 provider 쪽 showToast로 낸다(반복 489). 받은 것을 적는다.
  final toasts = <String>[];
  @override
  void showToast(String msg) => toasts.add(msg);

  @override
  Future<void> clearPickerLeftovers() async => _log.add('clear leftovers');

  bool closed = false;
  @override
  bool get editorClosed => closed;
}

PickedVideo _picked(String path, String name) => PickedVideo(
    path: path, platformFile: PlatformFile(name: name, size: 99, path: path));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Staging staging;
  late _Audio audio;
  late _Meta meta;
  late _Picker files;
  late _Picker gallery;
  late _Vm vm;

  setUp(() {
    _log.clear();
    PathProviderPlatform.instance =
        _Paths(Directory.systemTemp.createTempSync('edit_file').path);
    staging = _Staging();
    audio = _Audio();
    meta = _Meta();
    files = _Picker('files');
    gallery = _Picker('gallery');
    vm = _Vm(staging, audio, meta, files, gallery);
  });

  group('고르기', () {
    test('안 고르면 아무것도 안 한다', () async {
      await vm.pickFromSandbox();
      expect(_log, ['pick files']);
      expect(vm.picked, isNull);
    });

    test('파일에서 고르면 옮겨 두고, 그 경로로 그림·길이를 읽어 칸에 적는다', () async {
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      final loading = <bool>[];
      vm.addListener(() => loading.add(vm.isVideoLoading));
      await vm.pickFromSandbox();
      expect(_log.take(6), [
        'pick files',
        'duration /raw/a.mp4',
        'stage /raw/a.mp4',
        'drop copy /raw/a.mp4',
        'mp4 /staging/a.mp4',
        'thumb /staging/a.mp4',
      ]);
      expect(vm.picked?.path, '/staging/a.mp4');
      expect(vm.picked?.name, 'a.mp4');
      expect(vm.thumb, [1, 2, 3]);
      expect(vm.durationCtl.text, '4200');
      expect(loading.first, isTrue);
      expect(vm.isVideoLoading, isFalse);
    });

    // 폰이 거의 찼을 때(손님 눈 목록 4 '어', 12-24 에뮬레이터): 고르기 플러그인이
    // 임시 사본을 쓰다 멈췄는데 화면에는 아무 말도 없었고, 반쯤 쓴 사본이 남아
    // 저장 공간이 0이 되자 1~2초 뒤 앱이 통째로 꺼졌다.
    test('고르다 실패하면 남은 사본을 치우고 까닭을 알린다', () async {
      files.failWith = PlatformException(
          code: 'unknown_path', message: 'Failed to retrieve path.');

      await vm.pickFromSandbox();

      expect(_log, ['pick files', 'clear leftovers']);
      expect(vm.toasts, [EditFileMixin.pickFailedMessage]);
      expect(vm.picked, isNull);
    });

    test('옮기다 저장 공간이 없어 멈추면 공간이 모자라다고 알린다', () async {
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      staging.failWith = const FileSystemException('writeFrom failed',
          '/staging/a.mp4', OSError('No space left on device', 28));

      await vm.pickFromSandbox();

      expect(_log, [
        'pick files',
        'duration /raw/a.mp4',
        'stage /raw/a.mp4',
        'clear leftovers',
      ]);
      expect(vm.toasts, [diskFullMessage]);
      expect(vm.picked, isNull);
    });

    test('사진에서 고르다 실패해도 같은 길로 알린다', () async {
      gallery.failWith = Exception('boom');
      await vm.pickFromPhotos();
      expect(vm.toasts, [EditFileMixin.pickFailedMessage]);
    });

    test('영상·음성이 아니면 고르지 않은 것으로 두고 알린다', () async {
      files.next = _picked('/raw/words.json', 'words.json');
      await vm.pickFromSandbox();
      expect(vm.picked, isNull);
      expect(_log, ['pick files', 'drop copy /raw/words.json']);
      expect(vm.toasts, ['영상이나 음성 파일을 골라 주세요.']);
    });

    test('확장자는 대문자여도, 이름에 없어도 받는다', () async {
      for (final name in ['A.MOV', 'clip']) {
        files.next = _picked('/raw/$name', name);
        await vm.pickFromSandbox();
        expect(vm.picked?.name, name);
      }
      expect(vm.toasts, isEmpty);
    });

    // 10분짜리를 골라도 그대로 열리고, 구간과 제목을 다 적은 뒤 '저장'을 눌러야
    // 안 된다고 했다(손님 눈 목록 29 '무2', 12-26).
    test('넣을 수 있는 길이를 넘으면 그 자리에서 알리고, 고르던 것은 그대로 둔다', () async {
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      await vm.pickFromSandbox();
      meta.duration = ClipValidator.maxDurationMs + 1;
      _log.clear();

      files.next = _picked('/raw/long.mp4', 'long.mp4');
      await vm.pickFromSandbox();
      gallery.next = _picked('/photos/long.mov', 'long.mov');
      await vm.pickFromPhotos();

      const guide = '5분 이하 영상만 넣을 수 있어요. 사진 앱에서 쓸 부분만 잘라 주세요.';
      expect(vm.toasts, [guide, guide]);
      expect(_log.where((l) => l.startsWith('stage')), isEmpty);
      expect(vm.picked?.name, 'a.mp4');
      expect(vm.durationCtl.text, '4200');
      expect(vm.isVideoLoading, isFalse);
    });

    test('긴 음성에는 사진 앱 이야기를 하지 않는다', () async {
      meta.duration = ClipValidator.maxDurationMs + 1;
      files.next = _picked('/raw/long.MP3', 'long.MP3');
      await vm.pickFromSandbox();
      expect(vm.toasts, [ClipValidator.tooLongMessage()]);
    });

    // 한 시간짜리를 고르면 폰이 통째로 베끼는 동안 화면이 영상 고르기
    // 그대로였다(손님 눈 목록 38 '페2', 12-26 에뮬레이터 30초).
    group('고른 영상을 베끼는 동안', () {
      /// 고르기 창이 앱을 덮었다가 닫힌다.
      void backFromPicker() {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          TestWidgetsFlutterBinding.instance
              .handleAppLifecycleStateChanged(state);
        }
      }

      test('고르기 창에서 돌아온 때부터 불러오는 중이고, 끝나면 꺼진다', () async {
        for (final (picker, pick) in [
          (files, vm.pickFromSandbox),
          (gallery, vm.pickFromPhotos),
        ]) {
          picker.copying = Completer<void>();
          final done = pick();
          expect(vm.isVideoLoading, isFalse, reason: '아직 고르지 않았다');
          backFromPicker();
          expect(vm.isVideoLoading, isTrue);
          picker.copying!.complete();
          await done;
          expect(vm.isVideoLoading, isFalse);
          backFromPicker();
          expect(vm.isVideoLoading, isFalse, reason: '다 고른 뒤에는 상관없다');
        }
      });

      test('아이폰은 돌아왔다는 신호가 없어 처음부터 켠다', () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        files
          ..next = _picked('/raw/a.mp4', 'a.mp4')
          ..copying = Completer<void>();
        final first = vm.pickFromSandbox();
        expect(vm.isVideoLoading, isTrue);
        files.copying!.complete();
        await first;

        files.copying = Completer<void>();
        final second = vm.pickFromSandbox();
        expect(vm.isVideoLoading, isFalse, reason: '바꾸는 중에는 쓰던 화면을 지킨다');
        expect(vm.isReplacingVideo, isTrue);

        // 기다리는 사이 또 고르면 받고 있던 것까지 잃는다(12-29).
        _log.clear();
        await vm.pickFromPhotos();
        expect(_log, isEmpty);
        expect(vm.toasts, ['새 영상을 불러오는 중이에요. 끝나면 또 바꿀 수 있어요.']);
        expect(vm.isReplacingVideo, isTrue);

        files.next = _picked('/raw/b.mp4', 'b.mp4');
        files.copying!.complete();
        await second;
        expect(vm.isReplacingVideo, isFalse);
        expect(vm.picked?.name, 'b.mp4');
      });

      test('바꾸다 그만두거나 실패해도 표시가 꺼지고 쓰던 영상은 남는다', () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        files.next = _picked('/raw/a.mp4', 'a.mp4');
        await vm.pickFromSandbox();

        files.next = null;
        await vm.pickFromSandbox();
        expect(vm.isReplacingVideo, isFalse);
        expect(vm.picked?.name, 'a.mp4');
        expect(vm.toasts, isEmpty);
      });

      test('화면을 닫았으면 사본을 버리고 아무 말도 안 한다', () async {
        files
          ..next = _picked('/raw/a.mp4', 'a.mp4')
          ..copying = Completer<void>();
        final done = vm.pickFromSandbox();
        vm.closed = true;
        files.copying!.complete();
        await done;
        expect(_log, ['pick files', 'drop copy /raw/a.mp4']);
        expect(vm.toasts, isEmpty);
      });
    });

    // 영상 하나에서 클립을 여러 개 만드는 사람(손님 눈 목록 49 '즈3', 12-27).
    group('쓸 부분을 고르는 화면이 있으면', () {
      late List<(String, int)> asked;
      VideoPart? answer;

      setUp(() {
        asked = [];
        answer = const VideoPart(60000, 90000);
        meta.duration = 60 * 60000;
        files.next = _picked('/raw/long.mp4', 'long.mp4');
        vm.choosePart = (source, fromMs) async {
          asked.add((source.path, fromMs));
          meta.duration = answer?.lengthMs;
          return answer;
        };
      });

      test('긴 영상은 물리치지 않고, 베끼지 않고 옮겨 와 묻고 자른다', () async {
        await vm.pickFromSandbox();
        final cut = '${vm.videoCut.dir}/part1.mp4';
        expect(asked, [('/staging/long.mp4', 0)]);
        expect(_log.take(5), [
          'pick files',
          'duration /raw/long.mp4',
          'adopt /raw/long.mp4',
          'cut /staging/long.mp4 VideoPart(60000, 90000)',
          'mp4 $cut',
        ]);
        expect(vm.picked?.path, cut);
        expect(vm.picked?.name, 'long.mp4');
        expect(vm.picked?.size, 3);
        expect(vm.originalStagedPath, cut);
        expect(vm.durationCtl.text, '30000');
        expect(vm.usedPart, answer);
        expect(vm.nextPartStart, 90000);
        expect(staging.staged, {'/staging/long.mp4', cut},
            reason: '다음 부분을 고르게 긴 영상을 남긴다');
        expect(vm.isVideoLoading, isFalse);
        expect(vm.toasts, isEmpty);
      });

      test('그만두면 옮겨 온 것을 치우고 쓰던 영상은 그대로 둔다', () async {
        meta.duration = 4200;
        files.next = _picked('/raw/a.mp4', 'a.mp4');
        await vm.pickFromSandbox();
        expect(asked, isEmpty, reason: '짧은 영상은 묻지 않는다');
        answer = null;
        meta.duration = 60 * 60000;
        files.next = _picked('/raw/long.mp4', 'long.mp4');
        await vm.pickFromSandbox();
        expect(vm.picked?.name, 'a.mp4');
        expect(staging.staged, {'/staging/a.mp4'});
        expect(vm.toasts, isEmpty);
      });

      test('다시 고르면 앞 조각을 치우고 새 조각을 건다', () async {
        await vm.pickFromSandbox();
        answer = const VideoPart(90000, 100000);
        await vm.pickPart(fromMs: vm.nextPartStart);
        expect(asked.last, ('/staging/long.mp4', 90000));
        expect(vm.picked?.path, endsWith('part2.mp4'));
        expect(staging.staged,
            {'/staging/long.mp4', '${vm.videoCut.dir}/part2.mp4'});

        answer = null;
        await vm.pickPart();
        expect(asked.last, ('/staging/long.mp4', 90000), reason: '쓰던 자리에서 연다');
        expect(vm.picked?.path, endsWith('part2.mp4'));
      });

      test('짧은 영상도 원하면 자르고, 통째로 되돌릴 수 있다', () async {
        meta.duration = 120000;
        files.next = _picked('/raw/a.mp4', 'a.mp4');
        await vm.pickFromSandbox();
        expect(vm.canChoosePart, isTrue);
        expect(vm.nextPartStart, isNull);
        await vm.pickPart();
        expect(vm.picked?.path, endsWith('part1.mp4'));
        answer = const VideoPart(0, 120000);
        await vm.pickPart();
        expect(vm.picked?.path, '/staging/a.mp4');
        expect(vm.usedPart, isNull);
        expect(staging.staged, {'/staging/a.mp4'});
      });

      test('못 자르면 알리고, 새로 고르던 긴 영상은 치운다', () async {
        vm.videoCut.failWith = Exception('ffmpeg');
        await vm.pickFromSandbox();
        expect(vm.picked, isNull);
        expect(staging.staged, isEmpty);
        expect(vm.toasts, [EditFileMixin.pickFailedMessage]);
        expect(vm.isVideoLoading, isFalse);
      });

      test('쓰던 영상을 다시 자르다 실패하면 쓰던 것을 그대로 둔다', () async {
        await vm.pickFromSandbox();
        vm.videoCut.failWith = Exception('ffmpeg');
        await vm.pickPart();
        expect(vm.picked?.path, endsWith('part1.mp4'));
        expect(staging.staged, hasLength(2));
        expect(vm.toasts, [EditFileMixin.cutFailedMessage]);
        expect(vm.isVideoLoading, isFalse);
      });

      test('긴 음성도 자른 뒤 영상으로 바꾼다', () async {
        files.next = _picked('/raw/talk.mp3', 'talk.mp3');
        await vm.pickFromSandbox();
        expect(vm.picked?.path, endsWith('part1.mp4'));
        expect(vm.originalStagedPath, endsWith('part1.mp3'));
      });

      test('지우면 긴 영상까지 모두 치운다', () async {
        await vm.pickFromSandbox();
        vm.removePicked();
        await pumpEventQueue();
        expect(staging.staged, isEmpty);
        expect(vm.canChoosePart, isFalse);
      });

      test('닫으면 모두, 다시 열 클립이면 그 조각만 남긴다', () async {
        await vm.pickFromSandbox();
        vm.discardStagedOnClose(keepPicked: true);
        await pumpEventQueue();
        expect(staging.staged, {'${vm.videoCut.dir}/part1.mp4'});
        vm.discardStagedOnClose();
        await pumpEventQueue();
        expect(staging.staged, isEmpty);
      });

      test('묻는 사이 화면이 닫히면 긴 영상을 치운다', () async {
        final waiting = Completer<VideoPart?>();
        vm.choosePart = (source, fromMs) => waiting.future;
        final done = vm.pickFromSandbox();
        await pumpEventQueue();
        expect(staging.staged, {'/staging/long.mp4'});
        vm.discardStagedOnClose(keepPicked: true);
        await pumpEventQueue();
        expect(staging.staged, isEmpty);
        vm.closed = true;
        waiting.complete(answer);
        await done;
        expect(vm.picked, isNull);
        expect(vm.toasts, isEmpty);
      });
    });

    test('딱 그 길이면 받는다', () async {
      meta.duration = ClipValidator.maxDurationMs;
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      await vm.pickFromSandbox();
      expect(vm.picked?.name, 'a.mp4');
      expect(vm.toasts, isEmpty);
    });

    test('사진에서 고르면 사진 쪽을 부른다', () async {
      gallery.next = _picked('/photos/b.mov', 'b.mov');
      await vm.pickFromPhotos();
      expect(_log.first, 'pick gallery');
      expect(vm.picked?.path, '/staging/b.mov');
    });

    test('오디오는 mp4로 바꿔 쓰되, 바꾸기 전 경로를 자동 자막용으로 남긴다', () async {
      files.next = _picked('/raw/s.mp3', 's.mp3');
      await vm.pickFromSandbox();
      expect(vm.picked?.path, '/staging/s.mp4');
      expect(vm.originalStagedPath, '/staging/s.mp3');
    });

    test('길이를 못 읽으면 칸을 그대로 둔다', () async {
      meta.duration = null;
      vm.durationCtl.text = '123';
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      await vm.pickFromSandbox();
      expect(vm.durationCtl.text, '123');
    });

    test('mp4로 못 바꾸면 고른 것이 없고 로딩을 끈다', () async {
      audio.failWith = Exception('ffmpeg');
      files.next = _picked('/raw/s.mp3', 's.mp3');
      await vm.pickFromSandbox();
      expect(vm.picked, isNull);
      expect(vm.isVideoLoading, isFalse);
      expect(_log.where((l) => l.startsWith('thumb')), isEmpty);
      expect(vm.toasts, ['오디오 파일을 열지 못했어요. 다른 파일로 다시 시도해 주세요.']);
    });
  });

  // 반복 722: 파형 뽑기가 넘어지면(테스트에선 ffmpeg 플러그인이 없다) 자기가
  // 마지막 요청일 때 로딩을 끈다(`requestId != _waveformRequestId`면 그만).
  // `==`로 바꿔도 통과했다. 그러면 파형 자리가 영영 도는 채로 남는다.
  group('파형 뽑기', () {
    test('뽑지 못하면 파형 없이 로딩을 끈다', () async {
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      final loading = <bool>[];
      vm.addListener(() => loading.add(vm.waveformLoading));
      await vm.pickFromSandbox();
      // 임시 폴더·파일 지우기가 진짜 입출력이라, 전체 테스트를 함께 돌리면
      // 한 번 비우는 것으로는 모자랄 때가 있다. 끝날 때까지(최대 2초) 기다린다.
      for (var i = 0; i < 200 && vm.waveformLoading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(loading, contains(true));
      expect(vm.waveformLoading, isFalse);
      expect(vm.waveformData, isNull);
    });
  });

  group('지우기', () {
    test('고른 것과 그림·파형을 비우고, 옮겨 둔 파일이면 버린다', () async {
      files.next = _picked('/raw/a.mp4', 'a.mp4');
      await vm.pickFromSandbox();
      vm.removePicked();
      expect(vm.picked, isNull);
      expect(vm.thumb, isNull);
      expect(vm.originalStagedPath, isNull);
      expect(vm.waveformData, isNull);
      expect(vm.waveformLoading, isFalse);
      expect(_log.last, 'discard /staging/a.mp4');
    });

    test('옮겨 둔 곳 밖의 파일(예전 클립)은 버리지 않는다', () async {
      final dir = Directory.systemTemp.createTempSync('existing');
      final file = File('${dir.path}/old.mp4')..writeAsBytesSync([0]);
      await vm.setExistingFile(file.path);
      vm.removePicked();
      expect(_log.where((l) => l.startsWith('discard')), isEmpty);
      expect(file.existsSync(), isTrue);
    });
  });

  group('파형 셈', () {
    Uint8List pcm(List<int> samples) {
      final data = ByteData(samples.length * 2);
      for (var i = 0; i < samples.length; i++) {
        data.setInt16(i * 2, samples[i], Endian.little);
      }
      return data.buffer.asUint8List();
    }

    // 180초만 뽑아 5분 영상 전체에 늘여 그렸다. 4분 자리에 2분 24초의 소리가
    // 보였다(손님 눈 목록 29 '무2', 12-26).
    test('넣을 수 있는 길이를 모두 뽑는다', () {
      final code = File('lib/features/content-studio/captioning/presentation/'
              'providers/mixins/edit_file_mixin.dart')
          .readAsStringSync();
      expect(code, contains(r"'${ClipValidator.maxDurationMs ~/ 1000}',"));
      expect(code, isNot(contains("'180'")));
    });

    test('소리가 영상보다 짧으면 남은 자리를 조용하게 채운다', () {
      expect(padWaveform([1, 0.5], 4 * waveformPointMs), [1, 0.5, 0, 0]);
      expect(padWaveform([1, 0.5], 2 * waveformPointMs), [1, 0.5]);
      expect(padWaveform([1, 0.5], waveformPointMs), [1, 0.5]);
      expect(padWaveform([1, 0.5], null), [1, 0.5]);
      expect(padWaveform(const [], 100), isEmpty, reason: '소리가 없으면 파형도 없다');
    });

    test('비었거나 한 바이트뿐이면 빈 목록', () {
      expect(waveformFromPcm(Uint8List(0)), isEmpty);
      expect(waveformFromPcm(Uint8List(1)), isEmpty);
    });

    test('160샘플마다 한 점, 가장 큰 점이 1', () {
      final loud = List.filled(160, 1000);
      final quiet = List.filled(160, 500);
      final data = waveformFromPcm(pcm([...loud, ...quiet, 1000]));
      expect(data, hasLength(3));
      expect(data[0], 1.0);
      expect(data[1], closeTo(0.25, 1e-9), reason: '제곱 평균이라 절반 소리는 1/4');
      expect(data[2], 1.0, reason: '마지막 조각은 남은 샘플만으로 센다');
    });

    test('소리가 전혀 없으면 모두 0, 음수 샘플도 크기로 센다', () {
      expect(waveformFromPcm(pcm(List.filled(320, 0))), [0.0, 0.0]);
      final data = waveformFromPcm(
          pcm([...List.filled(160, -800), ...List.filled(160, 800)]));
      expect(data, [1.0, 1.0]);
    });
  });
}
