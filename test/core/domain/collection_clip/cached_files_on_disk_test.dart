// 받아 둔 파일이 아직 기기에 남아 있는지 가리는 규칙(5차 363).
//
// 더보기의 '받아 둔 영상 N개 · N MB'와 '받아 둔 영상' 목록이 서로 다른 규칙을
// 써서, 파일이 사라진 뒤에도 더보기에는 숫자가 남고 목록은 비어 있었다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/cached_files_on_disk.dart';

void main() {
  const entries = [
    (id: 1, path: 'clips/a.mp4'),
    (id: 2, path: 'clips/gone.mp4'),
    (id: 3, path: 'clips/empty.mp4'),
    (id: 4, path: '   '),
  ];

  Future<int> fakeSize(String path) async => switch (path) {
        'clips/a.mp4' => 1024,
        'clips/empty.mp4' => 0,
        _ => 0,
      };

  test('파일이 남아 있는 줄만 남긴다', () async {
    final kept = await keepFilesStillOnDisk(entries,
        filePathOf: (e) => e.path, sizeOf: fakeSize);
    expect(kept.map((e) => e.id), [1]);
  });

  // 경로 앞뒤 빈칸(정리 잡 반복 876). 위 목록의 경로는 깨끗하거나 빈칸뿐이라
  // `.trim()`을 빼도 통과했다 - 그러면 빈칸 붙은 경로로 크기를 재 0이 나오고,
  // 멀쩡히 남아 있는 파일이 '받아 둔 영상'에서 빠진다.
  test('경로 앞뒤 빈칸은 떼고 잰다', () async {
    final kept = await keepFilesStillOnDisk([(id: 9, path: '  clips/a.mp4  ')],
        filePathOf: (e) => e.path, sizeOf: fakeSize);
    expect(kept.map((e) => e.id), [9]);
  });

  test('빈 목록은 빈 목록', () async {
    final kept = await keepFilesStillOnDisk<({int id, String path})>([],
        filePathOf: (e) => e.path, sizeOf: fakeSize);
    expect(kept, isEmpty);
  });

  test('없는 파일은 크기 0으로 본다', () async {
    final missing = '${Directory.systemTemp.path}/parrokit-not-here-363.mp4';
    expect(await cachedFileSizeOnDisk(missing), 0);
  });

  // 있는 파일을 없다고 보면 받아 둔 영상이 모두 사라진 것처럼 보인다
  // (정리 잡 반복 763, 부정 빼기 점검).
  test('남아 있는 파일은 그 크기를 돌려준다', () async {
    final dir = await Directory.systemTemp.createTemp('parrokit-cached-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/kept.mp4');
    await file.writeAsBytes(List.filled(1234, 7));

    expect(await cachedFileSizeOnDisk(file.path), 1234);
  });

  test('개수·용량을 세는 쪽과 목록을 만드는 쪽이 같은 규칙을 쓴다', () {
    final counter = File(
            'lib/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart')
        .readAsStringSync();
    final list = File(
            'lib/core/domain/collection_clip/data/datasources/clip_item_query_datasource.dart')
        .readAsStringSync();
    expect(counter, contains('keepFilesStillOnDisk'));
    expect(list, contains('keepFilesStillOnDisk'));
  });

  test('크기 표시는 한 함수에서만 만든다', () {
    for (final path in [
      'lib/features/settings/more/presentation/sections/data_section.dart',
      'lib/features/settings/more/presentation/sections/remote_storage_section.dart',
      'lib/features/settings/more/presentation/storage_cache_management_screen.dart',
    ]) {
      final code = File(path).readAsStringSync();
      expect(code.contains("const units = ['B', 'KB', 'MB', 'GB']"), isFalse,
          reason: '$path에 크기 계산이 또 복사돼 있다');
      // 더보기 데이터 칸은 12-28부터 크기를 적지 않는다('받아 둔 영상'·'임시 파일'
      // 칸을 저장 용량 창으로 모았다). 크기를 적는 두 곳만 그 함수를 쓴다.
      if (!path.endsWith('data_section.dart')) {
        expect(code, contains('utils/format_bytes.dart'), reason: path);
      }
    }
  });
}
