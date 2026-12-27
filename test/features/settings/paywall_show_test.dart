// 구독 화면 열기(진짜 Paywall)를 실제로 돌린다(정리 잡 반복 284).
//
// `RevenueCatPaywallPresenter.show`는 출시 빌드에서 '구독'을 누르면 도는 유일한 길인데, 지금까지는
// 소스 글자만 봤다(`paywall_not_ready_test`·`paywall_upgrade_test`). RevenueCat 두 채널을 가짜로 두고 돌린다.
// 틀리면 '구독'을 눌러도 아무 일이 없거나(고장처럼 보임), 광고 제거 화면이 뜬다.
//
// - 가장 높은 단계면 막고 알린다(스토어를 부르지 않는다)
// - 구독 offering(`parrokit_subscription`)이 없으면 '아직 상품이 없어요'
// - 있으면 **그 offering을 짚어** Paywall을 띄운다 / 안 떴으면(NOT_PRESENTED) '아직 상품이 없어요' /
//   샀거나 닫았으면 아무 말 없음
// - 스토어·Paywall이 넘어지면 '구독 화면을 열지 못했어요'
//
// 실행: flutter test test/features/settings/paywall_show_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/iap_provider.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_state.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';
import 'package:provider/provider.dart';

const _purchases = MethodChannel('purchases_flutter');
const _paywallUi = MethodChannel('purchases_ui_flutter');

Map<String, dynamic> _offering(String id) => {
      'identifier': id,
      'serverDescription': '',
      'metadata': <String, Object>{},
      'availablePackages': <Object>[],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> calls;
  late Object? offeringsAnswer;
  late Object? paywallAnswer;

  setUp(() {
    final original = internetLookup;
    internetLookup = () async => true;
    addTearDown(() => internetLookup = original);
    calls = [];
    offeringsAnswer = {
      'all': {subscriptionOfferingId: _offering(subscriptionOfferingId)},
      'current': null,
    };
    paywallAnswer = 'NOT_PRESENTED';
    messenger.setMockMethodCallHandler(_purchases, (call) async {
      calls.add('purchases ${call.method}');
      final answer = offeringsAnswer;
      if (answer is Exception) throw answer;
      return answer;
    });
    messenger.setMockMethodCallHandler(_paywallUi, (call) async {
      calls.add('paywall ${(call.arguments as Map)['offeringIdentifier']}');
      final answer = paywallAnswer;
      if (answer is Exception) throw answer;
      return answer;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_purchases, null);
    messenger.setMockMethodCallHandler(_paywallUi, null);
  });

  Future<void> show(WidgetTester tester,
      {Set<String> entitlements = const {}}) async {
    final iap = IapProvider()..activeEntitlements = entitlements;
    final sub = SubscriptionProvider(firestore: FakeFirebaseFirestore());
    late BuildContext ctx;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<IapProvider>.value(value: iap),
        ChangeNotifierProvider<SubscriptionProvider>.value(value: sub),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(body: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        })),
      ),
    ));
    await tester.runAsync(() => const RevenueCatPaywallPresenter().show(ctx));
    await tester.pump();
  }

  testWidgets('가장 높은 단계면 막고 알린다(스토어를 안 부른다)', (tester) async {
    await show(tester, entitlements: {maxEntitlementId});
    expect(find.text(subscriptionAlreadyToast), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('구독 offering이 없으면 아직 상품이 없다고', (tester) async {
    offeringsAnswer = {
      'all': {'ads_removal': _offering('ads_removal')},
      'current': _offering('ads_removal'),
    };
    await show(tester);
    expect(find.text(subscriptionNotReadyToast), findsOneWidget);
    expect(calls, ['purchases getOfferings']);
  });

  // 손님 눈 목록 28 '포2': 지하철에서 누르면 '아직 구독 상품이 없어요'였다.
  testWidgets('인터넷이 끊겨서면 상품이 없다고 하지 않는다', (tester) async {
    internetLookup = () async => false;
    offeringsAnswer = PlatformException(code: 'NETWORK');
    await show(tester);
    expect(find.text(offlineMessage), findsOneWidget);
    expect(find.text(subscriptionNotReadyToast), findsNothing);
  });

  testWidgets('그 offering을 짚어 띄우고, 안 떴으면 아직 상품이 없다고', (tester) async {
    await show(tester);
    expect(
        calls, ['purchases getOfferings', 'paywall $subscriptionOfferingId']);
    expect(find.text(subscriptionNotReadyToast), findsOneWidget);
  });

  testWidgets('샀거나 닫았으면 아무 말 없음', (tester) async {
    for (final result in ['PURCHASED', 'CANCELLED']) {
      paywallAnswer = result;
      await show(tester);
      expect(find.byType(SnackBar), findsNothing, reason: result);
    }
  });

  testWidgets('스토어가 넘어지면 열지 못했다고', (tester) async {
    offeringsAnswer = PlatformException(code: 'NETWORK');
    await show(tester);
    expect(find.text(subscriptionOpenFailedToast), findsOneWidget);
  });

  testWidgets('Paywall이 넘어지면 열지 못했다고', (tester) async {
    paywallAnswer = PlatformException(code: 'PAYWALL');
    await show(tester);
    expect(find.text(subscriptionOpenFailedToast), findsOneWidget);
  });

  testWidgets('아래 단계면 막지 않고 띄운다(올리기)', (tester) async {
    paywallAnswer = 'PURCHASED';
    await show(tester, entitlements: {plusEntitlementId});
    expect(calls.last, 'paywall $subscriptionOfferingId');
    expect(find.text(subscriptionAlreadyToast), findsNothing);
  });
}
