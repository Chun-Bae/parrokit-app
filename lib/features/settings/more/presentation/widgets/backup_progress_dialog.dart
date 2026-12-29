// ============================================================================
// lib/features/more/presentation/widgets/backup_progress_dialog.dart
// ============================================================================
//
// [역할]
// 백업·불러오기를 하는 동안 얼마나 됐는지 보여 주는 창.
//
// [단계]
// 1. 묻기: 클립을 불러올 때만(지금 것이 지워진다)
// 2. 하는 중: 얼마나 됐고 얼마나 남았는지, 그만두기
// 3. 못 했을 때: 까닭. 다 되면 창을 닫고 토스트로 알린다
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
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/time_left.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';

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

/// 클립을 불러오기 전에 묻는 말. 클립은 지금 것이 지워지므로 이때만 묻는다.
///
/// 전에는 문장·단어만 불러올 때도 물었고, 고른 것마다 풀이를 한 문단씩 적어
/// 네 문단까지 늘어났다. 문장·단어는 더하기만 하니 바로 시작하고, 어떻게
/// 들어가는지는 고르는 창의 줄에 있다(12-29).
const String restoreClipsWarning = '지금 기기의 클립과 자막은 모두 지워지고 백업 때의 것으로 바뀌어요. '
    '다 되면 앱이 다시 시작돼요. 꺼지면 다시 열어 주세요.';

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

  /// 얼마나 했는지(0~1). 모르면 null.
  double? get fraction {
    final (total, done) = (totalBytes, processedBytes);
    if (total == null || total <= 0 || done == null) return null;
    return (done / total).clamp(0.0, 1.0);
  }

  /// 지금 그만둬도 되는가. 저장 창이 떠 있으면 거기서 닫고, 자료를 바꾸는 중에는
  /// 끝까지 해야 한다.
  bool get canStop => switch (state) {
        BackupProgressState.saving ||
        BackupProgressState.restoring ||
        BackupProgressState.done =>
          false,
        _ => true,
      };
}

class BackupProgressDialog extends StatefulWidget {
  final BackupDialogType type;

  /// 앞 시트에서 고른 것(5차 521). 안내가 고르지 않은 것까지 말하지 않게 한다.
  final BackupParts parts;

  /// 작업 실행 함수
  /// onProgress 콜백을 받아 진행 정보를 보고해야 함
  final Future<void> Function(Function(BackupProgress) onProgress) onStart;

  /// 다 된 뒤에 할 말. 없으면 '백업했어요.'·'다 불러왔어요.'. 무엇이 몇 개
  /// 들어왔는지는 끝나야 알아서 그때 부른다.
  final String Function()? doneMessage;

  /// '그만두기'가 부른다. 없으면 그만두기 단추도 없다.
  final BackupStop? stop;

  const BackupProgressDialog({
    super.key,
    required this.type,
    required this.onStart,
    this.parts = const BackupParts.all(),
    this.doneMessage,
    this.stop,
  });

  /// 시작하기 전에 묻는가. 지금 것이 지워지는 클립 불러오기만 묻는다.
  bool get asks => type == BackupDialogType.restore && parts.clips;

  @override
  State<BackupProgressDialog> createState() => _BackupProgressDialogState();
}

class _BackupProgressDialogState extends State<BackupProgressDialog> {
  // ─────────────────────────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────────────────────────

  /// 현재 단계 (0: 대기, 1: 진행 중, 2: 완료)
  int _step = 0;

  BackupProgress _progress =
      const BackupProgress(state: BackupProgressState.idle);

  /// 남은 시간을 셈하려고, 처음으로 한 만큼을 안 때부터 잰다.
  final _clock = Stopwatch();

  /// '그만두기'를 눌러 멈추기를 기다리는 중
  bool _stopping = false;

  /// 작업 성공 여부 (완료 단계에서 사용)
  bool? _isSuccess;

