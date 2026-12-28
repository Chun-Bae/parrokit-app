// ============================================================================
// lib/features/more/presentation/widgets/backup_progress_dialog.dart
// ============================================================================
//
// [역할]
// 백업 및 복원 작업의 진행 상황을 단계별로 사용자에게 보여주는 다이얼로그.
//
// [단계]
// 1. Initial: 작업 설명 및 시작 확인
// 2. Progress: 진행률(LinearProgressIndicator) 및 상태 텍스트 표시
// 3. Result: 성공/실패 결과 아이콘 및 메시지 표시
//
// [사용법]
// showDialog(
//   context: context,
//   barrierDismissible: false,
//   builder: (context) => BackupProgressDialog(
//     type: BackupDialogType.backup, // or restore
//     onStart: () => BackupService.instance.createBackup(...),
//   ),
// ============================================================================

import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

enum BackupDialogType {
  backup,
  restore,
}

/// 실패했을 때 큰 글 아래에 덧붙일 안내를 고른다(5차).
///
/// 전에는 `e.toString()`을 그대로 보여 줘서 사용자가 고칠 수 없는 내부 글이
/// 화면에 떴다. 앱이 직접 던진 짧은 한국어 안내는 도움이 되니 그대로 쓰고,
/// 그 밖의 예외 글은 감추고 사람 말로 바꾼다. 자세한 내용은 AppLogger로 남긴다.
///
/// 큰 글이 이미 '백업하지 못했어요.'라고 말하므로 여기서는 되풀이하지 않고
/// 다음에 할 것만 적는다(5차 362). 전에는 같은 말이 두 번 보였다.
String backupFailureMessage(Object error, {required BackupDialogType type}) {
  // 불러오다 폰이 꽉 찼는데 백업 파일을 의심하게 했다('마3', 12-26).
  if (isDiskFullError(error)) return diskFullMessage;
  final raw = error.toString().replaceFirst('Exception: ', '').trim();
  if (_isUserFacingMessage(raw)) return raw;
  return type == BackupDialogType.backup
      ? '저장 공간을 확인하고 다시 해 보세요.'
      : '백업 파일이 맞는지 확인하고 다시 해 보세요.';
}

bool _isUserFacingMessage(String message) {
  if (message.isEmpty || message.length > 60) return false;
  // 한글이 없으면 내부 예외 글이다.
  if (!RegExp(r'[가-힣]').hasMatch(message)) return false;
  // 경로·클래스 이름·null이 섞인 글은 사람 말이 아니다.
  if (RegExp(r'''[/\\{}<>()\[\]'"]|Exception|Error|null''').hasMatch(message)) {
    return false;
  }
  return true;
}

/// 되돌리기가 진도를 지금 것과 합친다는 안내. 고른 갈래에 맞춰 적는다.
String backupProgressMergeNotice(BackupParts parts) {
  final what = <String>[
    if (parts.sentences) '친밀도와 연습 기록',
    if (parts.words) '복습 진도',
  ];
  // eunNeun은 조사만이 아니라 말과 조사를 함께 돌려준다. 앞에 말을 또
  // 붙이면 두 번 적힌다(기기에서 봤다, 5차 566).
  final subject = eunNeun(what.join(', '));
  return '$subject 지금 것과 합쳐요.';
}

/// 불러오기 전에 묻는 창에 적을 안내. 고른 것만 말한다(5차 521).
///
/// 순수 함수로 둬서 조합마다 글을 테스트로 지킬 수 있게 한다.
///
/// 백업 쪽 안내("앞에서 고른 것을 파일 하나로 묶어 둬요…")는 없앴다(12-28).
/// 백업은 지워지는 것이 없어 묻지 않고 바로 시작한다.
String restoreDialogDescription(BackupParts parts) {
  final lines = <String>[];
  lines.add('백업해 둔 파일(.zip)에서 앞에서 고른 것만 불러와요.');
  if (parts.needsStudyFile) {
    lines.add('문장과 단어는 없는 것만 더해요(같은 것은 건너뛰어요).');
    // 전에는 진도를 백업 때의 것으로 덮어썼다. 지금은 둘 중 더 나아간 쪽을
    // 남긴다(`importProgress`).
    lines.add(backupProgressMergeNotice(parts));
  }
  if (parts.clips) {
    lines.add('클립과 자막은 지금 기기의 것이 모두 지워지고 백업 때의 것으로 바뀌어요. '
        '다 되면 앱이 다시 시작돼요. 꺼지면 다시 열어 주세요.');
  }
  return lines.join('\n\n');
}

/// 백업/복원 진행 단계
enum BackupProgressState {
  // 공통
  idle, // 대기 중

  // 백업 단계
  checking, // 데이터 확인
  compressing, // 데이터 압축
  saving, // 파일 저장

  // 복원 단계
  analyzing, // 파일 분석
  extracting, // 압축 해제
  restoring, // 데이터 복원

  // 완료
  done, // 완료
}

/// 백업/복원 진행 정보
class BackupProgress {
  final BackupProgressState state;
  final int? totalBytes; // 전체 용량 (bytes)
  final int? processedBytes; // 처리된 용량 (bytes)

