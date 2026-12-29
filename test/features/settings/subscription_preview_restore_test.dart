// 구독 미리보기 창(개발 빌드)의 열기와 '구매 복원'(정리 잡 반복 505).
//
// 창의 모양은 `subscription_entry_test`가 본다. 남은 것: 미리보기 Presenter가
// 실제로 창을 띄우는 길, 그리고 복원. 복원은 **창을 먼저 닫고** 살아 있는
// 화면(맨 위 내비게이터) 쪽에서 부른다. 열어 둔 채 부르면 결과 알림이 창
// 뒤에 가려 '눌러도 아무 일 없음'이 된다(5차, 시뮬레이터에서 겪었다).
// RevenueCat 채널은 `subscription_actions_test`처럼 가짜로 둔다.
//
// 실행: flutter test test/features/settings/subscription_preview_restore_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/iap_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_preview_sheet.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';
import 'package:provider/provider.dart';

const _purchases = MethodChannel('purchases_flutter');

Map<String, dynamic> _noEntitlements() => {
      'entitlements': {'all': {}, 'active': {}},
      'allPurchaseDates': {},
      'activeSubscriptions': [],
      'allPurchasedProductIdentifiers': [],
      'nonSubscriptionTransactions': [],
      'firstSeen': '2026-01-01T00:00:00Z',
      'originalAppUserId': 'u1',
      'allExpirationDates': {},
      'requestDate': '2026-01-01T00:00:00Z',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;

  /// 스토어의 답을 쥐고 있다. 진짜 복원은 몇 초 걸려서, 답이 올 때는 창이
  /// 이미 다 닫혀 있다. 바로 답하면 닫히는 도중이라 창 쪽에서 불러도 알림이
  /// 떠서 '뒤 화면에서 부른다'를 가려내지 못한다.
  late Completer<void> storeAnswers;

  setUp(() {
    calls = [];
    storeAnswers = Completer();
    messenger.setMockMethodCallHandler(_purchases, (call) async {
      calls.add(call.method);
      await storeAnswers.future;
      return _noEntitlements();
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(_purchases, null));

  /// [withRoot]면 앱처럼 맨 위 내비게이터에 [rootNavigatorKey]를 단다.
  Future<void> open(WidgetTester tester, {bool withRoot = true}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<IapProvider>.value(
      value: IapProvider(),
      child: MaterialApp(
        theme: AppTheme.light,
        navigatorKey: withRoot ? rootNavigatorKey : null,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => const PreviewPaywallPresenter().show(context),
              child: const Text('구독'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('구독'));
    await tester.pumpAndSettle();
  }

  Future<void> restore(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('subscription-restore')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // 창이 다 닫힌다
    // 답이 올 때까지 기다리는 표시가 돈다(12-29).
    expect(find.byKey(const ValueKey('wait-sign')),
        calls.isEmpty ? findsNothing : findsOneWidget);
    storeAnswers.complete();
    // 답이 채널을 거쳐 돌아오는 데 진짜 시간이 든다. 정해진 시간이 아니라
    // 알림이 뜨거나 스토어를 부르지 않았을 때까지 본다.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
      if (calls.isEmpty || find.byType(SnackBar).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('미리보기 Presenter는 미리보기 창을 띄운다', (tester) async {
    await open(tester);
    expect(find.byType(SubscriptionPreviewSheet), findsOneWidget);
    expect(calls, isEmpty, reason: '여는 것만으로 스토어를 부르지 않는다');
  });

  testWidgets('복원을 누르면 창을 닫고, 뒤 화면에서 복원해 결과를 알린다', (tester) async {
    await open(tester);
    await restore(tester);
    expect(find.byType(SubscriptionPreviewSheet), findsNothing);
    expect(calls, ['restorePurchases']);
    expect(find.text(subscriptionRestoreNoneToast), findsOneWidget);
  });

  testWidgets('맨 위 내비게이터를 못 찾으면 창만 닫고 복원은 부르지 않는다', (tester) async {
    await open(tester, withRoot: false);
    await restore(tester);
    expect(find.byType(SubscriptionPreviewSheet), findsNothing);
    expect(calls, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });
}
