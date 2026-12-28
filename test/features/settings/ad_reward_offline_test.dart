// 망이 끊긴 채 보상 광고(안드로이드 점검 88번, 12-21).
//
// 미리 받아 둔 광고는 망이 없어도 끝까지 돈다. 광고 SDK가 보상 핑을 못 보내
// 서버 확인(AdMob SSV)이 오지 않아, 다 보고도 패롯은 안 들어오고 3분 대기만
// 걸렸다. 광고를 틀기 전에 망부터 보는지 묶는다.
//
// 실행: flutter test test/features/settings/ad_reward_offline_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/settings/more/presentation/sections/ad_reward_button.dart';

void main() {
  test('망이 없으면 광고를 틀지 않고 연결을 확인하라고 알린다', () async {
    final toasts = <String>[];
    final ok = await canShowRewardedAd(
      online: () async => false,
      toast: toasts.add,
    );
    expect(ok, isFalse);
    expect(toasts, [adRewardOfflineText]);
  });

  test('망이 있으면 말없이 틀어도 된다', () async {
    final toasts = <String>[];
    final ok = await canShowRewardedAd(
      online: () async => true,
      toast: toasts.add,
    );
    expect(ok, isTrue);
    expect(toasts, isEmpty);
  });

  test('단추는 광고를 틀기 전에 망을 본다', () {
    final src = File(
            'lib/features/settings/more/presentation/sections/ad_reward_button.dart')
        .readAsStringSync();
    final check = src.indexOf('await canShowRewardedAd(toast: widget.say)');
    final show = src.indexOf('AdService().showRewardedAd(');
    expect(check, greaterThan(0));
    expect(show, greaterThan(check));
  });
}