  const BackupProgress({
    required this.state,
    this.totalBytes,
    this.processedBytes,
  });

  /// 용량 표시 문자열 (예: "12.5 MB / 35.2 MB")
  String? get sizeLabel {
    if (totalBytes == null || totalBytes == 0) return null;
    final totalMB = (totalBytes! / 1024 / 1024).toStringAsFixed(1);
    if (processedBytes != null) {
      final processedMB = (processedBytes! / 1024 / 1024).toStringAsFixed(1);
      return '$processedMB / $totalMB MB';
    }
    return '$totalMB MB';
  }
}

class BackupProgressDialog extends StatefulWidget {
  final BackupDialogType type;

  /// 앞 시트에서 고른 것(5차 521). 안내가 고르지 않은 것까지 말하지 않게 한다.
  final BackupParts parts;

  /// 작업 실행 함수
  /// onProgress 콜백을 받아 진행 정보를 보고해야 함
  final Future<void> Function(Function(BackupProgress) onProgress) onStart;

  const BackupProgressDialog({
    super.key,
    required this.type,
    required this.onStart,
    this.parts = const BackupParts.all(),
  });

  @override
  State<BackupProgressDialog> createState() => _BackupProgressDialogState();
}

class _BackupProgressDialogState extends State<BackupProgressDialog> {
  // ─────────────────────────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────────────────────────

  /// 현재 단계 (0: 대기, 1: 진행 중, 2: 완료)
  int _step = 0;

  /// 현재 진행 상태
  BackupProgressState _currentState = BackupProgressState.idle;

  /// 용량 표시 라벨
  String? _sizeLabel;

  /// 작업 성공 여부 (완료 단계에서 사용)
  bool? _isSuccess;

