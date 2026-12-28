import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:parrokit/core/shared/widgets/reward_celebration.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 광고 버튼의 상태. 화면 글자와 누를 수 있는지는 [adRewardButtonLabel]이 정한다.
enum AdRewardButtonState { cooldown, loading, failed, ready }

AdRewardButtonState adRewardButtonState(
    {required bool cooldown, required bool ready, required bool failed}) {
  if (cooldown) return AdRewardButtonState.cooldown;
  if (ready) return AdRewardButtonState.ready;
  if (failed) return AdRewardButtonState.failed;
  return AdRewardButtonState.loading;
}

/// 버튼 글자. 예전 '광고 보고 +3'은 무엇이 3개인지 몰라 '패롯'을 넣었다(5차).
String adRewardButtonLabel(AdRewardButtonState state,
    {required int coins, String cooldownText = ''}) {
  return switch (state) {
    AdRewardButtonState.cooldown => cooldownText,
    AdRewardButtonState.loading => '광고 준비 중',
    AdRewardButtonState.failed => '광고 다시 불러오기',
    AdRewardButtonState.ready => '광고 보고 패롯 +$coins',
  };
}

/// 글을 가운데 가까운 띄어쓰기에서 두 줄로 나눈다('광고 보고\n패롯 +3').
/// 띄어쓰기가 없으면 그대로 둔다. 한글은 글자마다 줄이 바뀔 수 있어 '패/롯'처럼
/// 낱말 가운데가 끊기므로, 줄을 바꿀 자리를 직접 정한다.
String splitLabelInTwo(String label) {
  var best = -1;
  for (var i = 0; i < label.length; i++) {
    if (label[i] != ' ') continue;
    final gap = ((label.length - 1 - i) - i).abs();
    if (best < 0 || gap < ((label.length - 1 - best) - best).abs()) best = i;
  }
  if (best < 0) return label;
  return '${label.substring(0, best)}\n${label.substring(best + 1)}';
}

/// 광고 보고 패롯 받기 버튼. 지갑 카드 안에 들어간다.
///
/// 광고 로드·시청·보상·쿨다운을 스스로 처리한다.
class AdRewardButton extends StatefulWidget {
  const AdRewardButton({
    super.key,
    required this.style,
    this.twoLines = false,
    this.say = showToast,
  });

  /// 지갑 카드의 다른 버튼과 모양을 맞추려고 밖에서 받는다.
  final ButtonStyle style;

  /// 좁은 칸(지갑 카드의 세 단추)에서는 글을 두 줄로 나눈다. 한 줄로 줄이면
  /// 360dp 폭 안드로이드에서 글자가 4dp쯤까지 작아져 못 읽었다(점검 4번, 12-20).
  final bool twoLines;

  /// 못 틀었거나 늦을 때 말하는 길. 아래에서 올라온 창 안에 둘 때는 창에 적는
  /// 것을 넘긴다 - 알림은 창 뒤에 깔려 안 보인다(12-29).
  final void Function(String message) say;

  @override
  State<AdRewardButton> createState() => _AdRewardButtonState();
}

class _AdRewardButtonState extends State<AdRewardButton> {
  static const _cooldown = Duration(minutes: 3);
  static const _prefKey = 'ad_reward_last_time';

  Duration? _remaining;
  StreamSubscription<int>? _timerSub;

  @override
  void initState() {
    super.initState();
    AdService().loadRewardedAd();
    _initCooldown();
  }

  @override
  void dispose() {
    _timerSub?.cancel();
    super.dispose();
  }

