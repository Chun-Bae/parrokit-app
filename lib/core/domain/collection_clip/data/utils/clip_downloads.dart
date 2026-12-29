import 'package:flutter/foundation.dart';

/// 받고 있는 클립 영상 하나. [progress]는 0~1, 크기를 모르면 null.
typedef ClipDownload = ({String title, double? progress});

/// 지금 받고 있는 클립 영상들. 클립 번호 → 이름과 얼마나 받았는지(12-29).
///
/// 영상이 서버에만 있는 클립을 열면 다 받을 때까지 이름도 없는 화면에 도는 표시만
/// 있었다. 몇십 초가 걸려도 받는 중인지 멈춘 것인지 알 수 없었다.
final clipDownloads = ValueNotifier<Map<int, ClipDownload>>(const {});

void reportClipDownload(int clipId, String title, [double? progress]) {
  final before = clipDownloads.value[clipId];
  // 받는 내내 수백 번 온다. 화면의 숫자가 바뀔 때만 알린다.
  int? percent(double? value) => value == null ? null : (value * 100).round();
  if (before != null && percent(before.progress) == percent(progress)) return;
  clipDownloads.value = {
    ...clipDownloads.value,
    clipId: (title: title, progress: progress),
  };
}

void endClipDownload(int clipId) =>
    clipDownloads.value = {...clipDownloads.value}..remove(clipId);
