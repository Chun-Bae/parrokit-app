// 구독(광고 없애기) 상태: RevenueCat 구매 정보를 읽고 따라가기(정리 잡 반복 258).
//
// `IapProvider`(26줄 중 23줄 안 돎)는 RevenueCat 채널을 불러 테스트에서 돌지 않았다.
// 틀리면 산 사람에게 광고가 나오거나, 안 산 사람이 광고 없는 앱을 쓴다. 채널을 가짜로 둔다.
//
// - 처음: 구매 정보를 읽어 `parrokit_ads_removed`가 켜져 있으면 프리미엄, 읽기가 끝나면 로딩 끔
// - 처음 읽기가 넘어져도 앱은 넘어지지 않고 프리미엄 아님으로 둔다
// - 스토어가 바뀐 정보를 밀어 주면 따라간다. 같은 것이면 알리지 않는다
// - 프리미엄은 그대로여도 켜진 것들이 바뀌면 알린다(구독 단계를 그것으로 본다)
// - 복원: 스토어까지 다녀왔으면 true, 넘어지면 false
// - 닫으면 더는 따라가지 않는다
//
// 실행: flutter test test/core/state/iap_provider_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/iap_provider.dart';

const _channel = MethodChannel('purchases_flutter');

Map<String, dynamic> _entitlement(String id) => {
      'identifier': id,
      'isActive': true,
      'willRenew': true,
      'latestPurchaseDate': '2026-12-01T00:00:00Z',
      'originalPurchaseDate': '2026-12-01T00:00:00Z',
      'productIdentifier': 'p.$id',
      'isSandbox': true,
    };

Map<String, dynamic> _info(List<String> active) => {
      'entitlements': {
        'all': {for (final id in active) id: _entitlement(id)},
        'active': {for (final id in active) id: _entitlement(id)},
      },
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

  late List<String> serverActive;
  late bool failCalls;
  late bool configured;
  late List<String> calls;
  late IapProvider iap;
  late int notified;

  setUp(() {
    serverActive = [];
    failCalls = false;
    configured = true;
    calls = [];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      if (call.method == 'isConfigured') return configured;
      if (failCalls) throw PlatformException(code: 'NETWORK');
      return _info(serverActive);
    });
    iap = IapProvider();
    notified = 0;
    iap.addListener(() => notified++);
  });

  tearDown(() {
    iap.dispose();
    messenger.setMockMethodCallHandler(_channel, null);
  });

  /// 스토어가 바뀐 구매 정보를 밀어 준다(네이티브 → 앱).
  Future<void> push(List<String> active) async {
    await messenger.handlePlatformMessage(
        _channel.name,
        const StandardMethodCodec().encodeMethodCall(
            MethodCall('Purchases-CustomerInfoUpdated', _info(active))),
        (_) {});
  }

  group('처음', () {
    test('광고 없애기가 켜져 있으면 프리미엄, 로딩 끔', () async {
      serverActive = [IapProvider.entitlementId];
      expect(iap.loading, isTrue);
      await iap.init();
      expect(iap.isPremium, isTrue);
      expect(iap.activeEntitlements, {IapProvider.entitlementId});
      expect(iap.loading, isFalse);
    });

    test('다른 것만 켜져 있으면 프리미엄 아님', () async {
      serverActive = ['parrokit_plus'];
      await iap.init();
      expect(iap.isPremium, isFalse);
      expect(iap.activeEntitlements, {'parrokit_plus'});
    });

    // 키가 없어 RevenueCat을 안 켠 빌드(안드로이드 키 비움). 읽기를 부르면
    // 켤 때마다 오류가 Crashlytics에 올라갔다(안드로이드 점검 185).
    test('RevenueCat이 꺼져 있으면 읽지 않고 프리미엄 아님, 로딩 끔', () async {
      configured = false;
      serverActive = [IapProvider.entitlementId];
      await iap.init();
      expect(calls, isNot(contains('getCustomerInfo')));
      expect(iap.isPremium, isFalse);
      expect(iap.loading, isFalse);
    });

    test('읽기가 넘어져도 넘어지지 않고 프리미엄 아님, 로딩 끔', () async {
      failCalls = true;
      await iap.init();
      expect(iap.isPremium, isFalse);
      expect(iap.loading, isFalse);
    });
  });

  group('밀어 준 정보 따라가기', () {
    setUp(() async {
      // RevenueCat은 마지막으로 밀려 온 정보를 전역으로 들고 있다가 새 듣는 이에게
      // 곧바로 다시 준다(아래 '지금 동작'). 테스트끼리 섞이지 않게 비운 정보로 시작한다.
      await push([]);
      await iap.init();
      notified = 0;
    });

    test('사면 프리미엄, 끝나면 풀린다', () async {
      await push([IapProvider.entitlementId]);
      expect(iap.isPremium, isTrue);
      expect(notified, 1);
      await push([]);
      expect(iap.isPremium, isFalse);
      expect(notified, 2);
    });

    test('같은 것이면 알리지 않는다', () async {
      await push([IapProvider.entitlementId]);
      await push([IapProvider.entitlementId]);
      expect(notified, 1);
    });

    test('프리미엄은 그대로여도 켜진 것이 바뀌면 알린다', () async {
      await push([IapProvider.entitlementId]);
      await push([IapProvider.entitlementId, 'parrokit_plus']);
      expect(iap.isPremium, isTrue);
      expect(
          iap.activeEntitlements, {IapProvider.entitlementId, 'parrokit_plus'});
      expect(notified, 2);
    });

    test('닫으면 더는 따라가지 않는다', () async {
      final other = IapProvider();
      await other.init();
      other.dispose();
      await push([IapProvider.entitlementId]);
      expect(other.isPremium, isFalse);
      expect(iap.isPremium, isTrue, reason: '열려 있는 쪽은 따라간다');
    });
  });

  // 지금 동작(결함 후보): `init`은 구매 정보를 새로 읽은 **뒤에** 듣는 이를 붙이는데,
  // RevenueCat이 그때 마지막으로 밀려 온 정보를 곧바로 다시 준다. 밀려 온 것이 새로 읽은
  // 것보다 오래됐으면 옛 상태로 덮인다. 앱은 시작할 때 한 번만 `init`해서 드물다.
  test('지금 동작: 처음 읽은 정보 위에 그 전에 밀려 온 정보가 덮인다', () async {
    await push([IapProvider.entitlementId]);
    serverActive = [];
    final fresh = IapProvider();
    addTearDown(fresh.dispose);
    await fresh.init();
    expect(fresh.isPremium, isTrue, reason: '새로 읽은 것은 프리미엄 아님이었다');
    await push([]); // 다른 테스트에 남기지 않는다
  });

  group('복원', () {
    test('스토어까지 다녀왔으면 true, 정보를 반영한다', () async {
      serverActive = [IapProvider.entitlementId];
      expect(await iap.restorePurchases(), isTrue);
      expect(iap.isPremium, isTrue);
    });

    test('넘어지면 false, 상태는 그대로', () async {
      failCalls = true;
      expect(await iap.restorePurchases(), isFalse);
      expect(iap.isPremium, isFalse);
    });
  });
}
