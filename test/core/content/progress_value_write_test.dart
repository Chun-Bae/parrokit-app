// 진도 값을 기기에 넣는 길을 한 곳에 둔다(정리 잡 반복 179).
//
// 백업 되돌리기(`importProgress`)와 서버에서 받기(`ProgressCloudSync.pull`)가
// 값의 종류(bool·int·double·글·글 목록)마다 `set…`을 고르는 다섯 갈래를 저마다
// 적고 있었다. 담는 쪽(`encodeProgressValue`)에 종류를 하나 더하면 **한쪽만
// 고칠 수 있다** - 고치지 않은 쪽은 그 종류를 조용히 안 적는다.
//
// 실행: flutter test test/core/content/progress_value_write_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 담는 쪽이 아는 다섯 종류와, 모르는 것 둘.
final _samples = <Object?>[
  true,
  3,
  3.5,
  'text',
  <String>['a', 'b'],
  {'map': 1},
  [1, 2],
];

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('담은 값을 꺼내 넣으면 종류까지 그대로 돌아온다', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final value in _samples) {
      final encoded = encodeProgressValue(value);
      if (encoded == null) continue;
      final key = 'k.${value.runtimeType}';
      expect(await writeProgressValue(prefs, key, decodeProgressValue(encoded)),
          isTrue,
          reason: '$value');
      final back = prefs.get(key);
      expect(back, value, reason: '$value');
      // 3이 3.0이 되면 다른 칸에 들어가 읽는 쪽이 못 찾는다.
      expect(back.runtimeType.toString(), value.runtimeType.toString(),
          reason: '$value');
    }
  });

  test('담는 쪽과 넣는 쪽이 아는 종류가 같다', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final value in _samples) {
      final canEncode = encodeProgressValue(value) != null;
      final canWrite = await writeProgressValue(prefs, 'k', value);
      expect(canWrite, canEncode, reason: '$value');
    }
  });

  test('모르는 종류는 적지 않는다', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(await writeProgressValue(prefs, 'k', {'map': 1}), isFalse);
    expect(await writeProgressValue(prefs, 'k', null), isFalse);
    expect(prefs.containsKey('k'), isFalse);
  });

  test('두 길이 같은 함수를 쓰고, 갈래를 따로 적는 곳이 없다', () {
    expect(_code('lib/core/content/progress_transfer.dart'),
        contains('await writeProgressValue(store, key, merged)'));
    expect(_code('lib/core/content/progress_cloud_sync.dart'),
        contains('await writeProgressValue(prefs, key, merged)'));
    // 종류마다 `set…`을 고르는 갈래는 lib 전체에 한 벌뿐이다.
    final owners = <String>[
      for (final entity in Directory('lib').listSync(recursive: true))
        if (entity is File &&
            entity.path.endsWith('.dart') &&
            RegExp(r'final List<String> \w+ =>\s*await \w+\.setStringList\(')
                .hasMatch(_code(entity.path)))
          entity.path,
    ];
    expect(owners, ['lib/core/content/progress_transfer.dart']);
  });
}
