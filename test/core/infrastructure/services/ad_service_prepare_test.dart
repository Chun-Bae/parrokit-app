// 광고 SDK는 첫 광고를 부를 때 한 번 켠다(안드로이드 점검 215번).
//
// 전에는 앱을 켤 때 켜서, 광고를 볼 일이 없는 사람까지 켠 직후에 SDK가 띄우는
// WebView를 기다렸다. 테스트 기기 등록은 첫 요청보다 먼저여야 한다 - 늦으면
// 개발 기기에 진짜 광고가 나온다.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';

int? _firstRewarded;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('광고를 부르기 전에는 SDK를 켜지 않고, 부르면 한 번만 켠다', () async {
    AdService.adUnitIdForTest = 'unit';
    addTearDown(() => AdService.adUnitIdForTest = null);
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'loadRewardedAd') {
        _firstRewarded = (call.arguments as Map)['adId'] as int;
      }
      return call.method == 'MobileAds#initialize'
          ? InitializationStatus(const {})
          : null;
    });

    final ads = AdService();
    await pumpEventQueue();
    expect(calls, isEmpty);

    ads.loadInterstitialAd();
    ads.loadRewardedAd();
    // 준비를 기다리는 동안 또 불러도 겹쳐 부르지 않는다.
    ads.loadInterstitialAd();
    ads.loadRewardedAd();
    await pumpEventQueue();

    int count(String method) => calls.where((c) => c == method).length;
    expect(count('MobileAds#initialize'), 1);
    expect(count('MobileAds#updateRequestConfiguration'), 1);
    expect(count('loadInterstitialAd'), 1);
    expect(count('loadRewardedAd'), 1);

    final registered = calls.indexOf('MobileAds#updateRequestConfiguration');
    expect(registered, lessThan(calls.indexOf('loadInterstitialAd')));
    expect(registered, lessThan(calls.indexOf('loadRewardedAd')));
  });

  // 한 시간이 지난 광고는 안 뜬다. 앱을 켜 둔 채 다음 날 누르면 '아직 준비
  // 중이에요'만 나왔다(손님 눈 목록 39 '바3', 12-26).
  test('돌아오면 받아 둔 광고만 버리고 새로 받는다', () async {
    AdService.adUnitIdForTest = 'unit';
    addTearDown(() => AdService.adUnitIdForTest = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    int? rewardedId;
    messenger.setMockMethodCallHandler(instanceManager.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'loadRewardedAd') {
        rewardedId = (call.arguments as Map)['adId'] as int;
      }
      return null;
    });
    final ads = AdService();
    // 앞 테스트에서 부른 것이 아직 안 왔다. 받는 중이면 버릴 것이 없다.
    ads.renewLoadedAds();
    await pumpEventQueue();
    expect(calls, isEmpty);

    Future<void> event(String name, int id) => messenger.handlePlatformMessage(
        instanceManager.channel.name,
        instanceManager.channel.codec.encodeMethodCall(
            MethodCall('onAdEvent', {'adId': id, 'eventName': name})),
        (_) {});
    await event('onAdLoaded', _firstRewarded!);
    expect(ads.isRewardedAdReadyListenable.value, isTrue);

    ads.renewLoadedAds();
    expect(ads.isRewardedAdReadyListenable.value, isFalse);
    await pumpEventQueue();
    expect(calls, ['disposeAd', 'loadRewardedAd']);
    await event('onAdLoaded', rewardedId!);
    expect(ads.isRewardedAdReadyListenable.value, isTrue);
  });
}
