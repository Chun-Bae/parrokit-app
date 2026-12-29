// 광고 제거·패롯 충전 가게 화면을 여는 한 가지 길(정리 잡 반복 501).
//
// `store_paywall`(9줄)이 한 줄도 안 돌았다. RevenueCat 두 채널을 가짜로 두고
// 돌린다(`paywall_show_test`와 같은 방식). 틀리면 '광고 제거'를 눌렀는데
// 패롯 화면이 뜨거나, 상품이 없을 때 기본 offering(광고 제거)의 화면이 뜬다
// (5차 461에 실제로 있었다).
//
// 실행: flutter test test/features/settings/store_paywall_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/settings/more/presentation/sections/store_paywall.dart';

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
      'all': {
        adsRemovalOfferingId: _offering(adsRemovalOfferingId),
        parrotStoreOfferingId: _offering(parrotStoreOfferingId),
      },
      // 기본 offering은 광고 제거다. 짚지 않으면 이것이 뜬다.
      'current': _offering(adsRemovalOfferingId),
    };
    paywallAnswer = 'PURCHASED';
    messenger.setMockMethodCallHandler(_purchases, (call) async {
      calls.add('purchases ${call.method}');
      final answer = offeringsAnswer;
      if (answer is Exception) throw answer;
      return answer;
    });
    messenger.setMockMethodCallHandler(_paywallUi, (call) async {
      calls.add(
          '${call.method} ${(call.arguments as Map)['offeringIdentifier']}');
      final answer = paywallAnswer;
      if (answer is Exception) throw answer;
      return answer;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_purchases, null);
    messenger.setMockMethodCallHandler(_paywallUi, null);
  });

  Future<void> open(
      WidgetTester tester, Future<void> Function(BuildContext) opener) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })),
    ));
    await tester.runAsync(() => opener(ctx));
    await tester.pump();
  }

  test('offering 이름은 RevenueCat 대시보드와 같다', () {
    expect(adsRemovalOfferingId, 'parrokit_ads_removed');
    expect(parrotStoreOfferingId, 'parrokit_coins');
  });

  for (final (name, opener, id, toast) in [
    (
      '광고 제거',
      showAdsRemovalPaywall,
      adsRemovalOfferingId,
      adsRemovalNotReadyToast
    ),
    (
      '패롯 충전',
      showParrotStorePaywall,
      parrotStoreOfferingId,
      parrotStoreNotReadyToast
    ),
  ]) {
    group(name, () {
      testWidgets('제 offering을 짚어 띄우고, 산 뒤에는 아무 말 없다', (tester) async {
        await open(tester, opener);
        expect(calls, ['purchases getOfferings', 'presentPaywall $id']);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('제 offering이 없으면 기본 화면을 띄우지 않고 까닭을 말한다', (tester) async {
        offeringsAnswer = {
          'all': {'other': _offering('other')},
          'current': _offering(adsRemovalOfferingId),
        };
        await open(tester, opener);
        expect(calls, ['purchases getOfferings']);
        expect(find.text(toast), findsOneWidget);
      });

      testWidgets('스토어가 넘어지면 까닭을 말한다', (tester) async {
        offeringsAnswer = PlatformException(code: 'NETWORK');
        await open(tester, opener);
        expect(calls, ['purchases getOfferings']);
        expect(find.text(toast), findsOneWidget);
      });

      // 손님 눈 목록 28 '포2'.
      testWidgets('인터넷이 끊겨서면 잠시 뒤가 아니라 연결을 확인하라고 한다', (tester) async {
        internetLookup = () async => false;
        offeringsAnswer = PlatformException(code: 'NETWORK');
        await open(tester, opener);
        expect(find.text(toast), findsNothing);
        expect(find.text(offlineMessage), findsOneWidget);
      });

      testWidgets('가게 화면이 넘어져도 까닭을 말한다', (tester) async {
        paywallAnswer = PlatformException(code: 'PAYWALL');
        await open(tester, opener);
        expect(calls.last, 'presentPaywall $id');
        expect(find.text(toast), findsOneWidget);
      });

      // 전에는 구독과 달리 아무 말이 없어, 눌러도 아무 일이 없었다(12-29).
      testWidgets('가게 화면이 안 떴으면 까닭을 말한다', (tester) async {
        paywallAnswer = 'NOT_PRESENTED';
        await open(tester, opener);
        expect(find.text(toast), findsOneWidget);
      });

      testWidgets('여는 동안 또 눌러도 하나만 연다', (tester) async {
        await open(tester,
            (context) => Future.wait([opener(context), opener(context)]));
        expect(calls, ['purchases getOfferings', 'presentPaywall $id']);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('한 번 열고 나면 다시 열 수 있다', (tester) async {
        offeringsAnswer = PlatformException(code: 'NETWORK');
        await open(tester, opener);
        calls.clear();
        await open(tester, opener);
        expect(calls, ['purchases getOfferings']);
      });
    });
  }
}
