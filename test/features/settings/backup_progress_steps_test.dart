// 백업·불러오기 창이 **도는 동안** 무엇을 보여 주고 무엇을 막는지(정리 잡 반복 353).
//
// 시작 전 안내와 끝난 뒤(다 됐어요·안 됐어요·그만둠)는 묶여 있었지만, 그 사이는
// 한 줄도 돌지 않았다. 여기서 틀리면
// - 클립까지 되돌리는 도중에 뒤로가기로 창이 닫혀, 끝났는지도 모른 채 앱을 쓴다
// - 지금 하는 단계가 아니라 다른 단계에 도는 표시가 붙는다
// - 창이 사라진 뒤에 온 보고가 닫힌 화면을 건드려 넘어진다
//
// 실행: flutter test test/features/settings/backup_progress_steps_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';

const _mb = 1024 * 1024;

/// 창이 시킨 일을 쥐고 있다가, 테스트가 보고하고 끝낸다.
class _Job {
  int starts = 0;
  Function(BackupProgress)? _report;
  Completer<void>? _done;

  Future<void> start(Function(BackupProgress) onProgress) {
    starts++;
    _report = onProgress;
    _done = Completer<void>();
    return _done!.future;
  }

  void report(BackupProgressState state, {int? total, int? processed}) =>
      _report!(BackupProgress(
          state: state, totalBytes: total, processedBytes: processed));

  void finish() => _done!.complete();
  void fail(Object error) => _done!.completeError(error);
}

