import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/settings/more/presentation/sections/ad_reward_button.dart';

void main() {
  AdRewardButtonState state(
          {bool cooldown = false, bool ready = false, bool failed = false}) =>
      adRewardButtonState(cooldown: cooldown, ready: ready, failed: failed);

  test('불러오기에 실패하면 계속 도는 대신 다시 불러오기가 된다', () {
    expect(state(failed: true), AdRewardButtonState.failed);
    expect(adRewardButtonLabel(AdRewardButtonState.failed, coins: 3),
        '광고 다시 불러오기');
  });

  test('쿨다운이 가장 먼저, 그다음 준비됨, 실패, 준비 중 순이다', () {
    expect(state(cooldown: true, ready: true), AdRewardButtonState.cooldown);
    expect(state(ready: true, failed: true), AdRewardButtonState.ready);
    expect(state(), AdRewardButtonState.loading);
  });

  test('준비된 버튼은 무엇을 받는지 말한다', () {
    expect(adRewardButtonLabel(AdRewardButtonState.ready, coins: 3),
        '광고 보고 패롯 +3');
    expect(
        adRewardButtonLabel(AdRewardButtonState.cooldown,
            coins: 3, cooldownText: '2분 59초 후 가능'),
        '2분 59초 후 가능');
  });

  // 지갑 카드의 좁은 칸에선 두 줄로 나눈다. 한글은 글자마다 줄이 바뀌어 '패/롯'처럼
  // 끊기므로 가운데 가까운 띄어쓰기에서 직접 나눈다(안드로이드 점검 12-20).
  test('두 줄로 나눌 땐 가운데 가까운 띄어쓰기에서 나눈다', () {
    expect(splitLabelInTwo('광고 보고 패롯 +3'), '광고 보고\n패롯 +3');
    expect(splitLabelInTwo('광고 다시 불러오기'), '광고 다시\n불러오기');
    expect(splitLabelInTwo('광고 준비 중'), '광고\n준비 중');
    expect(splitLabelInTwo('2:59'), '2:59');
  });
}
