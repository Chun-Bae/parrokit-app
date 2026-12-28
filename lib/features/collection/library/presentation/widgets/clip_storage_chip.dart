import 'package:flutter/material.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/data/models/clip_item.dart';

import 'storage_state_label.dart';

/// 클립이 어디에 있는지 알리는 표시.
/// 위치 이름 대신 '이 기기에만 / 백업됨 / 서버에만'으로 적는다(5차).
class ClipStorageChip extends StatelessWidget {
  const ClipStorageChip(this.item, {super.key});

  final ClipItem item;

  static String? labelOf(ClipItem item) =>
      storageStateLabel(item.clip.storageMode, onDevice: item.onDevice);

  /// 모두 같은 자리에 있는지. 그러면 줄마다 붙이지 않고 한 번만 적는다.
  static bool sameFor(List<ClipItem> items) =>
      items.map(labelOf).toSet().length == 1;

  @override
  Widget build(BuildContext context) {
    final storageMode = item.clip.storageMode;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (background, foreground) = switch (storageMode) {
      ClipStorageConstants.storageModeServer => (
          cs.tertiaryContainer,
          cs.onTertiaryContainer
        ),
      ClipStorageConstants.storageModeGoogleDrive => (
          cs.primaryContainer,
          cs.onPrimaryContainer
        ),
      _ => (cs.secondaryContainer, cs.onSecondaryContainer),
    };
    // 글자만 든 네모였는데, 줄마다 떠 있어 눈에 거슬렸다. 아이콘을 붙이고
    // 면을 낮춰 상태 표시로 읽히게 한다(5차 565, 사용자 요청).
    final icon = switch (storageMode) {
      ClipStorageConstants.storageModeServer =>
        item.onDevice ? Icons.cloud_done_rounded : Icons.cloud_outlined,
      ClipStorageConstants.storageModeGoogleDrive => Icons.cloud_rounded,
      _ => Icons.phone_iphone_rounded,
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(
        color: background.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground.withValues(alpha: 0.9)),
          const SizedBox(width: 4),
          Text(
            labelOf(item) ?? '',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: foreground.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}
