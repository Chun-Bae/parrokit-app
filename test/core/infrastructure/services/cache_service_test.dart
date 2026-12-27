// 임시 파일 재기·지우기: 앱의 임시 폴더로(정리 잡 반복 278).
//
// 재고 지우는 도우미(`measureDirectory`·`clearDirectoryContents`)는 `cache_measure_test`가 묶었다.
// 그 둘을 앱의 임시 폴더로 부르는 `CacheService.getCacheSize`·`clearCache`는 돌지 않았다. 틀리면
// 더보기의 '임시 파일' 칸이 거짓 숫자를 보이거나, '정리했어요' 뒤에도 파일이 남는다.
//
// - 재기: 임시 폴더 아래를 모두 더하고 그 값을 함께 쓰는 칸(`sizeBytes`)에 적는다
// - 지우기: 안의 것만 지우고 폴더는 남긴 뒤 **다시 재서** 남은 양을 돌려준다
// - 임시 폴더가 없으면 0(지우기는 칸도 0으로) / 폴더 경로를 못 얻으면 0, 칸은 그대로
//
// 실행: flutter test test/core/infrastructure/services/cache_service_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/cache_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.temp, {this.fail = false});
  final String temp;
  final bool fail;
  @override
  Future<String?> getTemporaryPath() async {
    if (fail) throw StateError('no temp');
    return temp;
  }
}

void main() {
  late Directory root;
  late Directory temp;
  final cache = CacheService.instance;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cache_service');
    temp = Directory('${root.path}/Caches')..createSync();
    PathProviderPlatform.instance = _Paths(temp.path);
    cache.sizeBytes.value = null;
  });

  tearDown(() async {
    cache.sizeBytes.value = null;
    await root.delete(recursive: true);
  });

  void file(String rel, int bytes) => File('${temp.path}/$rel')
    ..createSync(recursive: true)
    ..writeAsBytesSync(List.filled(bytes, 1));

  test('재기: 아래를 모두 더하고 함께 쓰는 칸에 적는다', () async {
    file('a.wav', 10);
    file('stt/b.mp4', 32);
    expect(await cache.getCacheSize(), 42);
    expect(cache.sizeBytes.value, 42);
  });

  test('지우기: 안의 것만 지우고 폴더는 남긴 뒤 다시 잰다', () async {
    file('a.wav', 10);
    file('stt/b.mp4', 32);
    expect(await cache.clearCache(), 0);
    expect(temp.existsSync(), isTrue);
    expect(temp.listSync(), isEmpty);
    expect(cache.sizeBytes.value, 0);
  });

  test('임시 폴더가 없으면 0', () async {
    temp.deleteSync(recursive: true);
    cache.sizeBytes.value = 99;
    expect(await cache.getCacheSize(), 0);
    expect(cache.sizeBytes.value, 0, reason: '없으면 0이다. 예전 크기를 두지 않는다');
    cache.sizeBytes.value = 99;
    expect(await cache.clearCache(), 0);
    expect(cache.sizeBytes.value, 0, reason: '지우기는 0으로 적는다');
  });

  test('폴더 경로를 못 얻으면 0, 칸은 그대로', () async {
    PathProviderPlatform.instance = _Paths(temp.path, fail: true);
    cache.sizeBytes.value = 7;
    expect(await cache.getCacheSize(), 0);
    expect(await cache.clearCache(), 0);
    expect(cache.sizeBytes.value, 7);
  });
}
