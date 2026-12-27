import 'package:parrokit/data/models/clip_view.dart';

/// 이 기기에 둔 클립인데 영상 파일이 없다.
///
/// 새 폰에 구글 백업으로 옮기면 이렇게 된다. 자막과 폴더는 따라오지만 영상은
/// 크기 때문에 백업에서 빠진다. 전에는 '로컬 파일을 찾을 수 없습니다'로 끝나,
/// 멀쩡히 남은 자막을 볼 수도 고칠 수도 없었다(손님 눈 목록 29 '부2', 12-26).
class MissingClipFileError extends StateError {
  MissingClipFileError(this.path, {this.view}) : super('이 기기에 영상 파일이 없어요.');

  /// 있어야 할 자리(절대 경로).
  final String path;

  /// 영상 말고 남아 있는 것. 고치기 화면이 자막을 살려 연다.
  final ClipView? view;
}
