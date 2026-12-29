// 쓰는 중인 파일을 두는 곳(손님 눈 목록 36 '히2', 12-26).
//
// 안드로이드는 저장 공간이 거의 차면 앱을 쓰는 중에도 1분마다 임시 폴더를 비운다.
// 거기 두면 조용히 사라진다:
// - 자막 넣은 영상을 만들고 1분 뒤 '기기에 저장'·'공유하기'가 안 된다
// - 클립으로 만들려고 고른 영상이 자막을 적는 사이 없어진다
// - 패롯을 내고 만든 음성이 없어져, 같은 글을 다시 만들면 패롯이 또 든다
//
// 실행: flutter test test/core/infrastructure/services/work_files_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/cache_service.dart';
import 'package:parrokit/core/infrastructure/services/work_files.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/data/subtitle_burn_service.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/file_staging_service.dart';
import 'package:parrokit/features/content-studio/tts/data/data_sources/tts_remote_data_source.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final String root;
  @override
  Future<String?> getTemporaryPath() async => '$root/cache';
  @override
  Future<String?> getApplicationSupportPath() async => '$root/files';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/app_flutter';
}

/// 만든 척 파일을 써 놓고 성공을 알린다.
class _Burner implements BurnRunner {
  @override
  Future<void> start(
    List<String> arguments, {
    required void Function(BurnOutcome outcome) onDone,
    required void Function(int doneMs) onTime,
  }) async {
    File(arguments.last).writeAsBytesSync([1, 2, 3]);
    onDone(BurnOutcome.success);
  }

  @override
  Future<void> cancel() async {}
}

class _Functions extends Fake implements FirebaseFunctions {
  int calls = 0;
  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _Callable(this);
}

