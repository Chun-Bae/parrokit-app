import 'package:flutter/material.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_downloads.dart';

/// 클립을 여는 동안 한가운데 두는 것. 서버에서 받는 중이면 얼마나 받았는지를, 아니면
/// 도는 표시를 보인다. 플레이어·쇼츠·편집이 같이 쓴다(12-29).
class ClipOpening extends StatelessWidget {
  const ClipOpening({super.key, required this.clipId, this.color});

  final int? clipId;

  /// 글과 막대의 색. 검은 바탕에 둘 때 준다.
  final Color? color;

  @override
  Widget build(BuildContext context) => Center(
        child: ValueListenableBuilder(
          valueListenable: clipDownloads,
          builder: (context, downloads, _) {
            final receiving = downloads[clipId];
            if (receiving == null) {
              return CircularProgressIndicator(color: color);
            }
            final progress = receiving.progress;
            return SizedBox(
              width: 200,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    value: progress == 0 ? null : progress,
                    minHeight: 8,
                    color: color,
                    backgroundColor: color?.withValues(alpha: 0.3),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    progress == null
                        ? '영상을 받는 중'
                        : '영상을 받는 중 · ${(progress * 100).round()}%',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: color),
                  ),
                ],
              ),
            );
          },
        ),
      );
}
