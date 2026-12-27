// ============================================================================
// lib/features/_content/editor/data/adapters/video_picker_files.dart
// ============================================================================
//
// [역할]
// FilePicker 기반 비디오 선택 어댑터.
// VideoPickerPort 인터페이스 구현.
//
// [레이어]
// Data Layer > Adapters
// ============================================================================

import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:parrokit/features/content-studio/captioning/data/ports/video_picker_port.dart';

/// 고를 수 있는 음성 확장자. 고르면 검은 화면 mp4로 바꾼다(`audio_to_video.dart`).
const pickableAudioExtensions = [
  'mp3',
  'm4a',
  'wav',
  'aac',
  'flac',
  'ogg',
  'caf',
  'wma',
  'alac',
  'aiff',
  'amr',
  'opus',
  'mid',
  'midi',
];

/// 클립으로 쓸 수 있는 영상·음성 확장자.
const pickableMediaExtensions = [
  // 영상
  'mp4', 'mov', 'mkv', 'avi', 'webm', 'wmv', 'flv', '3gp', 'm4v', 'mpeg',
  'mpg', 'ts', 'vob',
  // 음성
  ...pickableAudioExtensions,
];

/// 이름을 보아 영상·음성이 아닌 게 분명하면 false. 확장자가 없는 이름(드라이브
/// 등)은 알 수 없으니 받아 두고, 못 열면 재생기가 알린다.
bool looksLikeMedia(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return true;
  return pickableMediaExtensions
      .contains(name.substring(dot + 1).toLowerCase());
}

/// File Picker 구현
class VideoPickerFiles implements VideoPickerPort {
  @override
  Future<PickedVideo?> pick(PickSource from) async {
    if (from != PickSource.files) return null;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: pickableMediaExtensions,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final f = result.files.first;
    if (f.path == null) return null;
    final size = await File(f.path!).length();
    return PickedVideo(
      path: f.path!,
      platformFile: PlatformFile(name: f.name, size: size, path: f.path!),
    );
  }
}
