// 저장 위치를 부르는 말(5차).
//
// 같은 곳을 목록 배지는 '로컬'·'클라우드 · Google Drive', 옮기기 시트는
// '로컬'·'Google Drive', 저장 용량은 '로컬'이라 불렀다. 화면마다 달라서
// 어디에 있는 클립인지 헷갈렸다. '기기 · 서버 · Google Drive'로 맞춘다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _files = [
  'lib/features/collection/library/presentation/widgets/clip_list_view.dart',
  'lib/features/collection/library/presentation/widgets/clip_backup_action.dart',
  'lib/features/collection/library/presentation/clip_library_home.dart',
  'lib/features/settings/more/presentation/sections/remote_storage_section.dart',
];

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// 쓰지 않기로 한 말. '기기 · 서버 · Google Drive'로 부른다.
const _oldWords = ["'로컬'", "'클라우드'", '클라우드 · Google Drive'];

void main() {
  // 전에는 **파일 여섯만** 봤다(아래 `_files`). 그래서 일곱째 화면이 '로컬'을
  // 쓰면 지나갔다. 이제 **lib 전체**를 본다(정리 잡 반복 132,
  // `audio_focus_guard_test` 꼴).
  test("화면 글에 '로컬'·'클라우드'를 쓰지 않는다", () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final code = _code(entity.path);
      for (final word in _oldWords) {
        if (code.contains(word)) offenders.add('${entity.path}: $word');
      }
    }
    expect(offenders, isEmpty,
        reason: "저장 위치는 '기기 · 서버 · Google Drive'로 부른다:\n"
            '${offenders.join('\n')}');
  });

  // 위 테스트가 lib 전체를 보지만, 말을 맞춘 여섯 화면은 **이름으로도 적어
  // 둔다** — 파일이 사라지거나 옮겨지면 여기서 먼저 알게 된다.
  test('말을 맞춘 여섯 화면이 그대로 있다', () {
    for (final path in _files) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  // 이 셋만 **상태**로 적는다(228). 다른 화면이 제공자 이름을 그대로 쓰는 것은
  // 맞다 — 받아 둔 용량 화면(`storage_cache_management_screen`)의
  // `_storageLabel`은 '서버'·'Google Drive'로 **어디에 있는지**를 알린다.
  // 그래서 그 파일은 여기 목록에 없다.
  test('클립 칩·거르개·폴더 카드가 같은 상태 말을 쓴다', () {
    // 228부터 위치 이름이 아니라 상태로 적는다. 말이 한 곳(storageStateLabel)에
    // 모여 있어야 화면마다 어긋나지 않는다.
    for (final path in [
      'lib/features/collection/library/presentation/widgets/clip_storage_chip.dart',
      'lib/features/collection/library/presentation/clip_library_home.dart',
    ]) {
      final code = _code(path);
      expect(code, contains('storageStateLabel('), reason: path);
      expect(code.contains("'Google Drive'"), isFalse, reason: path);
    }
  });
}
