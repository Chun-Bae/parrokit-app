import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/work_files.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/file_staging_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// 테스트가 진짜 기기 경로를 쓰지 않도록 임시 폴더를 돌려주는 가짜 구현.
class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getTemporaryPath() async => '${root.path}/tmp';

  @override
  Future<String?> getApplicationDocumentsPath() async => '${root.path}/docs';
}

/// 마지막 복사(videos/ 아래로)만 반을 잘라 쓰는 가짜(정리 잡 반복 806).
class _TruncatingStaging extends FileStagingService {
  @override
  Future<void> copyByStream(Stream<List<int>> input, File dest) async {
    if (!dest.path.contains('/videos/')) return super.copyByStream(input, dest);
    final bytes = <int>[for (final chunk in await input.toList()) ...chunk];
    await dest.writeAsBytes(bytes.sublist(0, bytes.length ~/ 2));
  }
}

void main() {
  late Directory root;
  late FileStagingService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('staging_test');
    await Directory('${root.path}/tmp').create(recursive: true);
    await Directory('${root.path}/docs').create(recursive: true);
    PathProviderPlatform.instance = _FakePathProvider(root);
    service = FileStagingService();
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<String> writeStagedFile(List<int> bytes) async {
    final source = File('${root.path}/source.mp4');
    await source.writeAsBytes(bytes);
    return service.stageFromPath(source.path);
  }

  test('finalize는 내용을 그대로 옮기고 임시 파일을 지운다', () async {
    final bytes = List<int>.generate(2048, (i) => i % 256);
    final staged = await writeStagedFile(bytes);

    final relative = await service.finalize(staged);

    expect(relative, startsWith('videos/'));
    final saved = File('${root.path}/docs/$relative');
    expect(await saved.exists(), isTrue);
    expect(await saved.readAsBytes(), bytes);
    expect(await File(staged).exists(), isFalse);
  });

  // 같은 영상으로 클립을 하나 더 만드는 길(손님 눈 목록 49 '즈3', 12-27).
  test('finalize에 남기라고 하면 임시 파일을 두고, 저마다 다른 파일로 저장한다', () async {
    final staged = await writeStagedFile([1, 2, 3]);
    final first = await service.finalize(staged, keepStaged: true);
    final second = await service.finalize(staged);
    expect(first, isNot(second));
    for (final saved in [first, second]) {
      expect(File('${root.path}/docs/$saved').readAsBytesSync(), [1, 2, 3]);
    }
    expect(File(staged).existsSync(), isFalse);
  });

  test('고르기 사본은 베끼지 않고 옮겨 오고, 임시 폴더 밖의 것은 베낀다', () async {
    final copy = File('${root.path}/tmp/pick/long.mov')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    final moved =
        await service.adoptPickerCopy(copy.path, suggestedName: 'long.mov');
    expect(service.isInStaging(moved), isTrue);
    expect(moved, endsWith('.mov'));
    expect(File(moved).readAsBytesSync(), [1, 2, 3]);
    expect(copy.existsSync(), isFalse);

    final mine = File('${root.path}/mine.mp4')..writeAsBytesSync([4]);
    final copied = await service.adoptPickerCopy(mine.path);
    expect(File(copied).readAsBytesSync(), [4]);
    expect(mine.existsSync(), isTrue, reason: '사람의 원본은 건드리지 않는다');
  });

  // 아이폰은 고른 영상을 `tmp`에 두는데, 임시 폴더를 물으면 `Library/Caches`를
  // 준다. 거기만 봐서 고를 때마다 영상이 한 벌씩 남고, 옮기지 못해 베꼈다(12-29).
  test('아이폰의 tmp에 놓인 사본도 옮겨 오거나 지운다', () async {
    final tmp = Directory('${root.path}/ios_tmp')..createSync();
    debugPickerDirectory = tmp;
    addTearDown(() => debugPickerDirectory = null);

    final picked = File('${tmp.path}/image_picker_1.mov')
      ..writeAsBytesSync([1, 2, 3]);
    final moved = await service.adoptPickerCopy(picked.path);
    expect(File(moved).readAsBytesSync(), [1, 2, 3]);
    expect(picked.existsSync(), isFalse);

    final refused = File('${tmp.path}/image_picker_2.mov')
      ..writeAsBytesSync([1]);
    await service.discardPickerCopy(refused.path);
    expect(refused.existsSync(), isFalse);
  });

  // 이 실패 경로에서는 고치기 전에도 videos/ 아래에 파일이 생기지 않았다.
  // 그래서 이 테스트가 그 버그를 잡아낸 건 아니고, 실패하면 아무것도 남지
  // 않는다는 성질을 앞으로 깨뜨리지 않게 잡아 두는 쪽이다.
  test('원본이 사라졌으면 던지고 videos/ 아래에 아무것도 남기지 않는다', () async {
    final staged = await writeStagedFile(List<int>.filled(1024, 7));
    await File(staged).delete();

    await expectLater(service.finalize(staged), throwsA(isA<Exception>()));

    final videosDir = Directory('${root.path}/docs/videos');
    final leftovers = await videosDir.exists()
        ? await videosDir.list().toList()
        : <FileSystemEntity>[];
    expect(leftovers, isEmpty, reason: '실패하면 videos/ 아래에 아무것도 남으면 안 된다');
  });

  // 복사본이 원본보다 짧으면 받아들이지 않는다. 잘린 파일을 지우고 던지며,
  // 임시 원본은 지우지 않아 다시 저장할 수 있다. 끊기지 않고 짧게 끝나는
  // 복사를 만드는 테스트가 없어서 길이 검사를 `||`로 바꿔도 통과했다.
  test('옮긴 파일이 원본보다 짧으면 지우고 던지며, 임시 원본은 남긴다', () async {
    final bytes = List<int>.generate(2048, (i) => i % 256);
    final staged = await writeStagedFile(bytes);
    final truncating = _TruncatingStaging();

    await expectLater(truncating.finalize(staged), throwsException);
    final videos = Directory('${root.path}/docs/videos');
    final left = await videos.exists()
        ? await videos.list().toList()
        : const <FileSystemEntity>[];
    expect(left, isEmpty, reason: '잘린 영상을 남기지 않는다');
    expect(await File(staged).readAsBytes(), bytes, reason: '임시 원본은 그대로');
  });

  test('discard는 파일이 없어도 던지지 않는다', () async {
    await service.discard('${root.path}/없는파일.mp4');
  });

  test('isInStaging은 임시 폴더 경로만 참으로 본다', () async {
    final staged = await writeStagedFile(List<int>.filled(16, 1));
    expect(service.isInStaging(staged), isTrue);
    expect(service.isInStaging('${root.path}/docs/videos/a.mp4'), isFalse);
  });

  test('sweepOld는 오래된 임시 파일만 지운다', () async {
    final fresh = await writeStagedFile(List<int>.filled(16, 1));
    final old = await writeStagedFile(List<int>.filled(16, 2));
    await File(old)
        .setLastModified(DateTime.now().subtract(const Duration(hours: 72)));

    await service.sweepOld();

    expect(await File(fresh).exists(), isTrue);
    expect(await File(old).exists(), isFalse);
  });

  // 안드로이드 file_picker는 고른 파일을 cache/file_picker/ 아래에 한 벌 복사해
  // 준다. 스테이징으로 옮긴 뒤 그 사본을 안 지워서 고를 때마다 영상 크기 두
  // 배가 쌓였다(안드로이드 점검 100번, 12-21).
  group('고르기 플러그인 사본 지우기', () {
    test('임시 폴더 안 사본은 지운다', () async {
      final copy = File('${root.path}/tmp/file_picker/123/clip.mp4');
      await copy.create(recursive: true);
      await copy.writeAsBytes([1, 2, 3]);
      await service.discardPickerCopy(copy.path);
      expect(copy.existsSync(), isFalse);
    });

    test('임시 폴더 밖(사용자 원본)은 건드리지 않는다', () async {
      final original = File('${root.path}/docs/my_video.mp4');
      await original.writeAsBytes([1, 2, 3]);
      await service.discardPickerCopy(original.path);
      expect(original.existsSync(), isTrue);
    });

    test('스테이징 안 파일은 건드리지 않는다', () async {
      final staged = await writeStagedFile([1, 2, 3]);
      await service.discardPickerCopy(staged);
      expect(File(staged).existsSync(), isTrue);
    });
  });
}
