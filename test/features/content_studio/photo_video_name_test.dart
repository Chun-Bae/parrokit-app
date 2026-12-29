// 사진 앱에서 고른 영상의 이름(12-29 아이폰에서 봄).
//
// 실행: flutter test test/features/content_studio/photo_video_name_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/video_picker_gallery.dart';

void main() {
  const prefix =
      'image_picker_4CEF6C12-8F24-4560-8A97-450668768E36-21469-0000062AF76345F0';

  test('아이폰이 앞에 붙인 번호를 떼고 원래 이름만 남긴다', () {
    expect(photoVideoName('${prefix}IMG_0412.MOV'), 'IMG_0412.MOV');
    // 원래 이름이 번호에 쓰는 글자로 시작해도 잘리지 않는다.
    expect(photoVideoName('${prefix}ABBA 2024.mp4'), 'ABBA 2024.mp4');
  });

  test('원래 이름이 없으면 영상이라고 적고 확장자는 지킨다', () {
    expect(photoVideoName('$prefix.MOV'), '영상.MOV');
  });

  test('다른 이름은 그대로 둔다', () {
    expect(photoVideoName('VID_20260412.mp4'), 'VID_20260412.mp4');
    expect(photoVideoName('image_picker_tips.mp4'), 'image_picker_tips.mp4');
  });
}