  /// 발생한 에러 메시지
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // 지워지는 것이 없으면 고르는 창에서 누르자마자 시작한다. 전에는 '데이터
    // 백업' 창이 "앞에서 고른 것을 파일 하나로 묶어 둬요…"라고 풀이하며 '백업
    // 시작'을 한 번 더 누르게 했다(12-28). 문장·단어 불러오기도 그랬다(12-29).
    if (!widget.asks) {
      _step = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleStart();
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // UI Helpers
  // ─────────────────────────────────────────────────────────────────

  /// 끝난 뒤에는 제목을 두지 않는다. 전에는 '안 됐어요' 아래에 '백업하지
  /// 못했어요.'로 같은 말을 두 번 했다(12-28).
  ///
  /// 하는 동안에는 '데이터 백업' 아래에 '백업하는 중'과 '데이터 확인 · 데이터 압축 ·
  /// 파일 저장' 세 줄이 더 있었다. 몇 분을 기다리는 사람이 궁금한 것은 얼마나
  /// 남았는지라, 막대와 남은 시간만 둔다(12-29).
  String? get _title => switch (_step) {
        0 => '데이터 불러오기',
        1 => widget.type == BackupDialogType.backup ? '백업하는 중' : '불러오는 중',
        _ => null,
      };

  /// 묻는 단계는 클립을 불러올 때만 있다.
  static const String _startLabel = '불러오기 시작';

  // ─────────────────────────────────────────────────────────────────
  // Actions
  // ─────────────────────────────────────────────────────────────────

  Future<void> _handleStart() async {
    setState(() {
      _step = 1;
      _progress = const BackupProgress(state: BackupProgressState.idle);
    });

    // 영상까지 담으면 몇 분 걸린다. 그동안 화면이 꺼지지 않게 한다('주2').
    KeepScreenOn.set(this, true);
    try {
      await widget.onStart((progress) {
        if (!mounted) return;
        if (progress.fraction != null) _clock.start();
        setState(() => _progress = progress);
      });

      if (!mounted) return;
      if (widget.asks) {
        // 클립을 불러오면 앱이 다시 켜진다. 켜지지 않는 때를 위해 창을 남긴다.
        setState(() {
          _step = 2;
          _isSuccess = true;
        });
        return;
      }
      // 전에는 '백업했어요.'만 있는 창에서 '확인'을 한 번 더 눌러야 했다(12-29).
      Navigator.of(context).pop();
      showToast(widget.doneMessage?.call() ??
          (widget.type == BackupDialogType.backup ? '백업했어요.' : '다 불러왔어요.'));
    } on BackupCancelled {
      // 사용자가 저장 창을 닫았거나 '그만두기'를 눌렀다. 실패가 아니니 이 창도
      // 닫는다.
      if (mounted) Navigator.of(context).pop();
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
      restoreClipsWarning,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
    );
  }

  /// 2. 하는 중
  Widget _buildProgressStep(ThemeData theme) {
    final fraction = _progress.fraction;
    final left =
        fraction == null ? null : timeLeftText(_clock.elapsed, fraction);
    return SizedBox(
      width: double.maxFinite,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(
            key: const ValueKey('backup-progress'),
            value: fraction == 0 ? null : fraction,
            minHeight: 8,
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (fraction != null) '${(fraction * 100).round()}%',
              if (left != null) left,
            ].join(' · '),
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// 3. 결과 화면
  Widget _buildResultStep(ThemeData theme) {
    final isSuccess = _isSuccess ?? false;
    // 성공 시에도 테마 primary 색상 사용 (Theme.of 준수)
    final color =
        isSuccess ? theme.colorScheme.primary : theme.colorScheme.error;
    final icon = isSuccess ? Icons.check_circle_rounded : Icons.error_rounded;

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
            isSuccess ? '다 불러왔어요.' : failureMessage,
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
    if (_step == 1) {
      final stop = widget.stop;
      if (stop == null || !_progress.canStop) return null;
      return [
        TextButton(
          onPressed: _stopping
              ? null
              : () {
                  setState(() => _stopping = true);
                  stop.ask();
                },
          child: const Text('그만두기'),
        ),
      ];
    }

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