void main() {
  late _Job job;

  setUp(() => job = _Job());

  /// 앞 화면('더보기')에서 창을 띄운다. 닫히면 창이 없어진다.
  Future<void> open(WidgetTester tester,
      {BackupDialogType type = BackupDialogType.backup}) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) =>
                    BackupProgressDialog(type: type, onStart: job.start),
              ),
              child: const Text('더보기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('더보기'));
    // 백업은 뜨자마자 돈다(12-28). 도는 표시가 끝없이 돌아 settle은 못 쓴다.
    if (type == BackupDialogType.backup) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    } else {
      await tester.pumpAndSettle();
    }
    expect(find.byType(BackupProgressDialog), findsOneWidget);
  }

  /// 도는 단계로 간다. 백업은 묻지 않고 바로 돌고, 불러오기는 시작을 눌러야
  /// 돈다. 도는 표시가 끝없이 돌아 settle은 못 쓴다.
  Future<void> run(WidgetTester tester,
      {BackupDialogType type = BackupDialogType.backup}) async {
    await open(tester, type: type);
    if (type == BackupDialogType.restore) {
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
    }
  }

  Future<bool> back(WidgetTester tester) async {
    final popped =
        await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return popped;
  }

  /// 그 단계 줄이 지금 어떤 꼴인가: 끝남 / 도는 중 / 기다림.
  String status(WidgetTester tester, String label) {
    final row =
        find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
    bool has(Finder what) =>
        find.descendant(of: row, matching: what).evaluate().isNotEmpty;
    final bold = tester.widget<Text>(find.text(label)).style!.fontWeight ==
        FontWeight.bold;
    if (has(find.byIcon(Icons.check_circle))) return bold ? '?' : '끝남';
    if (has(find.byType(CircularProgressIndicator))) {
      return bold ? '도는 중' : '?';
    }
    if (has(find.byIcon(Icons.circle_outlined))) return bold ? '?' : '기다림';
    return '?';
  }

  List<String> statuses(WidgetTester tester, List<String> labels) =>
      [for (final label in labels) status(tester, label)];

  const backupLabels = ['데이터 확인', '데이터 압축', '파일 저장'];
  const restoreLabels = ['파일 확인', '압축 풀기', '데이터 넣기'];

  group('용량 표시', () {
    test('전체를 모르면 적지 않는다', () {
      expect(const BackupProgress(state: BackupProgressState.saving).sizeLabel,
          isNull);
      expect(
          const BackupProgress(
                  state: BackupProgressState.saving,
                  totalBytes: 0,
                  processedBytes: 5 * _mb)
              .sizeLabel,
          isNull);
    });

    test('전체만 알면 전체만 적는다', () {
      expect(
          const BackupProgress(
                  state: BackupProgressState.saving, totalBytes: 35 * _mb)
              .sizeLabel,
          '35.0 MB');
    });

    test('처리한 양도 알면 앞에 적는다', () {
      expect(
          const BackupProgress(
                  state: BackupProgressState.saving,
                  totalBytes: 35 * _mb,
                  processedBytes: 13107200)
              .sizeLabel,
          '12.5 / 35.0 MB');
      // 아직 0이어도 '모른다'가 아니다.
      expect(
          const BackupProgress(
                  state: BackupProgressState.saving,
                  totalBytes: 35 * _mb,
                  processedBytes: 0)
              .sizeLabel,
          '0.0 / 35.0 MB');
    });
  });

  group('도는 동안 보이는 것', () {
    testWidgets('백업은 세 단계와 머리말을 보이고 단추는 없다', (tester) async {
      await run(tester);

      expect(job.starts, 1);
      expect(find.text('데이터 백업'), findsOneWidget);
      expect(find.text('백업하는 중'), findsOneWidget);
      for (final label in backupLabels) {
        expect(find.text(label), findsOneWidget);
      }
      for (final label in restoreLabels) {
        expect(find.text(label), findsNothing);
      }
      // 뒤 화면의 단추는 세지 않는다.
      Finder inDialog(Type type) => find.descendant(
          of: find.byType(BackupProgressDialog), matching: find.byType(type));
      expect(inDialog(TextButton), findsNothing);
      expect(inDialog(FilledButton), findsNothing);
    });

    testWidgets('불러오기는 제 세 단계와 머리말을 보인다', (tester) async {
      await run(tester, type: BackupDialogType.restore);

      expect(find.text('데이터 불러오기'), findsOneWidget);
      expect(find.text('불러오는 중'), findsOneWidget);
      for (final label in restoreLabels) {
        expect(find.text(label), findsOneWidget);
      }
      for (final label in backupLabels) {
        expect(find.text(label), findsNothing);
      }
    });

    testWidgets('아직 보고가 없으면 셋 다 기다린다', (tester) async {
      await run(tester);
      expect(statuses(tester, backupLabels), ['기다림', '기다림', '기다림']);
    });

    testWidgets('보고한 단계만 돌고 앞 단계는 끝난 것으로 보인다', (tester) async {
      await run(tester);

      job.report(BackupProgressState.checking);
      await tester.pump();
      expect(statuses(tester, backupLabels), ['도는 중', '기다림', '기다림']);

      job.report(BackupProgressState.compressing);
      await tester.pump();
      expect(statuses(tester, backupLabels), ['끝남', '도는 중', '기다림']);

      job.report(BackupProgressState.saving);
      await tester.pump();
      expect(statuses(tester, backupLabels), ['끝남', '끝남', '도는 중']);
    });

    testWidgets('불러오기도 제 단계 차례로 간다', (tester) async {
      await run(tester, type: BackupDialogType.restore);

      job.report(BackupProgressState.extracting);
      await tester.pump();
      expect(statuses(tester, restoreLabels), ['끝남', '도는 중', '기다림']);

      job.report(BackupProgressState.restoring);
      await tester.pump();
      expect(statuses(tester, restoreLabels), ['끝남', '끝남', '도는 중']);
    });

    // 지금 동작: 제 것이 아닌 단계는 어느 줄에도 안 붙는다(다 기다림).
    testWidgets('다른 쪽 단계를 보고하면 어느 줄도 돌지 않는다(지금 동작)', (tester) async {
      await run(tester);

      job.report(BackupProgressState.extracting);
      await tester.pump();
      expect(statuses(tester, backupLabels), ['기다림', '기다림', '기다림']);
    });

    testWidgets('용량을 보고하면 머리말 옆에 적고, 용량 없는 보고가 오면 지운다', (tester) async {
      await run(tester);
      expect(find.textContaining('MB'), findsNothing);

      job.report(BackupProgressState.compressing,
          total: 35 * _mb, processed: 13107200);
      await tester.pump();
      expect(find.text('12.5 / 35.0 MB'), findsOneWidget);

      job.report(BackupProgressState.saving);
      await tester.pump();
      expect(find.textContaining('MB'), findsNothing);
    });
  });

  group('닫기', () {
    // 묻는 단계는 불러오기에만 있다(12-28). 백업은 고르면 바로 시작한다.
    testWidgets('백업은 묻지 않고 바로 시작한다', (tester) async {
      await open(tester);
      expect(job.starts, 1);
      expect(find.text('백업 시작'), findsNothing);
      expect(find.widgetWithText(TextButton, '취소'), findsNothing);
      expect(find.text('백업하는 중'), findsOneWidget);
    });

    testWidgets('취소를 누르면 시작하지 않고 닫는다', (tester) async {
      await open(tester, type: BackupDialogType.restore);
      expect(find.text('불러오기 시작'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '취소'));
      await tester.pumpAndSettle();

      expect(find.byType(BackupProgressDialog), findsNothing);
      expect(job.starts, 0);
    });

    testWidgets('시작 전에는 뒤로가기로 닫힌다', (tester) async {
      await open(tester, type: BackupDialogType.restore);
      expect(await back(tester), isTrue);
      expect(find.byType(BackupProgressDialog), findsNothing);
      expect(job.starts, 0);
    });

    // 클립까지 되돌리는 도중에 창만 닫히면 끝났는지 알 길이 없다.
    testWidgets('도는 동안에는 뒤로가기로 닫히지 않는다', (tester) async {
      await run(tester, type: BackupDialogType.restore);
      job.report(BackupProgressState.restoring);
      await tester.pump();

      await back(tester);
      expect(find.byType(BackupProgressDialog), findsOneWidget);
      expect(find.text('불러오는 중'), findsOneWidget);
    });

    testWidgets('끝난 뒤 확인을 누르면 닫는다', (tester) async {
      await run(tester);
      job.finish();
      await tester.pumpAndSettle();
      expect(find.text('백업했어요.'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, '확인'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupProgressDialog), findsNothing);
    });

    testWidgets('끝난 뒤에는 뒤로가기로도 닫힌다', (tester) async {
      await run(tester);
      job.fail(Exception('disk full'));
      await tester.pumpAndSettle();
      expect(find.text('백업하지 못했어요.'), findsOneWidget);

      await back(tester);
      expect(find.byType(BackupProgressDialog), findsNothing);
    });
  });

  group('불러오기가 끝난 뒤', () {
    testWidgets('다 되면 불러왔다고 한다', (tester) async {
      await run(tester, type: BackupDialogType.restore);
      job.finish();
      await tester.pumpAndSettle();

      // 전에는 제목 '다 됐어요'가 같은 말을 한 번 더 했다(12-28).
      expect(find.text('다 됐어요'), findsNothing);
      expect(find.text('데이터 불러오기'), findsNothing);
      expect(find.text('다 불러왔어요.'), findsOneWidget);
      expect(find.text('백업했어요.'), findsNothing);
      // 도는 표시와 단계는 걷힌다.
      expect(find.text('불러오는 중'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('못 하면 불러오지 못했다고 하고 할 일을 적는다(원문은 감춘다)', (tester) async {
      await run(tester, type: BackupDialogType.restore);
      job.fail(const FormatException('bad zip header'));
      await tester.pumpAndSettle();

      expect(find.text('안 됐어요'), findsNothing);
      expect(find.text(loadFailedMessage), findsOneWidget);
      expect(find.text('백업 파일이 맞는지 확인하고 다시 해 보세요.'), findsOneWidget);
      expect(find.text('백업하지 못했어요.'), findsNothing);
      expect(find.textContaining('zip header'), findsNothing);
    });
  });

  // 묻는 단계가 있는 불러오기에서 본다. 백업은 저장 창을 닫으면 이 창도 닫힌다.
  testWidgets('그만둔 뒤 다시 시작하면 지난 단계와 용량이 남지 않는다', (tester) async {
    await run(tester, type: BackupDialogType.restore);
    job.report(BackupProgressState.extracting, total: 35 * _mb);
    await tester.pump();
    expect(find.text('35.0 MB'), findsOneWidget);

    // 파일 고르는 창을 닫았다.
    job.fail(const BackupCancelled());
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '불러오기 시작'), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(job.starts, 2);
    expect(find.textContaining('MB'), findsNothing);
    expect(statuses(tester, restoreLabels), ['기다림', '기다림', '기다림']);
  });

  testWidgets('백업은 저장 창을 닫으면 이 창도 닫힌다', (tester) async {
    await run(tester);
    job.fail(const BackupCancelled());
    await tester.pumpAndSettle();
    expect(find.byType(BackupProgressDialog), findsNothing);
    expect(job.starts, 1);
  });

  // 불러오기는 끝에 앱을 다시 띄운다. 창이 먼저 사라진 뒤에 보고나 결과가 온다.
  group('창이 사라진 뒤에 와도 넘어지지 않는다', () {
    Future<void> vanish(WidgetTester tester) async {
      await run(tester, type: BackupDialogType.restore);
      await tester.pumpWidget(const SizedBox());
      expect(find.byType(BackupProgressDialog), findsNothing);
    }

    testWidgets('보고', (tester) async {
      await vanish(tester);
      job.report(BackupProgressState.restoring, total: 35 * _mb);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('끝남', (tester) async {
      await vanish(tester);
      job.finish();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('실패', (tester) async {
      await vanish(tester);
      job.fail(Exception('boom'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('그만둠', (tester) async {
      await vanish(tester);
      job.fail(const BackupCancelled());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
