// 클립을 서버에 백업하는 길. 저장 위치는 사용자가 고르지 않고 구독이 정한다(5차 5단계).
//
// 전에는 '기기 / 서버' 중에 고르는 시트를 띄웠다. 무료 사용자에게는 고를 수
// 없는 선택지를 보여 주는 셈이었고, 구독자에게는 한 번 더 누르게 할 뿐이었다.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/settings/more/presentation/sections/data_section.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';

/// 구독하지 않은 사람이 '백업'을 누르면 여는 창의 말.
///
/// 전에는 '서버 백업은 구독하면 쓸 수 있어요'라는 띠만 떴다. 클립이 사라질 수
/// 있다는 것도, 구독하지 않아도 파일로 백업할 수 있다는 것도 말하지 않아 거기서
/// 길이 끝났다(손님 눈 목록 36 '네2', 12-26).
const String deviceOnlyClipTitle = '이 기기에만 있는 클립이에요';
const String deviceOnlyClipWarning = '앱을 지우거나 폰을 바꾸면 사라질 수 있어요.';

/// 이미 서버에 있는 클립을 또 누를 때.
const String backupAlreadyDoneMessage = '이미 백업돼 있어요.';

/// 백업이 끝났을 때.
String backupDoneMessage(int count) =>
    count == 1 ? '서버에 백업했어요.' : '$count개를 서버에 백업했어요.';

/// 이 사람이 서버에 백업할 수 있는지. 구독 중이어야 한다.
bool canBackUpToServer(SubscriptionTier tier) => tier != SubscriptionTier.free;

/// 구독 중이면 true. 아니면 지킬 길 두 가지(서버·파일)를 보여 준다.
bool ensureBackupAllowed(BuildContext context, {PaywallPresenter? presenter}) {
  final tier = context.read<SubscriptionProvider>().tier;
  if (canBackUpToServer(tier)) return true;
  unawaited(_showBackupWays(context, presenter));
  return false;
}

enum _BackupWay { server, file }

Future<void> _showBackupWays(
    BuildContext context, PaywallPresenter? presenter) async {
  final way = await showAppSheet<_BackupWay>(
    context: context,
    scrolls: true,
    fullHeight: false,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Text(deviceOnlyClipTitle, style: context.texts.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(deviceOnlyClipWarning, style: context.texts.bodyMedium),
          ),
          ListTile(
            key: const ValueKey('clip-backup-server'),
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text('서버에 백업'),
            subtitle: const Text('구독하면 쓸 수 있어요'),
            onTap: () => Navigator.pop(sheetContext, _BackupWay.server),
          ),
          ListTile(
            key: const ValueKey('clip-backup-file'),
            leading: const Icon(Icons.save_alt_rounded),
            title: const Text('파일로 백업'),
            subtitle: const Text('모든 클립을 파일 하나에 담아요'),
            onTap: () => Navigator.pop(sheetContext, _BackupWay.file),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (way == null || !context.mounted) return;
  switch (way) {
    case _BackupWay.server:
      await (presenter ?? resolvePaywallPresenter()).show(context);
    case _BackupWay.file:
      await runBackup(context, BackupDialogType.backup,
          initial:
              const BackupParts(sentences: false, words: false, clips: true));
  }
}

/// 이 클립이 이미 서버에 있는지.
bool isBackedUp(String storageMode) =>
    storageMode == ClipStorageConstants.storageModeServer;

/// 이미 백업된 클립을 또 누르면 알려만 준다.
void showAlreadyBackedUp() => showToast(backupAlreadyDoneMessage);
