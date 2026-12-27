// 전면 광고가 사라지면 쇼츠에 한 번 알린다(안드로이드 점검 217번).
//
// 안드로이드에서 광고가 떠 있을 때 알림을 눌러 앱으로 돌아오면, 시스템이 광고
// 화면을 걷어 내고 SDK는 닫혔다고 알리지 않는다. 그러면 쇼츠 영상이 멈춘 채였다.
//
// 묶는 약속:
// - 안드로이드: 앱이 다시 앞에 오면 1초 뒤 닫힌 것으로 본다. SDK가 먼저 알리면 그때
// - 어느 쪽이 먼저든 한 번만 알린다
// - 아이폰: 광고가 앱 안에 떠서 나갔다 와도 남아 있다. SDK가 알릴 때만
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';

void main() {
  late int closed;
  late int adId;

  Future<void> event(WidgetTester tester, String name,
      {int? id, Map<String, Object?> extra = const {}}) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      instanceManager.channel.name,
      instanceManager.channel.codec.encodeMethodCall(MethodCall(
          'onAdEvent', {'adId': id ?? adId, 'eventName': name, ...extra})),
      (_) {},
    );
    await tester.pump();
  }

  /// 광고를 불러와 띄운 데까지 간다.
  Future<void> showAd(WidgetTester tester) async {
    closed = 0;
    AdService.adUnitIdForTest = 'unit';
    addTearDown(() => AdService.adUnitIdForTest = null);
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, (call) async {
      if (call.method == 'loadInterstitialAd' ||
          call.method == 'loadRewardedAd') {
        adId = (call.arguments as Map)['adId'] as int;
      }
      return call.method == 'MobileAds#initialize'
          ? InitializationStatus(const {})
          : null;
    });
    AdService().loadInterstitialAd();
    await tester.pump();
    await event(tester, 'onAdLoaded');
    AdService().showInterstitialAd(onClosed: () => closed++);
    await tester.pump();
    expect(closed, 0, reason: '아직 떠 있다');
  }

  void leaveAndReturn(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  // 준비(_prepare)가 앱에 하나뿐이라, 테스트를 나누면 앞 테스트의 가짜 시계에 묶여
  // 다음 테스트에서 광고를 못 부른다. 그래서 한 테스트에서 차례로 본다.
  testWidgets('광고가 사라지면 한 번만 알린다', (tester) async {
    // SDK가 안 알려도 앱이 앞에 오면 1초 뒤 닫힌 것으로 본다.
    await showAd(tester);
    final first = adId;
    leaveAndReturn(tester);
    await tester.pump(const Duration(milliseconds: 900));
    expect(closed, 0, reason: 'SDK가 알리기를 잠깐 기다린다');
    await tester.pump(const Duration(milliseconds: 200));
    expect(closed, 1);
    // 늦게 와도 또 알리지 않는다.
    await event(tester, 'onAdDismissedFullScreenContent', id: first);
    leaveAndReturn(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(closed, 1);

    // SDK가 알리면 바로, 한 번만.
    await showAd(tester);
    leaveAndReturn(tester);
    await event(tester, 'onAdDismissedFullScreenContent');
    expect(closed, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(closed, 1);

    // 아이폰은 나갔다 와도 광고가 남아 있으니 SDK를 기다린다.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await showAd(tester);
      leaveAndReturn(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(closed, 0);
      await event(tester, 'adDidDismissFullScreenContent');
      expect(closed, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }

    // 보상 광고를 눌렀는데 못 뜨면 부른 쪽에 알린다. 전에는 아무 일도 없었다.
    AdService.currentUid = () => null;
    AdService().loadRewardedAd();
    await tester.pump();
    await event(tester, 'onAdLoaded');
    final rewards = <int?>[];
    AdService().showRewardedAd(onRewarded: rewards.add);
    await tester.pump();
    expect(rewards, isEmpty);
    await event(tester, 'onFailedToShowFullScreenContent',
        extra: {'error': AdError(3, 'ads', 'The ad has expired.')});
    expect(rewards, [null]);
  });
}