  Future<void> _initCooldown() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final lastMs = prefs.getInt(_prefKey);
    if (lastMs == null) return;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastMs;
    final remainingMs = _cooldown.inMilliseconds - elapsed;
    // 폰 시계를 뒤로 돌리면 지난 시간이 음수다. 기다림이 하루로 늘지 않게 한다.
    if (elapsed >= 0 && remainingMs > 0) {
      _startTimer(Duration(milliseconds: remainingMs));
    }
  }

  void _startTimer(Duration initial) {
    _timerSub?.cancel();
    setState(() => _remaining = initial);
    _timerSub =
        Stream.periodic(const Duration(seconds: 1), (i) => i).listen((_) {
      if (!mounted) return;
      final next = _remaining! - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        setState(() => _remaining = null);
        _timerSub?.cancel();
      } else {
        setState(() => _remaining = next);
      }
    });
  }

  bool _starting = false;

  Future<void> _onWatchAd() async {
    // 망을 보는 동안 두 번 눌러 광고가 겹쳐 뜨지 않게 한다.
    if (_starting) return;
    _starting = true;
    try {
      if (!await canShowRewardedAd(toast: widget.say)) return;
    } finally {
      _starting = false;
    }
    if (!mounted) return;

    // 광고는 전체 화면으로 30초쯤 돈다. 그 사이에 이 섹션이 사라질 수 있으니
    // Provider는 미리 잡아 둔다.
    final userProvider = context.read<UserProvider>();
    final say = widget.say;

    // 광고를 트는 동안 보상 서버를 미리 깨운다(5차, 사용자 요청). 30초면
    // 넉넉하다. 기다리지 않는다 - 못 깨워도 광고는 그대로 튼다.
    unawaited(AdService.warmUpRewardServer());

    AdService().showRewardedAd(
      onRewarded: (coins) async {
        if (coins == null) {
          say('광고가 아직 준비 중이에요. 잠시 뒤 다시 시도해 주세요.');
          return;
        }

        // 보상 지급에 `if (!mounted) return;`이 걸려 있었다. 사용자가 광고를
        // 끝까지 봤는데 그 사이 화면을 떠났으면 코인을 못 받았다. 지급과
        // 쿨다운 기록은 화면 수명과 상관없이 한다.
        if (AdService.serverCreditsReward) {
          // 서버가 AdMob 확인을 받고 지급한다. 잔액은 사용자 문서 구독으로
          // 따라온다.
          //
          // 568에서는 '아직 안 들어온 것을 축하하지 않는다'며 글 한 줄로
          // 바꿨다. 그 바람에 출시 빌드에서 덮개가 통째로 사라졌다 - 덮개는
          // 사용자가 원해서 넣은 것이다(5차 568).
          //
          // 없애는 대신 **기다리는 것을 보여 준다**(5차, 사용자 요청).
          // 광고가 닫히자마자 '받는 중' 덮개를 띄우고, 잔액이 실제로 오르면
          // 같은 자리에서 '짜잔'으로 바꾼다. 토스트 한 줄은 광고가 닫히는
          // 어수선한 순간에 묻혔고, 받은 건지 만 건지도 알 수 없었다.
          final arrived = mounted
              ? await showRewardPending<bool>(
                  context,
                  until: waitForCoinsToRise(userProvider),
                  icon: const CurrencyIcon(Currency.parrot, size: 56),
                  text: '패롯 +$coins',
                )
              : await waitForCoinsToRise(userProvider);
          if (!arrived) {
            // 못 기다렸다. 지급 자체는 서버에서 그대로 간다. 거짓으로
            // 축하하느니 늦게 말한다.
            say('패롯 $coins개를 곧 받아요!');
          } else if (mounted) {
            await showRewardCelebration(
              context,
              amount: coins,
              currency: Currency.parrot,
            );
          } else {
            showToast('패롯 $coins개를 받았어요!');
          }
        } else {
          try {
            await userProvider.addCoins(coins);
          } catch (e) {
            AppLogger.e('[AdReward] 광고 보상 지급 실패 coins=$coins', error: e);
            say('광고 보상 지급에 실패했어요. 잠시 뒤 다시 시도해 주세요.');
            return;
          }
          // 단어 복습을 마쳤을 때와 같은 덮개로 띄운다(5차 568, 사용자 요청).
          // 토스트 한 줄은 광고가 닫히는 어수선한 순간에 묻혔다.
          if (mounted) {
            await showRewardCelebration(
              context,
              amount: coins,
              currency: Currency.parrot,
            );
          } else {
            showToast('패롯 $coins개를 받았어요!');
          }
        }

        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_prefKey, DateTime.now().millisecondsSinceEpoch);

        // 타이머는 화면이 살아 있을 때만 의미가 있다.
        if (mounted) _startTimer(_cooldown);
      },
    );
  }

  String _formatRemaining(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    if (minutes > 0) {
      return '$minutes분 ${seconds.toString().padLeft(2, '0')}초 후 가능';
    }
    return '$seconds초 후 가능';
  }

  @override
  Widget build(BuildContext context) {
    final isCooldown = _remaining != null;

    final ads = AdService();
    return ListenableBuilder(
      listenable: Listenable.merge([
        ads.isRewardedAdReadyListenable,
        ads.isRewardedAdFailedListenable,
      ]),
      builder: (context, _) {
        final state = adRewardButtonState(
          cooldown: isCooldown,
          ready: ads.isRewardedAdReadyListenable.value,
          failed: ads.isRewardedAdFailedListenable.value,
        );
        final text = adRewardButtonLabel(state,
            coins: AdService.rewardCoins,
            cooldownText: isCooldown ? _formatRemaining(_remaining!) : '');
        return FilledButton.icon(
          style: widget.style,
          onPressed: switch (state) {
            AdRewardButtonState.ready => _onWatchAd,
            AdRewardButtonState.failed => ads.loadRewardedAd,
            _ => null,
          },
          icon: switch (state) {
            AdRewardButtonState.cooldown =>
              const Icon(Icons.timer_outlined, size: 18),
            AdRewardButtonState.loading => const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            AdRewardButtonState.failed =>
              const Icon(Icons.refresh_rounded, size: 18),
            AdRewardButtonState.ready =>
              const Icon(Icons.play_circle_outline_rounded, size: 18),
          },
          // 큰 글자 설정에서 '광고 보고 …'로 잘려 받을 패롯 수가 안 보였다(5차).
          // 한 줄을 지키며 칸에 맞게 줄인다.
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.twoLines ? splitLabelInTwo(text) : text,
              maxLines: widget.twoLines ? 2 : 1,
              textAlign: TextAlign.center,
              style: widget.twoLines ? const TextStyle(height: 1.2) : null,
            ),
          ),
        );
      },
    );
  }
}

