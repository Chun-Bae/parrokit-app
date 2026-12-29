// 백업·불러오기 창이 **도는 동안** 무엇을 보여 주고 무엇을 막는지(정리 잡 반복 353).
//
// 시작 전 안내와 끝난 뒤(다 됐어요·안 됐어요·그만둠)는 묶여 있었지만, 그 사이는
// 한 줄도 돌지 않았다. 여기서 틀리면
// - 클립까지 되돌리는 도중에 뒤로가기로 창이 닫혀, 끝났는지도 모른 채 앱을 쓴다
// - 몇 분을 기다리는데 얼마나 남았는지 모르고, 그만둘 수도 없다(12-29)
// - 창이 사라진 뒤에 온 보고가 닫힌 화면을 건드려 넘어진다
//
// 실행: flutter test test/features/settings/backup_progress_steps_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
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
  late BackupStop stop;

  setUp(() {
    job = _Job();
    stop = BackupStop();
  });

  /// 앞 화면('더보기')에서 창을 띄운다. 닫히면 창이 없어진다.
  Future<void> open(WidgetTester tester,
      {BackupDialogType type = BackupDialogType.backup,
      BackupParts parts = const BackupParts.all(),
      String Function()? doneMessage}) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => BackupProgressDialog(
                  type: type,
                  parts: parts,
                  onStart: job.start,
                  doneMessage: doneMessage,
                  stop: stop,
                ),
              ),
              child: const Text('더보기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('더보기'));
    // 백업은 뜨자마자 돈다(12-28). 도는 표시가 끝없이 돌아 settle은 못 쓴다.
    if (type == BackupDialogType.backup || !parts.clips) {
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

  double? bar(WidgetTester tester) => tester
      .widget<LinearProgressIndicator>(
          find.byKey(const ValueKey('backup-progress')))
      .value;
  final stopButton = find.widgetWithText(TextButton, '그만두기');

  test('전체와 한 만큼을 다 알아야 얼마나 됐는지 안다', () {
    double? fraction({int? total, int? done}) => BackupProgress(
            state: BackupProgressState.compressing,
            totalBytes: total,
            processedBytes: done)
        .fraction;
    expect(fraction(), isNull);
    expect(fraction(total: 0, done: 5), isNull);
    expect(fraction(total: 10), isNull);
    expect(fraction(total: 10, done: 0), 0);
    expect(fraction(total: 10, done: 4), 0.4);
    // 도는 사이 파일이 커져도 막대를 넘기지 않는다.
    expect(fraction(total: 10, done: 12), 1);
  });

  group('도는 동안 보이는 것', () {
    testWidgets('백업은 막대와 얼마나 됐는지를 보인다', (tester) async {
      await run(tester);
      expect(job.starts, 1);
      expect(find.text('백업하는 중'), findsOneWidget);
      expect(find.text('데이터 백업'), findsNothing);
      expect(bar(tester), isNull, reason: '아직 모른다');
      expect(find.textContaining('%'), findsNothing);

      job.report(BackupProgressState.compressing,
          total: 200 * _mb, processed: 0);
      await tester.pump();
      expect(bar(tester), isNull);
      expect(find.text('0%'), findsOneWidget);

      job.report(BackupProgressState.compressing,
          total: 200 * _mb, processed: 85 * _mb);
      await tester.pump();
      expect(bar(tester), 0.425);
      expect(find.text('43%'), findsOneWidget);
      // 데이터 확인 · 데이터 압축 · 파일 저장 세 줄이 있었다(12-29).
      expect(find.textContaining('데이터'), findsNothing);
      expect(find.textContaining('MB'), findsNothing);
    });

    testWidgets('불러오기도 같다', (tester) async {
      await run(tester, type: BackupDialogType.restore);
      expect(find.text('불러오는 중'), findsOneWidget);
      expect(find.text('데이터 불러오기'), findsNothing);
      job.report(BackupProgressState.extracting, total: 10, processed: 5);
      await tester.pump();
      expect(bar(tester), 0.5);
      expect(find.text('50%'), findsOneWidget);
    });
  });

  group('그만두기', () {
    testWidgets('누르면 멈추라고 하고, 멈추면 창이 닫힌다', (tester) async {
      await run(tester);
      job.report(BackupProgressState.compressing, total: 10, processed: 5);
      await tester.pump();
      expect(stop.check, returnsNormally);

      await tester.tap(stopButton);
      await tester.pump();
      expect(stop.check, throwsA(isA<BackupCancelled>()));
      // 멈추기를 기다리는 동안 또 누르지 않게 한다.
      expect(tester.widget<TextButton>(stopButton).onPressed, isNull);
      expect(find.byType(BackupProgressDialog), findsOneWidget);

      job.fail(const BackupCancelled());
      await tester.pumpAndSettle();
      expect(find.byType(BackupProgressDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    // 여기서 멈추면 반쯤 바뀐 자료가 남는다.
    testWidgets('자료를 바꾸는 동안에는 없다', (tester) async {
      await run(tester, type: BackupDialogType.restore);
      job.report(BackupProgressState.extracting, total: 10, processed: 5);
      await tester.pump();
      expect(stopButton, findsOneWidget);

      job.report(BackupProgressState.restoring);
      await tester.pump();
      expect(stopButton, findsNothing);
      expect(bar(tester), isNull);
    });

    testWidgets('저장 창이 떠 있는 동안에도 없다', (tester) async {
      await run(tester);
      job.report(BackupProgressState.saving);
      await tester.pump();
      expect(stopButton, findsNothing);
    });
  });

  group('닫기', () {
    // 묻는 단계는 클립을 불러올 때만 있다(12-28, 12-29).
    testWidgets('백업은 묻지 않고 바로 시작한다', (tester) async {
      await open(tester);
      expect(job.starts, 1);
      expect(find.text('백업 시작'), findsNothing);
      expect(find.widgetWithText(TextButton, '취소'), findsNothing);
      expect(find.text('백업하는 중'), findsOneWidget);
    });

    // 문장·단어는 더하기만 해서 지워지는 것이 없다(12-29).
    testWidgets('문장·단어만 불러올 때도 바로 시작한다', (tester) async {
      await open(tester,
          type: BackupDialogType.restore,
          parts: const BackupParts(clips: false),
          doneMessage: () => '문장 3개를 불러왔어요.');
      expect(job.starts, 1);
      expect(find.text('불러오기 시작'), findsNothing);

      job.finish();
      await tester.pumpAndSettle();
      expect(find.byType(BackupProgressDialog), findsNothing);
      expect(find.text('문장 3개를 불러왔어요.'), findsOneWidget);
      expect(find.text('다 불러왔어요.'), findsNothing);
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

    // 전에는 '백업했어요.'만 있는 창에서 '확인'을 또 눌러야 했다(12-29).
    testWidgets('백업이 다 되면 창을 닫고 알린다', (tester) async {
      await run(tester);
      job.finish();
      await tester.pumpAndSettle();
      expect(find.byType(BackupProgressDialog), findsNothing);
      expect(find.widgetWithText(SnackBar, '백업했어요.'), findsOneWidget);
    });

    testWidgets('못 한 뒤에는 뒤로가기로도 닫힌다', (tester) async {
      await run(tester);
      job.fail(Exception('disk full'));
      await tester.pumpAndSettle();
      expect(find.text('백업하지 못했어요.'), findsOneWidget);

      await back(tester);
      expect(find.byType(BackupProgressDialog), findsNothing);
    });
  });

  group('불러오기가 끝난 뒤', () {
    // 클립을 불러오면 앱이 다시 켜진다. 켜지지 않아도 알 수 있게 창을 남긴다.
    testWidgets('클립까지 불러왔으면 창에서 다 됐다고 한다', (tester) async {
      await run(tester, type: BackupDialogType.restore);
      job.finish();
      await tester.pumpAndSettle();

      // 전에는 제목 '다 됐어요'가 같은 말을 한 번 더 했다(12-28).
      expect(find.text('다 됐어요'), findsNothing);
      expect(find.text('데이터 불러오기'), findsNothing);
      expect(find.text('다 불러왔어요.'), findsOneWidget);
      expect(find.text('백업했어요.'), findsNothing);
      expect(find.text('불러오는 중'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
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
