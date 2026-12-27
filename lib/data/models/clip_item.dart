import 'dart:typed_data';
import '../local/app_database.dart';

class ClipItem {
  final Clip clip;
  final List<Tag> tags;
  final List<Segment> segments;
  final Uint8List? thumbnail;

  /// 영상이 이 기기에 있는지. 서버에만 있고 아직 안 받은 클립이면 false.
  /// 보관함 목록([ClipItemQueryDatasource.fetchClipItemsByStorageMode])만 가린다.
  final bool onDevice;

  const ClipItem({
    required this.clip,
    required this.tags,
    required this.segments,
    this.thumbnail,
    this.onDevice = true,
  });

  ClipItem copyWith({
    Clip? clip,
    List<Tag>? tags,
    List<Segment>? segments,
    Uint8List? thumbnail,
    String? thumbPath,
  }) {
    return ClipItem(
      clip: clip ?? this.clip,
      tags: tags ?? this.tags,
      segments: segments ?? this.segments,
      thumbnail: thumbnail ?? this.thumbnail,
      onDevice: onDevice,
    );
  }
}