/// 망이 끊겼을 때 광고 단추를 누르면 보일 말.
const adRewardOfflineText = '인터넷 연결을 확인하고 다시 시도해 주세요.';

/// 보상 광고를 틀어도 되는지. 망이 없으면 [adRewardOfflineText]를 띄우고 거짓.
///
/// 미리 받아 둔 광고는 망이 끊겨도 끝까지 돈다. 그런데 광고 SDK가 보상 핑을
/// 못 보내 서버 확인(AdMob SSV)이 오지 않아, 다 보고도 패롯은 안 들어오고
/// 3분 대기만 걸렸다(안드로이드 점검 88번, 12-21 — 망을 되살리고 2분을 기다려도
/// 그대로). 광고를 틀기 전에 망부터 본다.
Future<bool> canShowRewardedAd({
  Future<bool> Function() online = hasInternet,
  void Function(String) toast = showToast,
}) async {
  if (await online()) return true;
  toast(adRewardOfflineText);
  return false;
}

/// 서버가 넣어 준 패롯이 잔액에 닿을 때까지 기다린다.
///
/// 사용자 문서 구독(watchUserById)이 올려 주므로 그 알림을 듣는다.
/// 받을 만큼 다 오르기를 기다리지 않고 **오르기만 하면** 참이다 -
/// 그 사이 다른 보상이 함께 들어와 더 오를 수 있고, 적게 올랐다고
/// 덮개를 안 띄우면 받은 것을 안 받은 것처럼 보인다.
///
/// 화면을 떠나도 계속 듣는다. 덮개를 띄울지는 부르는 쪽이 mounted로 가른다.
///
/// 이 길은 출시 빌드에서만 돈다(`AdService.serverCreditsReward`). 그래서 화면
/// 안에 두면 테스트가 닿지 않았다. 동작은 그대로 두고 밖으로 꺼냈다(정리 잡
/// 반복 774). 쓰지 않던 받을 수 인자는 뺐다.
@visibleForTesting
Future<bool> waitForCoinsToRise(UserProvider provider,
    {Duration timeout = const Duration(seconds: 20)}) async {
  final before = provider.coins;
  if (provider.coins > before) return true;
  final done = Completer<bool>();
  void check() {
    if (!done.isCompleted && provider.coins > before) done.complete(true);
  }

  provider.addListener(check);
  // 찬 함수가 깨고 AdMob 콜백까지 오는 데 걸리는 시간이다. 넘기면
  // 기다리기를 그만두되, 지급 자체는 서버에서 그대로 진행된다.
  final timer = Timer(timeout, () {
    if (!done.isCompleted) done.complete(false);
  });
  try {
    return await done.future;
  } finally {
    timer.cancel();
    provider.removeListener(check);
  }
}