  /// 발생한 에러 메시지
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // 백업은 지워지는 것이 없다. 고르는 창에서 '백업하기'를 누르면 바로
    // 시작한다. 전에는 '데이터 백업' 창이 "앞에서 고른 것을 파일 하나로 묶어
    // 둬요…"라고 풀이하며 '백업 시작'을 한 번 더 누르게 했다(12-28).
    // 불러오기는 지금 것이 바뀔 수 있어 먼저 알리고 묻는다.
    if (widget.type == BackupDialogType.backup) {
      _step = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleStart();
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // UI Helpers
  // ─────────────────────────────────────────────────────────────────

  /// 끝난 뒤에는 제목을 두지 않는다. 전에는 '다 됐어요' 아래에 '백업했어요.',
  /// '안 됐어요' 아래에 '백업하지 못했어요.'로 같은 말을 두 번 했다(12-28).
  String? get _title {
    if (_step == 2) return null;
    // 더보기 카드의 칸 이름('백업' · '불러오기')과 같은 말로 둔다(5차).
    return widget.type == BackupDialogType.backup ? '데이터 백업' : '데이터 불러오기';
  }

  /// 앞 화면에서 고른 것(문장·단어·클립)만 담거나 되돌린다(5차 345).
  /// 클립과 자막은 paro.db와 영상 파일이라 파일이 크고, 되돌리면 지금 것이
  /// 모두 바뀐다. 문장과 단어는 없는 것만 더한다.
  ///
  /// 고르지 않은 것은 말하지 않는다(5차 521). 전에는 고른 것과 상관없이 늘
  /// 같은 글이라, 단어만 담는데도 '클립과 자막은 영상 파일까지 담아서 파일이
  /// 커요'가 떴다. 불러오는 쪽은 더 나빠서, 문장만 불러오는 사람도 '지금
  /// 기기의 클립과 자막은 모두 지워지고'를 읽었다.
  String get _description => restoreDialogDescription(widget.parts);

  /// 묻는 단계는 불러오기에만 있다.
  static const String _startLabel = '불러오기 시작';

  String get _headerLabel =>
      widget.type == BackupDialogType.backup ? '백업하는 중' : '불러오는 중';

  // ─────────────────────────────────────────────────────────────────
  // Actions
  // ─────────────────────────────────────────────────────────────────

  Future<void> _handleStart() async {
    setState(() {
      _step = 1;
      _currentState = BackupProgressState.idle;
      _sizeLabel = null;
    });

    // 영상까지 담으면 몇 분 걸린다. 그동안 화면이 꺼지지 않게 한다('주2').
    KeepScreenOn.set(this, true);
    try {
      await widget.onStart((progress) {
        if (mounted) {
          setState(() {
            _currentState = progress.state;
            _sizeLabel = progress.sizeLabel;
          });
        }
      });

      if (mounted) {
        setState(() {
          _step = 2;
          _isSuccess = true;
          _currentState = BackupProgressState.done;
        });
      }
    } on BackupCancelled {
      // 사용자가 파일 고르기·저장 창을 닫은 것이다. 실패 화면 대신 처음
      // 단계로 돌려놓아 다시 해 볼 수 있게 한다(5차 362).
      if (!mounted) return;
      // 백업은 묻는 단계가 없다. 저장 창을 닫았으면 이 창도 닫는다.
      if (widget.type == BackupDialogType.backup) {
        Navigator.of(context).pop();
        return;
      }
      if (mounted) {
        setState(() {
          _step = 0;
          _currentState = BackupProgressState.idle;
          _sizeLabel = null;
        });
      }
    } catch (e, stack) {
      AppLogger.e(
        widget.type == BackupDialogType.backup ? '백업 실패' : '불러오기 실패',
        error: e,
        stackTrace: stack,
      );
      if (mounted) {
        setState(() {
          _step = 2;
          _isSuccess = false;
          _errorMessage = backupFailureMessage(e, type: widget.type);
          _currentState = BackupProgressState.done;
        });
      }
    } finally {
      KeepScreenOn.set(this, false);
    }
  }

  @override
  void dispose() {
    KeepScreenOn.set(this, false);
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: _step != 1, // 진행 중일 때는 뒤로가기 방지
      child: AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        title: _title == null
            ? null
            : Text(
                _title!,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_step == 0) _buildInitialStep(theme),
            if (_step == 1) _buildProgressStep(theme),
            if (_step == 2) _buildResultStep(theme),
          ],
        ),
        actions: _buildActions(context),
      ),
    );
  }

  /// 1. 대기 화면 (설명 + 시작 버튼은 actions에)
  Widget _buildInitialStep(ThemeData theme) {
    return Text(
      _description,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
    );
  }

  /// 2. 진행 화면
  Widget _buildProgressStep(ThemeData theme) {
    final cs = theme.colorScheme;
    final isBackup = widget.type == BackupDialogType.backup;

    // 백업 단계 정의 (State, Label, Icon)
    final backupSteps = [
      (BackupProgressState.checking, '데이터 확인', Icons.folder_open_rounded),
      (BackupProgressState.compressing, '데이터 압축', Icons.archive_rounded),
      (BackupProgressState.saving, '파일 저장', Icons.save_alt_rounded),
    ];

    // 복원 단계 정의
    final restoreSteps = [
      (BackupProgressState.analyzing, '파일 확인', Icons.manage_search_rounded),
      (BackupProgressState.extracting, '압축 풀기', Icons.unarchive_rounded),
      (BackupProgressState.restoring, '데이터 넣기', Icons.restore_page_rounded),
    ];

    final steps = isBackup ? backupSteps : restoreSteps;

    // 현재 상태의 인덱스 계산
    int currentIndex = -1;
    for (int i = 0; i < steps.length; i++) {
      if (steps[i].$1 == _currentState) {
        currentIndex = i;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 헤더: 아이콘 + 제목 + 용량 (SttProgressCard 스타일)
        Row(
          children: [
            Icon(
              isBackup ? Icons.backup_rounded : Icons.restore_rounded,
              color: cs.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _headerLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: context.tokens.primary,
                ),
              ),
            ),
            if (_sizeLabel != null)
              Text(
                _sizeLabel!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: context.tokens.primary,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // 단계별 리스트
        ...steps.asMap().entries.map((entry) {
          final index = entry.key;
          final (state, label, icon) = entry.value;

          final isCompleted = currentIndex > index;
          final isActive = currentIndex == index;

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                // Status Icon
                if (isCompleted)
                  Icon(Icons.check_circle, color: cs.primary, size: 20)
                else if (isActive)
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.primary,
                    ),
                  )
                else
                  Icon(Icons.circle_outlined,
                      color: cs.onSurface.withValues(alpha: 0.3), size: 20),

                const SizedBox(width: 12),

                // Category Icon
                Icon(
                  icon,
                  size: 18,
                  color: isActive || isCompleted
                      ? cs.primary
                      : cs.onSurface.withValues(alpha: 0.4),
                ),

                const SizedBox(width: 8),

                // Label
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                    color: isActive || isCompleted
                        ? cs.onSurface
                        : cs.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  /// 3. 결과 화면
  Widget _buildResultStep(ThemeData theme) {
    final isSuccess = _isSuccess ?? false;
    // 성공 시에도 테마 primary 색상 사용 (Theme.of 준수)
    final color =
        isSuccess ? theme.colorScheme.primary : theme.colorScheme.error;
    final icon = isSuccess ? Icons.check_circle_rounded : Icons.error_rounded;

    final successMessage =
        widget.type == BackupDialogType.backup ? '백업했어요.' : '다 불러왔어요.';
    final failureMessage = widget.type == BackupDialogType.backup
        ? '백업하지 못했어요.'
        : loadFailedMessage;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: color),
          const SizedBox(height: 16),
          Text(
            isSuccess ? successMessage : failureMessage,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          if (!isSuccess && _errorMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget>? _buildActions(BuildContext context) {
    if (_step == 1) return null; // 진행 중에는 버튼 없음

    if (_step == 2) {
      // 완료 시 닫기/확인 버튼
      return [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('확인'),
        ),
      ];
    }

    // 대기 시 취소/시작 버튼
    return [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: _handleStart,
        child: Text(_startLabel),
      ),
    ];
  }
}
