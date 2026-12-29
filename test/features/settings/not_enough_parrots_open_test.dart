// 패롯이 모자랄 때 안내 창을 여는 길(정리 잡 반복 522).
//
// 창의 모양과 단추는 `not_enough_parrots_test`가 본다(창을 바로 그려서).
// 남은 것: 화면을 쥐지 않은 Provider가 부르는 `showNotEnoughParrots`는 앱의
// 맨 위 화면이 있으면 토스트가 아니라 **창**을 띄운다. 창을 여는 함수는
// 숫자와 충전·구독 길을 그대로 넘긴다. 하나라도 빠지면 '충전하기'가 엉뚱한
// 곳(진짜 스토어)을 연다.
//
// 실행: flutter test test/features/settings/not_enough_parrots_open_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/subscription/presentation/not_enough_parrots_sheet.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paywall implements PaywallPresenter {
  int shown = 0;
  @override
  Future<void> show(BuildContext context) async => shown++;
}

class _User extends ChangeNotifier implements UserProvider {
  _User(this.parrots);
  int parrots;

  void rise(int to) {
    parrots = to;
    notifyListeners();
  }

  @override
  AppUser? get currentUser => AppUser(id: 'uid-1', parrots: parrots);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<BuildContext> pump(WidgetTester tester, {_User? user}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sub = SubscriptionProvider(firestore: FakeFirebaseFirestore());
    addTearDown(sub.dispose);
    late BuildContext ctx;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SubscriptionProvider>.value(value: sub),
        if (user != null)
          ChangeNotifierProvider<UserProvider>.value(value: user),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(body: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        })),
      ),
    ));
    return ctx;
  }

  testWidgets('맨 위 화면이 있으면 토스트가 아니라 창을 띄운다', (tester) async {
    await pump(tester);
    showNotEnoughParrots(needed: 6, have: 3);
    await tester.pumpAndSettle();
    expect(find.byType(NotEnoughParrotsSheet), findsOneWidget);
    expect(find.text(notEnoughParrotsBody(needed: 6, have: 3)), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  // 전에는 창을 먼저 닫았다. 값만 보고 돌아오면 광고로 받는 길까지 사라졌다(12-29).
  testWidgets('여는 함수는 충전 길을 넘긴다: 창을 열어 둔 채 그 길로 간다', (tester) async {
    final ctx = await pump(tester);
    var toppedUp = 0;
    showNotEnoughParrotsSheet(ctx,
        needed: 5, have: 4, onTopup: (_) async => toppedUp++);
    await tester.pumpAndSettle();
    final sheet = tester
        .widget<NotEnoughParrotsSheet>(find.byType(NotEnoughParrotsSheet));
    expect((sheet.needed, sheet.have), (5, 4));

    await tester.tap(find.byKey(const ValueKey('not-enough-topup')));
    await tester.pumpAndSettle();
    expect(toppedUp, 1);
    expect(find.byType(NotEnoughParrotsSheet), findsOneWidget);
  });

  testWidgets('여는 함수는 구독 길도 넘긴다', (tester) async {
    final ctx = await pump(tester);
    final paywall = _Paywall();
    showNotEnoughParrotsSheet(ctx, needed: 5, have: 4, presenter: paywall);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('not-enough-subscribe')));
    await tester.pumpAndSettle();
    expect(paywall.shown, 1);
  });

  // 전에는 여는 순간의 수가 그대로 남아, 광고를 보고 패롯을 받아도 창은 여전히
  // 모자라다고 했다(12-29).
  testWidgets('패롯이 오르면 적힌 수가 따라 오르고, 다 모이면 저절로 닫힌다', (tester) async {
    final user = _User(0);
    final ctx = await pump(tester, user: user);
    showNotEnoughParrotsSheet(ctx, needed: 6, have: 0);
    await tester.pumpAndSettle();

    user.rise(3);
    await tester.pumpAndSettle();
    expect(find.text(notEnoughParrotsBody(needed: 6, have: 3)), findsOneWidget);

    user.rise(6);
    await tester.pumpAndSettle();
    expect(find.byType(NotEnoughParrotsSheet), findsNothing);
  });

  testWidgets("'짜잔' 덮개가 떠 있으면 그것이 걷힌 뒤에 닫는다", (tester) async {
    final user = _User(0);
    final ctx = await pump(tester, user: user);
    showNotEnoughParrotsSheet(ctx, needed: 3, have: 0);
    await tester.pumpAndSettle();
    showDialog<void>(context: ctx, builder: (_) => const Text('덮개'));
    await tester.pumpAndSettle();

    user.rise(3);
    await tester.pumpAndSettle();
    expect(find.text('덮개'), findsOneWidget);
    expect(find.byType(NotEnoughParrotsSheet), findsOneWidget);

    rootNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('덮개'), findsNothing);
    expect(find.byType(NotEnoughParrotsSheet), findsNothing);
  });

  testWidgets('열 때부터 넉넉했으면 저절로 닫지 않는다', (tester) async {
    final ctx = await pump(tester, user: _User(9));
    showNotEnoughParrotsSheet(ctx, needed: 5, have: 9);
    await tester.pumpAndSettle();
    expect(find.byType(NotEnoughParrotsSheet), findsOneWidget);
  });

  testWidgets('충전 화면을 못 열면 까닭을 알림이 아니라 단추 아래에 적는다', (tester) async {
    final user = _User(0);
    final ctx = await pump(tester, user: user);
    showNotEnoughParrotsSheet(ctx, needed: 6, have: 0);
    await tester.pumpAndSettle();
    // 테스트에는 스토어가 없어 늘 못 연다.
    final topup = find.byKey(const ValueKey('not-enough-topup'));
    final note = find.byKey(const ValueKey('get-parrots-note'));
    await tester.runAsync(() => tester.tap(topup));
    // 정해진 시간만 기다리면 컴퓨터가 바쁠 때 모자란다(12-29). 적힐 때까지 본다.
    for (var i = 0; i < 200 && note.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(note, findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.widget<OutlinedButton>(topup).onPressed, isNotNull);

    // 패롯이 들어오면 지난 말은 거둔다.
    user.rise(3);
    await tester.pumpAndSettle();
    expect(note, findsNothing);
  });
}
