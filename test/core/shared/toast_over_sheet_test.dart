// 창이 떠 있을 때 띄운 알림은 그 창 위에 보여야 한다(12-29).
//
// 알림(SnackBar)은 화면의 Scaffold가 그려서, 아래에서 올라온 창에 덮인다.
// 시험지를 못 만들거나 자막 영상을 저장해도 창 뒤에서만 말했다. 창마다 따로 고쳐
// 왔는데, 이제 `showToast`가 한 곳에서 가린다.
//
// 실행: flutter test test/core/shared/toast_over_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

void main() {
  final toast = find.byKey(const ValueKey('toast-over-sheet'));

  Future<BuildContext> open(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    VoidCallback? onSheetButton,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    showAppSheet<void>(
      context: page,
      builder: (_) => SizedBox(
        height: 400,
        width: double.infinity,
        child: TextButton(
          key: const ValueKey('sheet-button'),
          onPressed: onSheetButton ?? () {},
          child: const Text('창 안의 단추'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return page;
  }

  testWidgets('창이 떠 있으면 창 위에 띄우고, 다 보이면 거둔다', (tester) async {
    await open(tester);
    showToast('저장하지 못했어요.');
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(toast.hitTestable(), findsNothing, reason: '단추가 없으면 손가락을 지나 보낸다');
    expect(find.text('저장하지 못했어요.'), findsOneWidget);
    // 창보다 위에 그려야 한다.
    final order = tester.allWidgets.toList();
    expect(
      order.indexWhere((w) => w.key == const ValueKey('toast-over-sheet')),
      greaterThan(
          order.indexWhere((w) => w.key == const ValueKey('sheet-button'))),
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(toast, findsNothing);
  });

  testWidgets('알림에 가린 창의 단추도 눌린다', (tester) async {
    var pressed = 0;
    await open(tester, onSheetButton: () => pressed++);
    showToast('저장하지 못했어요.');
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(toast));
    expect(pressed, 1);
  });

  testWidgets('새 알림은 앞 알림을 갈고, 창을 닫은 뒤에는 화면에 띄운다', (tester) async {
    final page = await open(tester);
    showToast('하나');
    await tester.pump(const Duration(milliseconds: 300));
    showToast('둘');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('하나'), findsNothing);
    expect(find.text('둘'), findsOneWidget);

    Navigator.of(page).pop();
    await tester.pump(const Duration(milliseconds: 500));
    showToast('셋');
    await tester.pump(const Duration(milliseconds: 500));
    expect(toast, findsNothing);
    expect(find.text('둘'), findsNothing);
    expect(find.widgetWithText(SnackBar, '셋'), findsOneWidget);
  });

  testWidgets('단추가 달린 알림은 창 위에서도 눌리고, 누르면 걷힌다', (tester) async {
    await open(tester);
    var pressed = 0;
    showToast('음성이 없어요.', action: (label: '음성 받기', onPressed: () => pressed++));
    await tester.pumpAndSettle();
    await tester.tap(find.text('음성 받기'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(toast, findsNothing);
  });

  testWidgets('자판이 올라와 있으면 그 위에 띄운다', (tester) async {
    await open(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    showToast('저장하지 못했어요.');
    await tester.pumpAndSettle();
    expect(tester.getRect(toast).bottom, lessThanOrEqualTo(500));
  });

  testWidgets('넓은 화면의 가운데 카드 위에도 띄운다', (tester) async {
    await open(tester, size: const Size(1000, 1200));
    showToast('저장하지 못했어요.');
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(toast, findsOneWidget);
  });
}
