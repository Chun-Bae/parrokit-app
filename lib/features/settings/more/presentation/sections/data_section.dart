import 'dart:async';
import 'dart:io';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:parrokit/core/content/study_file_name.dart';
// 더보기의 "데이터" 카드. 백업·복원·기기 보관 영상·임시 파일을 아이콘 네 칸으로,
// 저장 용량과 Google Drive 연동은 그 아래 한 줄로 둔다.
//
// 전에는 백업, 저장 공간(설명 세 줄), 원격 저장소(펼치기), 임시 보관 파일이
// 각각 제목이 붙은 섹션이었다. 하는 일은 그대로이고 글만 줄였다.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/infrastructure/services/backup_service.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import '../widgets/backup_parts_sheet.dart';
import '../widgets/backup_progress_dialog.dart';
import '../widgets/nav_tile.dart';
import 'remote_storage_section.dart';
export 'remote_storage_section.dart' show cacheClearPartialMessage;
import 'study_file_save.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 무엇을 담을지 먼저 고르고(5차 345, 사용자 요청) 백업한다.
///
/// 더보기의 '백업'과, 보관함에서 클립을 파일로 백업할 때 쓴다.
Future<void> runBackup(
  BuildContext context, {
  BackupParts initial = const BackupParts.all(),
}) async {
  final parts =
      await showBackupPartsSheet(context, restoring: false, initial: initial);
  if (parts == null || !context.mounted) return;

  final accountId = _accountIdOf(context);
  final stop = BackupStop();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => BackupProgressDialog(
      type: BackupDialogType.backup,
      parts: parts,
      stop: stop,
      onStart: (onProgress) => BackupService.instance.createBackup(
          onProgress: onProgress,
          parts: parts,
          accountId: accountId,
          stop: stop),
    ),
  );
}

/// 백업 파일을 먼저 고르고, 그 안에 든 것 가운데 무엇을 불러올지 고른다.
///
/// 전에는 거꾸로였다(12-29). 파일에 무엇이 들었는지 모르는 채로 고른 뒤, 긴
/// 풀이를 읽고 '불러오기 시작'을 또 눌러야 파일을 골랐다. 하나만 든 파일은
/// 고를 것이 없어 바로 간다.
Future<void> runRestore(BuildContext context) async {
  final service = BackupService.instance;
  final PickedBackup? file;
  try {
    file = await _whileBusy(context, service.pickBackup);
  } catch (e, stack) {
    AppLogger.e('백업 파일 읽기 실패', error: e, stackTrace: stack);
    showToast(
        isDiskFullError(e) ? diskFullMessage : backupFileUnreadableMessage);
    return;
  }
  if (file == null) return; // 고르지 않고 닫았다
  final (:path, parts: inFile) = file;
  if (context.mounted) {
    final parts = inFile.names.length == 1
        ? inFile
        : await showBackupPartsSheet(context, restoring: true, initial: inFile);
    if (parts != null && context.mounted) {
      final accountId = _accountIdOf(context);
      final stop = BackupStop();
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => BackupProgressDialog(
          type: BackupDialogType.restore,
          parts: parts,
          stop: stop,
          onStart: (onProgress) => service.restoreBackup(
              onProgress: onProgress,
              only: parts,
              accountId: accountId,
              zipPath: path,
              stop: stop),
          // 하나도 안 들어왔을 때도 그대로 말한다(5차). '다 불러왔어요.'만
          // 보이면 다 들어온 줄 알고 백업 파일을 지운다. 전에는 시작도 안 하고
          // 취소해도 이 말이 떴다(12-29).
          // 클립을 불러오면 앱이 다시 켜져서 이 창이 남지 않는다.
          doneMessage: parts.clips
              ? null
              : () => studyRestoreSummary(service.lastStudyRestore,
                  levelLeft: service.lastRestoreLeftLevel),
        ),
      );
    }
  }
  await service.discardPickedCopy(path);
}

String _accountIdOf(BuildContext context) =>
    context.read<UserProvider?>()?.currentUser?.id ?? guestAccountId;

