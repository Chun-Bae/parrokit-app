// ============================================================================
// lib/features/_content/editor/data/adapters/video_picker_gallery.dart
// ============================================================================
//
// [역할]
// ImagePicker(갤러리) 기반 비디오 선택 어댑터.
// VideoPickerPort 인터페이스 구현.
//
// [레이어]
// Data Layer > Adapters
// ============================================================================

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:parrokit/features/content-studio/captioning/data/ports/video_picker_port.dart';

/// 아이폰의 고르기 플러그인이 원래 이름 앞에 붙이는 것.
final _pickerPrefix = RegExp(
    r'^image_picker_[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}-\d+-[0-9A-F]{16}');

/// 사진 앱에서 고른 영상의 이름. 아이폰은 앞에 60자 넘는 번호가 붙어 와서 '영상
/// 설정' 창에 그대로 보였다(12-29).
String photoVideoName(String name) {
  final rest = name.replaceFirst(_pickerPrefix, '');
  return rest.isEmpty || rest.startsWith('.') ? '영상$rest' : rest;
}

/// Gallery(ImagePicker) 구현
class VideoPickerGallery implements VideoPickerPort {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<PickedVideo?> pick(PickSource from) async {
    if (from != PickSource.gallery) return null;
    final x = await _picker.pickVideo(source: ImageSource.gallery);
    if (x == null) return null;
    final size = await File(x.path).length();
    return PickedVideo(
      path: x.path,
      platformFile:
          PlatformFile(name: photoVideoName(x.name), size: size, path: x.path),
    );
  }
}
