import 'dart:io';

/// 임시 폴더를 지운다. 클립 만들기의 소리 그래프 작업이 뒤에서 아직 이 폴더에 쓰고
/// 있으면, 컴퓨터가 바쁠 때 지우는 사이에 파일이 생겨 '비어 있지 않다'로 테스트가
/// 실패했다(12-25, 12-27). 잠깐 뒤 다시 지운다.
Future<void> deleteBusyFolder(Directory folder) async {
  for (var left = 20; folder.existsSync(); left--) {
    try {
      folder.deleteSync(recursive: true);
    } on FileSystemException {
      if (left == 0) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}