/// [work]가 끝날 때까지 돌아가는 표시를 띄운다.
///
/// 많이 든 파일은 읽는 데 몇 초가 걸린다. 그동안 아무 표시가 없어서 안 눌린 줄
/// 알았다(손님 눈 목록 3 '더', 12-24).
Future<T> _whileBusy<T>(BuildContext context, Future<T> Function() work) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final busy = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: CircularProgressIndicator(key: ValueKey('data-file-busy')),
      ),
    ),
  );
  unawaited(navigator.push(busy));
  try {
    return await work();
  } finally {
    if (busy.isActive) navigator.removeRoute(busy);
  }
}

class DataSection extends StatefulWidget {
  const DataSection({super.key});

  @override
  State<DataSection> createState() => _DataSectionState();
}

class _DataSectionState extends State<DataSection> {
  @override
  void initState() {
    super.initState();
    // '저장 용량' 창을 열었을 때 숫자가 최신이게, 이 칸이 보이는 때에 받아 둔다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ClipProvider>().refreshStorageUsage();
    });
  }

  /// 문장·단어를 파일로 주고받는다(사용자 요청 2026-11-17).
  ///
  /// 전에는 보관함 문장 탭의 ⋮ 메뉴에만 있었고 단어는 아예 없었다.
  /// 백업은 클립까지 담는 큰 일이라, 글만 주고받고 싶을 때 쓴다.
  Future<void> _openStudyTransferSheet() async {
    final choice = await showAppSheet<String>(
      context: context,
      scrolls: true,
      fullHeight: false,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text('문장·단어 주고받기', style: context.texts.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              // 앞에 '내 문장과 단어를 파일 하나로 내보내고, 그 파일에서 다시
              // 불러와요.'가 있었다. 제목과 아래 세 줄이 하는 말이라 뺐다(군더더기
              // 덜기, 12-28). 백업과 무엇이 다른지만 남긴다.
              child: Text(
                '클립과 연습 기록은 백업으로 담아요.',
                style: context.texts.bodyMedium,
              ),
            ),
            ListTile(
              key: const ValueKey('study-export'),
              leading: const Icon(Icons.ios_share_rounded),
              title: const Text('파일로 내보내기'),
              onTap: () => Navigator.pop(sheetContext, 'export'),
            ),
            // 안드로이드 공유 창엔 기기에 파일로 남기는 칸이 없다(점검 111번).
            if (Platform.isAndroid)
              ListTile(
                key: const ValueKey('study-save'),
                leading: const Icon(Icons.save_alt_rounded),
                title: const Text('기기에 저장'),
                onTap: () => Navigator.pop(sheetContext, 'save'),
              ),
            ListTile(
              key: const ValueKey('study-import'),
              leading: const Icon(Icons.file_open_outlined),
              title: const Text('파일에서 불러오기'),
              // '고친 것은 바꿔요'라고 적었던 적이 있다(12-27). 그것은 보관함의
              // 엑셀 가져오기 이야기이고, 이 파일은 같은 문장·단어를 건너뛴다.
              // 지난 파일을 넣다가 그 뒤에 고친 뜻이 옛것으로 돌아가지 않게 한다.
              subtitle: const Text('없는 것만 더해요'),
              onTap: () => Navigator.pop(sheetContext, 'import'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'export') {
      await _exportStudyFile();
    } else if (choice == 'save') {
      await _saveStudyFile();
    } else {
      await _importStudyFile();
    }
  }

  String get _accountId => _accountIdOf(context);

  Future<void> _exportStudyFile() async {
    try {
      final json = await exportStudyData(_accountId);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${studyFileName(DateTime.now())}');
      await file.writeAsString(json);
      if (!mounted) return;
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        title: 'Parrokit 문장·단어',
        sharePositionOrigin: shareOriginOf(context),
      ));
    } catch (e) {
      if (mounted) {
        showToast(
            userErrorMessage(e, fallback: '문장·단어를 내보내지 못했어요. 다시 시도해 주세요.'));
      }
    }
  }

  Future<void> _saveStudyFile() async {
    try {
      final json = await exportStudyData(_accountId);
      final saved = await saveStudyFileToDevice(json);
      if (saved && mounted) showToast(studyFileSavedText);
    } catch (e) {
      if (mounted) {
        showToast(
            userErrorMessage(e, fallback: '문장·단어를 저장하지 못했어요. 다시 시도해 주세요.'));
      }
    }
  }

  Future<void> _importStudyFile() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      final path = picked?.files.single.path;
      if (path == null) return; // 고르지 않고 닫았다
      final source = await File(path).readAsString();
      if (!mounted) return;
      final count =
          await _whileBusy(context, () => importStudyData(_accountId, source));
      if (!mounted) return;
      showToast(studyRestoreSummary(count));
    } catch (e) {
      if (!mounted) return;
      // 읽을 수 없는 파일은 까닭을 그대로 알린다(5차). 전에는 '다시 시도해
      // 주세요'만 떴는데, 엉뚱한 파일을 고른 것이라 다시 해도 똑같다.
      final unreadable = e.toString().contains(studyFileUnreadableMessage);
      showToast(unreadable
          ? studyFileUnreadableMessage
          : '문장·단어를 불러오지 못했어요. 다시 시도해 주세요.');
    }
  }

  void _openStorageSheet() {
    showAppSheet<void>(
      context: context,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, controller) => ListView(
          controller: controller,
          // 아래 시스템 줄(세 단추 48dp·홈 막대 34pt) 밑으로 마지막 카드의
          // 단추가 깔리지 않게 그만큼 더 비운다(안드로이드 점검 173).
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            Text('저장 용량', style: context.texts.titleLarge),
            const SizedBox(height: 12),
            const RemoteStorageDetails(),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clipProvider = context.watch<ClipProvider>();
    final driveLinked = clipProvider.hasGoogleDriveLinked;

    // 카드 테두리·그림자·여백 없이 목록으로 붙인다.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _GridAction(
                icon: Icons.save_alt_rounded,
                label: '백업',
                onTap: () => runBackup(context),
              ),
              _GridAction(
                icon: Icons.settings_backup_restore_rounded,
                label: '불러오기',
                onTap: () => runRestore(context),
              ),
              // '받아 둔 영상'과 '임시 파일' 칸이 여기 더 있었다. 같은 숫자가 아래
              // '저장 용량' 창에도 있어, 정리와 보기를 그 창으로 모았다(군더더기
              // 덜기, 12-28).
            ],
          ),
          const SizedBox(height: 4),
          NavTile(
            icon: Icons.swap_horiz_rounded,
            title: '문장·단어 주고받기',
            subtitle: '파일로 내보내고 파일에서 불러와요',
            onTap: _openStudyTransferSheet,
          ),
          const SizedBox(height: 4),
          NavTile(
            icon: Icons.cloud_outlined,
            // Google Drive는 더 쓰지 않으므로 제목에서 뺐다(5차). 아직 연동이
            // 남아 있는 사람에게만 오른쪽에 그 사실을 적는다.
            title: '저장 용량',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (driveLinked)
                  Text(
                    'Drive 연동됨',
                    style: context.texts.labelMedium.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.35),
                ),
              ],
            ),
            onTap: _openStorageSheet,
          ),
        ],
      ),
    );
  }
}

/// 아이콘 위, 이름 아래인 격자 한 칸.
class _GridAction extends StatelessWidget {
  const _GridAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Semantics(
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: onTap,
            child: Padding(
              // 가로 틈은 칸에 맞게 줄어든 이름이 옆 칸 이름과 붙지 않게 둔다. 틈이
              // 없어 '불러오기받아 둔 영상임시 파일'로 이어져 보였다(손님 눈 목록 12
              // '크', 12-24 에뮬레이터 320dp·글씨 1.3배).
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Column(
                children: [
                  Icon(icon,
                      size: 28, color: cs.onSurface.withValues(alpha: 0.8)),
                  const SizedBox(height: 6),
                  // 폭 360 폰에서 글자를 키우면 '받아 둔 …'으로 잘렸다. 칸에 맞게
                  // 줄인다(안드로이드 점검 196번).
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      // labelLarge는 버튼 글자용이라 색이 비어 있다. 직접 준다.
                      style: context.texts.labelLarge.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )),
    );
  }
}
