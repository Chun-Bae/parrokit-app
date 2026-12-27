import 'package:image_picker/image_picker.dart';

/// 글에 붙일 사진을 고르게 한다. 많아야 [room]장이고, 더 골랐으면 앞에서부터
/// [room]장만 돌려주고 `dropped`가 true다.
///
/// - 안드로이드는 고르는 창이 장수를 막아 주지 않아 '사진 (6/5)'가 됐다.
/// - 여러 장 고르기는 '한 장까지'를 받지 않는다(2보다 작으면 오류). 그래서 네
///   장을 넣은 사람은 다섯째를 넣을 때마다 '열 수 없는 사진이에요'를 봤다.
/// - 원본을 그대로 올리면 한 장이 10MB를 넘고, 보는 사람 폰은 1억 화소 사진을
///   다 펼치다 멈출 수 있다. 세로로 긴 화면 사진의 글자가 뭉개지지 않게 가로만
///   줄인다.
///
/// (손님 눈 목록 43 '커3', 12-27 에뮬레이터)
Future<({List<XFile> photos, bool dropped})> pickPostPhotos(
  ImagePicker picker, {
  required int room,
}) async {
  const maxWidth = 2048.0;
  const quality = 85;
  final List<XFile> picked;
  if (room == 1) {
    final photo = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: maxWidth,
      imageQuality: quality,
      requestFullMetadata: false,
    );
    picked = [if (photo != null) photo];
  } else {
    picked = await picker.pickMultiImage(
      limit: room,
      maxWidth: maxWidth,
      imageQuality: quality,
      // 아이클라우드 사진의 부가 정보를 읽다 실패하는 일을 피한다.
      requestFullMetadata: false,
    );
  }
  return (photos: picked.take(room).toList(), dropped: picked.length > room);
}
