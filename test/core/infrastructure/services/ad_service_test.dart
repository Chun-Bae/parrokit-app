// 광고 서비스: 광고가 없을 때 부르는 쪽을 기다리게 두지 않는지(정리 잡 반복 243).
//
// 테스트는 macOS에서 돈다. 광고 단위 ID는 안드로이드·iOS에서만 고르므로 여기서는
// 늘 비어 있다 — 곧 '준비된 광고가 없는' 길만 지난다. 광고 SDK를 부르지 않는다.
//
// - 보상형: 준비된 광고가 없으면 `onRewarded(null)`을 **곧바로 한 번** 부른다
//   (버튼이 돌기만 하지 않게). ID가 비면 '불러오지 못함'으로 둔다
// - 전면: 준비된 광고가 없으면 `onClosed`를 곧바로 한 번 부른다(쇼츠가 영상을 다시 튼다)
// - 디버그 빌드에서는 보상 서버를 미리 깨우지 않는다(샘플 광고 단위라 콜백이 안 온다)
// - 광고 한 번에 주는 패롯이 서버(`functions/src/adReward.ts`)와 같다
//
// 실행: flutter test test/core/infrastructure/services/ad_service_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';

void main() {
  test('하나뿐이다', () {
    expect(identical(AdService(), AdService()), isTrue);
  });

  group('보상형', () {
    test('준비된 광고가 없으면 곧바로 null로 한 번 알린다', () {
      final calls = <int?>[];
      AdService().showRewardedAd(onRewarded: calls.add);
      expect(calls, [null]);
    });

    test('광고 단위 ID가 비면 준비 안 됨, 불러오지 못함', () {
      final ads = AdService();
      ads.loadRewardedAd();
      expect(ads.isRewardedAdReadyListenable.value, isFalse);
      expect(ads.isRewardedAdFailedListenable.value, isTrue);
    });
  });

  test('전면: 준비된 광고가 없으면 곧바로 닫힘을 한 번 알린다', () {
    var closed = 0;
    // 못 띄웠다고 돌려준다. 쇼츠가 2분 쉬기를 시작하지 않는다(점검 220번).
    expect(AdService().showInterstitialAd(onClosed: () => closed++), isFalse);
    expect(closed, 1);
    // 닫힘을 받지 않는 쪽도 넘어지지 않는다.
    AdService().showInterstitialAd();
  });

  test('디버그 빌드에서는 서버가 아니라 앱이 주고, 보상 서버를 깨우지 않는다', () async {
    expect(AdService.serverCreditsReward, isFalse);
    var requests = 0;
    await http.runWithClient(
      AdService.warmUpRewardServer,
      () => MockClient((_) async {
        requests++;
        return http.Response('', 204);
      }),
    );
    expect(requests, 0);
  });

  test('광고 한 번에 주는 패롯이 서버와 같다', () {
    final server = File('functions/src/adReward.ts').readAsStringSync();
    final match =
        RegExp(r'export const AD_REWARD_PARROTS = (\d+);').firstMatch(server);
    expect(match, isNotNull, reason: '서버 상수 이름이 바뀌었다');
    expect(AdService.rewardCoins, int.parse(match!.group(1)!));
  });

  // 광고 서버 확인(SSV)에 싣는 것(정리 잡 반복 416). 돈이 들어오는 길이다.
  group('서버 확인에 싣는 것', () {
    test('로그인하지 않았으면 싣지 않는다', () {
      expect(AdService.rewardVerificationOptions(null), isNull);
      expect(AdService.rewardVerificationOptions(null, serverCredits: true),
          isNull);
    });

    test('서버가 지급할 때는 지급 표를, 아니면 확인 표를 싣는다', () {
      final credit =
          AdService.rewardVerificationOptions('uid-1', serverCredits: true)!;
      expect(credit.userId, 'uid-1');
      expect(credit.customData, AdService.serverCreditTag);

      final verify =
          AdService.rewardVerificationOptions('uid-1', serverCredits: false)!;
      expect(verify.userId, 'uid-1');
      expect(verify.customData, AdService.verifyOnlyTag);
    });

    test('기본은 지금 빌드의 지급 방식을 따른다', () {
      expect(
          AdService.rewardVerificationOptions('uid-1')!.customData,
          AdService.serverCreditsReward
              ? AdService.serverCreditTag
              : AdService.verifyOnlyTag);
    });

    test('지급 표가 서버와 같다', () {
      // 다르면 서버가 지급하지 않는다. 앱도 지급하지 않으므로 패롯이 안 들어온다.
      final server = File('functions/src/adReward.ts').readAsStringSync();
      final match = RegExp(r'export const SERVER_CREDIT_TAG = "([^"]+)";')
          .firstMatch(server);
      expect(match, isNotNull, reason: '서버 상수 이름이 바뀌었다');
      expect(AdService.serverCreditTag, match!.group(1));
      expect(server, contains('reward.customData !== SERVER_CREDIT_TAG'));
      expect(AdService.verifyOnlyTag, isNot(AdService.serverCreditTag));
    });

    test('보상형 광고가 이 함수로 싣는다', () {
      final code = File('lib/core/infrastructure/services/ad_service.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect('ServerSideVerificationOptions('.allMatches(code), hasLength(1),
          reason: '옵션을 만드는 곳이 하나다');
      expect(code, contains('AdService.rewardVerificationOptions('));
      expect(code, isNot(contains("'credit-v1' :")));
    });
  });
}
