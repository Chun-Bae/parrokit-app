// 파일 고르기·저장을 그만두면 실패 화면이 뜨지 않는다(5차 362).
//
// 전에는 저장 창을 닫기만 해도 '안 됐어요 / 백업하지 못했어요'라는 빨간
// 화면이 떠서, 앱이 망가진 것처럼 보였다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';

Future<void> _pumpDialog(
  WidgetTester tester,
  Future<void> Function(Function(BackupProgress)) onStart,
) async {
  // 앱에서처럼 창으로 띄운다. 백업은 뜨자마자 시작한다(12-28).
  await tester.pumpWidget(MaterialApp(
    scaffoldMessengerKey: scaffoldMessengerKey,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => BackupProgressDialog(
              type: BackupDialogType.backup,
              onStart: onStart,
            ),
          ),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

void main() {
  // 전에는 '백업 시작'이 있는 처음 단계로 돌아갔다. 백업에는 그 단계가 없다
  // (12-28) - 저장 창을 닫았으면 이 창도 닫는다.
  testWidgets('저장 창을 닫으면 이 창도 닫힌다', (tester) async {
    await _pumpDialog(tester, (_) async => throw const BackupCancelled());
    expect(find.byType(BackupProgressDialog), findsNothing);
    expect(find.text('열기'), findsOneWidget);
    expect(find.text('안 됐어요'), findsNothing);
    expect(find.text('백업하지 못했어요.'), findsNothing);
  });

  testWidgets('진짜 실패는 그대로 알린다', (tester) async {
    await _pumpDialog(tester, (_) async => throw Exception('파일을 저장하지 못했어요.'));
    expect(find.text('백업하지 못했어요.'), findsOneWidget);
    expect(find.text('파일을 저장하지 못했어요.'), findsOneWidget);
  });

  // 전에는 제목 '다 됐어요' 아래에 '백업했어요.'로 같은 말을 두 번 했다(12-28).
  testWidgets('잘 되면 백업했다고 한 번만 말한다', (tester) async {
    await _pumpDialog(tester, (_) async {});
    expect(find.text('백업했어요.'), findsOneWidget);
    expect(find.text('다 됐어요'), findsNothing);
    // 닫으려고 한 번 더 누르지 않는다(12-29).
    expect(find.text('확인'), findsNothing);
    expect(find.byType(BackupProgressDialog), findsNothing);
  });
}
