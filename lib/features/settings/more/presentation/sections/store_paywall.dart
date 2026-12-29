// 가게 화면(RevenueCat Paywall)을 여는 한 가지 길(5차 464).
//
// 어느 화면을 띄울지 꼭 짚어 준다. 인자 없이 presentPaywall()을 부르면
// 지금 기본 offering의 화면이 뜨는데, 이 프로젝트의 기본은 광고 제거다.
// 그래서 구독을 눌렀더니 '평생 광고 제거'가 떴다(5차 461).
//
// 광고 제거와 패롯 충전이 같은 흐름을 두 벌로 적지 않도록 여기 모은다.

import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/wait_or_give_up.dart';

/// RevenueCat 대시보드의 offering 이름들. 거기와 같아야 한다.
const String adsRemovalOfferingId = 'parrokit_ads_removed';
const String parrotStoreOfferingId = 'parrokit_coins';

/// 띄우지 못했을 때 할 말.
const String adsRemovalNotReadyToast = '지금은 광고 제거를 살 수 없어요. 잠시 뒤 다시 해 주세요.';
const String parrotStoreNotReadyToast = '지금은 패롯을 충전할 수 없어요. 잠시 뒤 다시 해 주세요.';

/// 가게 화면을 못 띄운 까닭을 말한다. 인터넷이 끊겼으면 [message] 대신 그렇게
/// 말한다. 전에는 지하철에서 '충전'을 누르면 '지금은 패롯을 충전할 수 없어요',
/// '구독'을 누르면 '아직 구독 상품이 없어요'라고 했다(손님 눈 목록 28 '포2').
///
/// [say]는 말하는 길이다. 아래에서 올라온 창 안에서 열 때는 창에 적는 것을
/// 넘긴다 - 알림은 창 뒤에 깔려 안 보인다(12-29).
Future<void> toastStoreFailure(
  String message, {
  void Function(String message) say = showToast,
}) async =>
    say(await hasInternet() ? message : offlineMessage);

/// 가게 화면을 여는 중인지. 두 번 눌러도 하나만 뜬다.
bool _opening = false;

/// [offeringId]에 붙은 가게 화면을 띄우고 어떻게 닫혔는지 돌려준다. 못 띄웠으면
/// [PaywallResult.notPresented]다. 스토어를 읽지 못하면 던진다.
///
/// 상품을 읽어 오는 데 길면 15초가 걸린다. 전에는 그동안 아무 표시가 없어 안
/// 눌린 줄 알고 또 눌렀고, 둘째 것까지 열렸다. 이제 빙글이를 보이고, 누르면
/// 그만둔다(12-29).
Future<PaywallResult> presentOffering(
    BuildContext context, String offeringId) async {
  if (_opening) return PaywallResult.cancelled;
  _opening = true;
  try {
    final offerings = await waitOrGiveUp(
        context, Purchases.getOfferings().timeout(shortCallTimeout));
    if (offerings == null) return PaywallResult.cancelled;
    final offering = offerings.all[offeringId];
    // 없다고 인자 없이 띄우면 기본 offering(광고 제거)의 화면이 뜬다.
    if (offering == null) return PaywallResult.notPresented;
    return await RevenueCatUI.presentPaywall(offering: offering);
  } finally {
    _opening = false;
  }
}

/// [offeringId]에 붙은 화면을 띄운다. 그 offering이 없으면 엉뚱한 화면을
/// 띄우지 않고 까닭을 말한다.
Future<void> showOfferingPaywall(
  BuildContext context, {
  required String offeringId,
  required String notReadyToast,
  void Function(String message) say = showToast,
}) async {
  PaywallResult result;
  try {
    result = await presentOffering(context, offeringId);
  } catch (_) {
    result = PaywallResult.notPresented;
  }
  if (result != PaywallResult.notPresented) return;
  await toastStoreFailure(notReadyToast, say: say);
}

/// 광고 제거 화면.
Future<void> showAdsRemovalPaywall(BuildContext context) => showOfferingPaywall(
      context,
      offeringId: adsRemovalOfferingId,
      notReadyToast: adsRemovalNotReadyToast,
    );

/// 패롯 충전 화면.
Future<void> showParrotStorePaywall(
  BuildContext context, {
  void Function(String message) say = showToast,
}) =>
    showOfferingPaywall(
      context,
      offeringId: parrotStoreOfferingId,
      notReadyToast: parrotStoreNotReadyToast,
      say: say,
    );
