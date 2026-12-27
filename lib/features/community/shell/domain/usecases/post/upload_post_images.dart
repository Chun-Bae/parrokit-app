import 'dart:async';
import 'dart:io';

import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';

/// 글에 붙일 사진을 차례로 올리고, 올라간 주소만 차례대로 돌려준다
/// (정리 잡 반복 334).
///
/// 글 쓰기·글 고치기·질문 쓰기 셋이 같은 열여섯 줄을 따로 적고 있었다. 한
/// 곳만 고치면 그 길로만 진행 표시가 틀리거나(몇 번째 사진인지), 못 올린
/// 사진이 빈 주소로 글에 들어간다.
///
/// - 하나라도 못 올리면([CommunityImageService.uploadImageToStorage]가 null)
///   올린 것을 치우고 [PhotoUploadFailed]를 던진다. 전에는 못 올린 사진을 말없이
///   빼고 글을 올려서, 쓴 사람은 사진이 빠진 줄 몰랐다(손님 눈 목록 30 '푸2').
/// - [onProgress]의 첫 값은 **1부터** 세는 '몇 번째 사진'이다.
Future<List<String>> uploadPostImages(
  CommunityImageService imageService,
  List<File> files, {
  required String userId,
  required String postId,
  void Function(int current, int total, double progress)? onProgress,
}) async {
  final uploadedUrls = <String>[];
  for (int i = 0; i < files.length; i++) {
    final url = await imageService.uploadImageToStorage(
      files[i],
      userId: userId,
      postId: postId,
      onProgress: (progress) {
        if (onProgress != null) {
          onProgress(i + 1, files.length, progress);
        }
      },
    );
    if (url == null) {
      unawaited(imageService.deleteImagesQuietly(uploadedUrls));
      throw const PhotoUploadFailed();
    }
    uploadedUrls.add(url);
  }
  return uploadedUrls;
}

/// 글에 붙일 사진을 못 올렸다. 글도 올리지 않았다.
class PhotoUploadFailed implements Exception {
  const PhotoUploadFailed();
}
