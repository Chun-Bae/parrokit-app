// 같은 크기를 화면마다 다르게 적지 않는다(5차 477).
//
// 더보기의 '임시 파일'은 '17.9 MB', 저장 용량 시트는 같은 값을 '18 MB'로
// 적고 있었다. CacheService가 제 포맷 함수를 따로 들고 있었던 탓이다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/format_bytes.dart';

void main() {
  test('10 이상이면 소수점을 떼고 그보다 작으면 한 자리 남긴다', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(980), '980 B');
    expect(formatBytes(1434), '1.4 KB');
    expect(formatBytes(18 * 1024 * 1024), '18 MB');
    // 17.9MB는 10 이상이라 소수점을 뗀다. 두 화면이 같은 값을 적는다.
    expect(formatBytes((17.9 * 1024 * 1024).round()), '18 MB');
  });

  test('크기를 적는 함수가 하나뿐이다', () {
    final cache = File('lib/core/infrastructure/services/cache_service.dart')
        .readAsStringSync();
    expect(cache.contains('String formatSize('), isFalse,
        reason: 'CacheService가 제 포맷 함수를 다시 들고 있으면 또 갈라진다');

    // 임시 파일 크기는 저장 용량 창이 적는다(12-28에 더보기 칸에서 옮겼다).
    final sheet = File('lib/features/settings/more/presentation/sections/'
            'remote_storage_section.dart')
        .readAsStringSync();
    expect(sheet.contains('formatBytes('), isTrue);
  });

  // 위 테스트는 **파일 둘만** 보고 있었다. 그래서 라이브러리 폴더 섹션과 구독
  // 시트가 제 사본을 들고 있는 것을 다섯 차수 동안 못 잡았다 — 5차 363이
  // '한 곳으로 모은다'고 적어 두고도 둘이 남아 있었다(정리 잡 반복 122).
  //
  // 이제 **lib 전체**를 본다(반복 101에서 배운 대로 자리를 이름으로 적지 않고
  // 범위로).
  test('1024로 단위를 올리는 자리가 lib 전체에 한 곳뿐이다', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    final owners = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) {
          final source = code(file.path);
          // 바이트를 단위로 올리는 꼴만 집는다. 1024를 크기 한도로 쓰는 자리
          // (예: 30 * 1024 * 1024)는 걸리지 않는다.
          return source.contains('value /= 1024');
        })
        .map((file) => file.path)
        .toList();
    expect(owners, ['lib/core/shared/utils/format_bytes.dart']);
  });

  // 제 이름으로 감싼 사본도 안 된다. 이름이 달라도 갈라지는 것은 같다.
  test('다른 이름의 크기 함수를 두지 않는다', () {
    final offenders = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file.path != 'lib/core/shared/utils/format_bytes.dart')
        .where((file) {
          final source = file.readAsStringSync();
          return RegExp(r'String\s+_?format(Bytes|Size|StorageBytes)\s*\(')
              .hasMatch(source);
        })
        .map((file) => file.path)
        .toList();
    expect(offenders, isEmpty);
  });
}
