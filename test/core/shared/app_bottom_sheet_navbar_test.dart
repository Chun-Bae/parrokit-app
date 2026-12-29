import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

void main() {
  setUp(() => openAppSheetCount.value = 0);

  testWidgets('시트가 떠 있는 동안에만 탭 바 숨김 신호가 켜진다', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const Scaffold(body: SizedBox());
      }),
    ));

    expect(openAppSheetCount.value, 0);

    final future = showAppSheet<void>(
      context: ctx,
      builder: (_) => const SizedBox(height: 100, child: Text('시트')),
    );
    await tester.pumpAndSettle();
    expect(openAppSheetCount.value, 1);
    expect(find.text('시트'), findsOneWidget);

    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await future;
    expect(openAppSheetCount.value, 0);
  });

  // Flutter 기본값은 시트를 화면의 9/16에서 자른다. 폭 360·높이 640 폰에서
  // 연습 알림의 '닫기'가 화면 밖으로 나갔다(안드로이드 점검 193번).
  testWidgets('낮은 화면에서도 fullHeight: false 시트가 내용 높이만큼 뜬다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const Scaffold(body: SizedBox());
      }),
    ));
    showAppSheet<void>(
      context: ctx,
      fullHeight: false,
      builder: (_) => const Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 400),
        SizedBox(height: 50, child: Text('닫기')),
      ]),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('닫기')).bottom, lessThanOrEqualTo(640));
    // 내용보다 크게 뜨지도 않는다.
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(520));

    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('공통 시트를 안 쓰는 곳도 withNavBarHiddenForSheet로 같이 숨긴다',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const Scaffold(body: SizedBox());
      }),
    ));

    final future = withNavBarHiddenForSheet<void>(
      Navigator.of(ctx),
      () => showModalBottomSheet<void>(
        context: ctx,
        builder: (_) => const SizedBox(height: 100, child: Text('직접 시트')),
      ),
    );
    await tester.pumpAndSettle();
    expect(openAppSheetCount.value, 1);

    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await future;
    expect(openAppSheetCount.value, 0);
  });

  testWidgets('시트 두 개가 겹쳐 떠도 다 닫혀야 탭 바가 돌아온다', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const Scaffold(body: SizedBox());
      }),
    ));

    final first = showAppSheet<void>(
        context: ctx, builder: (_) => const SizedBox(height: 80));
    await tester.pumpAndSettle();
    final second = showAppSheet<void>(
        context: ctx, builder: (_) => const SizedBox(height: 80));
    await tester.pumpAndSettle();
    expect(openAppSheetCount.value, 2);

    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await second;
    expect(openAppSheetCount.value, 1);

    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await first;
    expect(openAppSheetCount.value, 0);
  });
}
