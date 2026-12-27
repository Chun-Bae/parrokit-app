import 'dart:io';

/// [file]을 다 쓴 뒤에만 그 이름으로 둔다. [write]는 옆의 `.part`에 쓴다.
///
/// 바로 그 이름에 쓰면 도중에 멈췄을 때(폰 저장 공간이 꽉 참, 연결 끊김) 반쯤 쓴
/// 파일이 남고, 다음에 열 때 '이미 있는 파일'로 읽혀 끝이 잘린 소리·영상이 나온다
/// (손님 눈 목록 39 '마3', 2026-12-26). 실패하면 쓰던 것을 지워 공간도 돌려준다.
Future<void> writeWholeFile(
  File file,
  Future<void> Function(File part) write,
) async {
  final part = File('${file.path}.part');
  try {
    await write(part);
    await part.rename(file.path);
  } catch (_) {
    await deleteFileQuietly(part);
    rethrow;
  }
}

/// 있으면 지운다. 못 지워도 던지지 않는다.
Future<void> deleteFileQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {}
}
