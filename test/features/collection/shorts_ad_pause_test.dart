// 쇼츠에서 전면 광고가 뜨는 동안 영상은 멈춰 있어야 한다(5차 372).
//
// 전에는 showInterstitialAd() 바로 다음 줄에서 멈춤을 풀었다. 광고는 그제야
// 올라오니 광고를 보는 내내 뒤에서 영상 소리가 났다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('광고가 닫힌 뒤에 다시 튼다', () {
    final code = _read(
        'lib/features/collection/clip/shorts/presentation/shorts_screen.dart');
    expect(code, contains('showInterstitialAd(onClosed:'));
    // 광고를 띄우자마자 푸는 줄이 남아 있으면 안 된다.
    expect(
        code.contains('showInterstitialAd();\n      ad.recordAdShown();'),
        isFalse);
    // 못 띄웠으면 2분 쉬기를 시작하지 않는다(안드로이드 점검 220번).
    expect(code, contains('if (shown) ad.recordAdShown();'));
  });

  test('AdService는 닫힘을 알려 준다', () {
    final code = _read('lib/core/infrastructure/services/ad_service.dart');
    expect(code, contains('bool showInterstitialAd({VoidCallback? onClosed})'));
    // 준비된 광고가 없어 그냥 지나갈 때도 알려야 멈춤이 풀린다.
    expect(code, contains('''    if (ad == null) {
      load();
      onClosed?.call();
      return false;
    }'''));
    // 닫힘·실패 둘 다에서 알린다. 한 번만 알리는 것은 ad_service_closing_test가
    // 실제로 돌려 본다.
    final show = code.substring(code.indexOf('bool show({VoidCallback? onClosed})'),
        code.indexOf('class _RewardedAdController'));
    expect('        closed();'.allMatches(show).length, 2);
    expect(show, contains('onClosed?.call();\n      load();'));
  });
}
