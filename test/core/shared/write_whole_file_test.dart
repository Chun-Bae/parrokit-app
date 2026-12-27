// 다 쓴 뒤에만 그 이름으로 두기(손님 눈 목록 39 '마3', 12-26).
//
// 폰이 꽉 차 반쯤 쓴 음성·영상이 제 이름으로 남으면, 다음에 '이미 있는 파일'로
// 읽혀 끝이 잘린 채 나온다.
//
// 실행: flutter test test/core/shared/write_whole_file_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/write_whole_file.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('whole');
    file = File('${dir.path}/a.mp3');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('다 쓰면 제 이름으로 두고 .part는 남지 않는다', () async {
    await writeWholeFile(file, (part) => part.writeAsString('all'));
    expect(file.readAsStringSync(), 'all');
    expect(dir.listSync(), hasLength(1));
  });

  test('쓰다 실패하면 아무것도 안 남기고 그대로 던진다', () async {
    const full =
        FileSystemException('write', '/a', OSError('No space left', 28));
    await expectLater(
        writeWholeFile(file, (part) async {
          await part.writeAsString('hal');
          throw full;
        }),
        throwsA(same(full)));
    expect(dir.listSync(), isEmpty);
  });

  test('다시 쓰다 실패해도 전에 있던 것은 그대로다', () async {
    file.writeAsStringSync('old');
    await expectLater(
        writeWholeFile(file, (part) async => throw StateError('x')),
        throwsStateError);
    expect(file.readAsStringSync(), 'old');
  });

  test('없는 파일을 지워도 던지지 않는다', () async {
    await deleteFileQuietly(file);
  });
}
