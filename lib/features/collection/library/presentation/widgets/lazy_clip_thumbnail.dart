import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'episode_thumbnail.dart';

/// 클립 목록 한 줄의 표지. **화면에 보일 때 읽는다.**
///
/// 전에는 보관함을 열 때 모든 클립의 표지를 한꺼번에 읽었다. 클립을 백 개 넘게
/// 모은 사람은 목록이 늦게 뜨고, 새 폰에서 백업한 클립을 처음 볼 때는 표지를
/// 다 내려받을 때까지 기다렸다(손님 눈 목록 31 '드2', 12-26).
class LazyClipThumbnail extends StatefulWidget {
  const LazyClipThumbnail({
    super.key,
    required this.clip,
    required this.duration,
  });

  final Clip clip;
  final String? duration;

  @override
  State<LazyClipThumbnail> createState() => _LazyClipThumbnailState();
}

/// 영상을 바꾸면 표지도 바뀌므로 번호에 영상 자리를 붙여 가린다.
typedef ClipCoverKey = (int id, String video);

ClipCoverKey _coverKey(Clip clip) =>
    (clip.id, clip.sourceFilePath ?? clip.filePath);

class _LazyClipThumbnailState extends State<LazyClipThumbnail> {
  ImageProvider? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LazyClipThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 클립을 지우거나 거르면 같은 줄이 다른 클립을 보인다.
    if (_coverKey(oldWidget.clip) != _coverKey(widget.clip)) {
      _image = null;
      _load();
    }
  }

  void _load() {
    final key = _coverKey(widget.clip);
    final kept = clipCovers.kept(key);
    if (kept != null) {
      _image = kept;
      return;
    }
    final provider = context.read<ClipProvider?>();
    if (provider == null) return;
    // 빠르게 넘기면 지나간 줄의 차례는 건너뛴다.
    bool stillShown() => mounted && _coverKey(widget.clip) == key;
    unawaited(clipCovers
        .load(key, () => provider.loadThumbnail(key.$1), stillShown)
        .then((image) {
      if (image != null && stillShown()) setState(() => _image = image);
    }));
  }

  @override
  Widget build(BuildContext context) =>
      EpisodeThumbnail(imageProvider: _image, duration: widget.duration);
}

/// 요즘 본 표지. 위아래로 넘길 때 깜빡이지 않게 [_keep]개까지 들고 있는다.
@visibleForTesting
class ClipCovers {
  static const _keep = 40;

  /// 한꺼번에 읽는 수. 서버에 둔 클립은 내려받기까지 하므로 몰리지 않게 한다.
  static const _atOnce = 3;

  final _covers = <ClipCoverKey, ImageProvider>{};
  final _waiting = Queue<Completer<void>>();
  int _running = 0;

  ImageProvider? kept(ClipCoverKey key) {
    final image = _covers.remove(key);
    if (image != null) _covers[key] = image;
    return image;
  }

  Future<ImageProvider?> load(
    ClipCoverKey key,
    Future<Uint8List?> Function() read,
    bool Function() stillWanted,
  ) async {
    if (_running >= _atOnce) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      if (!stillWanted()) return null;
      final bytes = await read();
      if (bytes == null || bytes.isEmpty) return null;
      final image = MemoryImage(bytes);
      _covers[key] = image;
      if (_covers.length > _keep) _covers.remove(_covers.keys.first);
      return image;
    } catch (_) {
      // 표지가 없어도 목록은 쓸 수 있다. 다음에 보일 때 다시 읽는다.
      return null;
    } finally {
      // 차례를 그대로 넘긴다. 기다리는 이가 없으면 자리를 비운다.
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }

  void clear() => _covers.clear();
}

final clipCovers = ClipCovers();