class _Callable extends Fake implements HttpsCallable {
  _Callable(this.functions);
  final _Functions functions;
  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    functions.calls++;
    final Object data = {
      'audioBase64': base64Encode(utf8.encode('voice')),
      'chargedParrots': 2,
    };
    return _Result<T>(data as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('work_files');
    Directory('${root.path}/cache').createSync();
    Directory('${root.path}/files').createSync();
    PathProviderPlatform.instance = _Paths(root.path);
    debugWorkFilesOnAndroid = true;
  });

  tearDown(() {
    debugWorkFilesOnAndroid = null;
    root.deleteSync(recursive: true);
  });

  /// 저장 공간이 모자랄 때 안드로이드가 하는 일.
  void systemClearsCache() {
    Directory('${root.path}/cache').deleteSync(recursive: true);
    Directory('${root.path}/cache').createSync();
  }

  test('안드로이드는 시스템이 비우지 않는 곳, 아이폰은 임시 폴더', () async {
    expect(
        (await workDirectory()).path, '${root.path}/no_backup/parrokit_work');
    debugWorkFilesOnAndroid = false;
    expect((await workDirectory()).path, '${root.path}/cache');
  });

  test('자막 넣은 영상은 임시 폴더를 비워도 남는다', () async {
    final video = File('${root.path}/v.mp4')..writeAsBytesSync([0]);
    final result =
        await SubtitleBurnService(runner: _Burner(), isAndroid: true).burn(
      videoPath: video.path,
      segments: const [
        Segment(
            id: 1,
            clipId: 1,
            startMs: 0,
            endMs: 1000,
            original: 'Hi',
            pron: '',
            trans: '안녕'),
      ],
      clipTitle: 'c',
      videoLength: const Duration(seconds: 1),
    );
    systemClearsCache();
    expect(File(result.path!).existsSync(), isTrue);

    await SubtitleBurnService.clearWorkDir();
    expect(File(result.path!).existsSync(), isFalse, reason: '창을 닫으면 치운다');
  });

  test('클립으로 만들려고 고른 영상은 임시 폴더를 비워도 저장된다', () async {
    final picked = File('${root.path}/cache/picked.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    final service = FileStagingService();
    final staged = await service.stageFromPath(picked.path);
    systemClearsCache();

    expect(service.isInStaging(staged), isTrue);
    final saved = await service.finalize(staged);
    expect(
        File('${root.path}/app_flutter/$saved').readAsBytesSync(), [1, 2, 3]);
  });

  test('패롯을 내고 만든 음성은 임시 폴더를 비워도 다시 안 만든다', () async {
    final functions = _Functions();
    final source = TtsRemoteDataSource(functions: functions);
    Future<String> make() => source.generateTts(
          text: 'Hello',
          language: 'en-US',
          provider: TtsProviderType.google,
        );
    final first = await make();
    systemClearsCache();
    expect(await make(), first);
    expect(functions.calls, 1);
  });

  test("더보기의 '임시 파일'은 두 곳을 함께 재고 지운다. 남의 파일은 둔다", () async {
    File('${root.path}/cache/a').writeAsBytesSync(List.filled(10, 0));
    File('${(await workDirectory()).path}/b')
        .writeAsBytesSync(List.filled(5, 0));
    final other = File('${root.path}/no_backup/androidx.work.workdb')
      ..writeAsBytesSync([1]);

    expect(await CacheService.instance.getCacheSize(), 15);
    expect(await CacheService.instance.clearCache(), 0);
    expect(other.existsSync(), isTrue);
  });

  test('한 달 지난 파일만 치우고 폴더는 둔다', () async {
    final dir = await workDirectory();
    final old = File('${dir.path}/tts_old.mp3')..writeAsBytesSync([1]);
    final fresh = File('${dir.path}/tts_new.mp3')..writeAsBytesSync([1]);
    final staging = Directory('${dir.path}/video_staging')..createSync();
    final now = DateTime.now();
    old.setLastModifiedSync(now.subtract(const Duration(days: 31)));
    fresh.setLastModifiedSync(now.subtract(const Duration(days: 29)));

    await sweepWorkFiles(dir, now: now);

    expect(old.existsSync(), isFalse);
    expect(fresh.existsSync(), isTrue);
    expect(staging.existsSync(), isTrue);
  });

  // 아이폰의 고르기 플러그인은 사본을 `tmp`에 두고 아무도 안 치웠다. 시뮬레이터에
  // 한 달 넘은 영상과 백업 파일이 그대로 있었다(12-29).
  test('아이폰의 tmp에 한 달 넘게 남은 사본을 치운다. 폴더와 숨은 파일은 둔다', () async {
    final tmp = Directory('${root.path}/ios_tmp')..createSync();
    debugPickerDirectory = tmp;
    addTearDown(() => debugPickerDirectory = null);
    // 사본은 원본의 고친 때를 그대로 갖는다. 작년에 찍은 사진을 방금 골랐을 수 있다.
    final photo = File('${tmp.path}/image_picker_1.jpg')
      ..writeAsBytesSync([1])
      ..setLastModifiedSync(DateTime(2025));
    final hidden = File('${tmp.path}/.com.apple.Pasteboard.x')
      ..writeAsBytesSync([1]);
    final folder = Directory('${tmp.path}/MediaCache')..createSync();
    final now = DateTime.now();

    await sweepPickerCopies(now: now.add(const Duration(days: 29)));
    expect(photo.existsSync(), isTrue);

    await sweepPickerCopies(now: now.add(const Duration(days: 31)));
    expect(photo.existsSync(), isFalse);
    expect(hidden.existsSync(), isTrue);
    expect(folder.existsSync(), isTrue);
  });

  test('공유하려고 만든 파일은 마지막 하나만 남는다', () async {
    final first = await shareFile('시험_1.pdf')
      ..writeAsBytesSync([1]);
    final second = await shareFile('시험_2.pdf')
      ..writeAsBytesSync([2]);
    expect(first.existsSync(), isFalse);
    expect(second.existsSync(), isTrue);
  });
}
