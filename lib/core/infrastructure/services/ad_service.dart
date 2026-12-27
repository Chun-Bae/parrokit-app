import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        defaultTargetPlatform,
        kReleaseMode,
        ValueNotifier,
        ValueListenable,
        VoidCallback,
        visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:parrokit/core/shared/utils/app_logger.dart';

/// 환경에 따라 광고 ID를 반환한다.
///
/// .env에 키가 없으면 빈 문자열이 되고, load()가 조용히 돌아간다. 그러면
/// 광고가 아예 안 나오는데 오류도 안 뜬다. 배포 빌드에서 키 하나가 빠지면
/// 광고 수익이 0인 채로 아무도 모른다. 그래서 비면 기록을 남긴다.
///
/// [release]·[android]·[ios]·[env]는 테스트가 갈림을 다 보게 받는다(안드로이드
/// 점검 76번). 출시판 안드로이드가 테스트 광고 ID를 쓰면 수익이 0이다.
@visibleForTesting
String resolveAdUnitId({
  required String androidProd,
  required String iosProd,
  required String androidTest,
  required String iosTest,
  bool? release,
  bool? android,
  bool? ios,
  Map<String, String>? env,
}) {
  final isRelease = release ?? kReleaseMode;
  final isAndroid = android ?? Platform.isAndroid;
  final isIos = ios ?? Platform.isIOS;
  final String key;
  if (isRelease) {
    if (isAndroid) {
      key = androidProd;
    } else if (isIos) {
      key = iosProd;
    } else {
      return '';
    }
  } else {
    if (isAndroid) {
      key = androidTest;
    } else if (isIos) {
      key = iosTest;
    } else {
      return '';
    }
  }

  final id = (env ?? dotenv.env)[key] ?? '';
  if (id.isEmpty) {
    AppLogger.e('[Ads] 광고 ID가 비어 있다. .env에 $key 가 없다.');
  }
  return id;
}

/// 광고 서비스
class AdService {
  AdService._internal();
  static final AdService _instance = AdService._internal();
  factory AdService() => _instance;

  /// 광고 1회당 지급 패롯. 서버(functions/src/adReward.ts)의 AD_REWARD_PARROTS와 같다.
  static const int rewardCoins = 3;

  /// 광고 보상을 서버가 지급하는지.
  ///
  /// false: 광고에 uid와 "verify-only"를 실어 보내 서버가 AdMob 서명만
  /// 확인하고 기록한다. 지급은 앱이 한다.
  /// true(지금): "credit-v1"을 보내고 앱은 지급하지 않는다. 서버가 AdMob
  /// 확인을 받고 지급한다. 잔액은 사용자 문서 구독으로 따라온다.
  ///
  /// 켜기 전에 2단계("verify-only")로 콜백이 실제 기기에서 통과하는 것을
  /// 봤다(5차 568). 그 전에는 AdMob이 user_id를 인코딩 전 글자로 서명해
  /// 네이버 계정(uid가 `naver:<id>`)만 서명이 깨졌다. 자세한 것은
  /// functions/src/adReward.ts 머리말과 admob-ssv 스킬에 있다.
  ///
  /// 릴리스에서만 켠다. 디버그 빌드는 Google 샘플 광고 단위를 쓰는데 그쪽은
  /// 우리 콜백 URL이 꽂혀 있지 않아 SSV 콜백이 아예 안 온다 - 켜 두면
  /// 시뮬레이터에서 광고를 봐도 패롯이 영영 안 들어온다.
  static const bool serverCreditsReward = kReleaseMode;

  /// 서버가 지급할 때 싣는 표. **서버의 `SERVER_CREDIT_TAG`와 같아야 한다**
  /// (`functions/src/adReward.ts`) - 다르면 서버가 지급하지 않고, 앱도 지급하지
  /// 않으므로([serverCreditsReward]) 광고를 보고도 패롯이 안 들어온다.
  static const String serverCreditTag = 'credit-v1';

  /// 서버가 서명만 확인하고 지급하지 않을 때 싣는 표.
  static const String verifyOnlyTag = 'verify-only';

  /// 서버 측 확인(SSV) 콜백에 실을 것. 로그인하지 않았으면([uid]가 null)
  /// 싣지 않는다 - 서버는 user_id 없는 콜백에 지급하지 않는다(정리 잡 반복
  /// 416에서 보상형 광고 `show` 안에서 뺐다. 동작은 같다).
  static ServerSideVerificationOptions? rewardVerificationOptions(
    String? uid, {
    bool serverCredits = serverCreditsReward,
  }) =>
      uid == null
          ? null
          : ServerSideVerificationOptions(
              userId: uid,
              customData: serverCredits ? serverCreditTag : verifyOnlyTag,
            );

  /// 보상 콜백 함수의 주소(비밀 아님). AdMob 콘솔에 꽂아 둔 것과 같다.
  ///
  /// Cloud Run 직접 주소를 쓴다. 앞단을 한 겹 덜 지나야 쿼리 문자열을
  /// 다시 인코딩할 놈이 하나 줄어든다(admob-ssv 스킬).
  static const String _rewardCallbackUrl =
      'https://admobrewardcallback-my7jjzrohq-uc.a.run.app';

  /// 광고를 틀기 직전에 보상 함수를 미리 깨운다(5차, 사용자 요청).
  ///
  /// 광고는 30초쯤 돈다. 그 사이에 서버가 떠 있으면, 광고가 끝나고 AdMob이
  /// 콜백을 칠 때 기다릴 일이 없다. 전에는 광고가 끝난 **뒤에야** 컨테이너가
  /// 깨기 시작해서 패롯이 20초쯤 늦게 들어왔다(로그에서 잰 값 20.0초).
  ///
  /// `warmup=1`은 서버가 아무것도 하지 않고 204만 돌려주는 길이다. 실패해도
  /// 그냥 넘어간다 - 못 깨웠으면 예전처럼 조금 더 기다릴 뿐이다.
  static Future<void> warmUpRewardServer() async {
    if (!serverCreditsReward) return;
    try {
      await http
          .get(Uri.parse('$_rewardCallbackUrl?warmup=1'))
          .timeout(const Duration(seconds: 25));
    } catch (e) {
      AppLogger.d('[Ad] 보상 서버 미리 깨우기 실패(넘어간다): $e');
    }
  }

  /// 테스트는 macOS에서 돌아 광고 단위 ID가 늘 빈다. 불러오는 길을 보려면 넣는다.
  @visibleForTesting
  static String? adUnitIdForTest;

  /// 로그인한 사람. 테스트에는 Firebase가 없어 바꿔 끼운다.
  @visibleForTesting
  static String? Function() currentUid =
      () => FirebaseAuth.instance.currentUser?.uid;

  static Future<void>? _prepared;

  /// 광고 SDK를 한 번 준비한다. 첫 광고를 부르기 바로 전에 부른다.
  ///
  /// 앱을 켤 때 하지 않는다. SDK는 화면 줄기에서 WebView를 띄워서, 광고를 볼 일이
  /// 없는 사람까지 켠 직후에 멈칫했다(안드로이드 점검 215번).
  ///
  /// SDK가 다 켜지기를 기다리지는 않는다. 중개(mediation)가 없어 첫 요청 때 알아서
  /// 마저 켠다. 테스트 기기 등록은 첫 요청보다 먼저여야 한다 - 개발 기기에 진짜
  /// 광고가 나오면 안 된다.
  static Future<void> _prepare() => _prepared ??= () async {
        try {
          await MobileAds.instance.updateRequestConfiguration(
            RequestConfiguration(testDeviceIds: const [
              '49CD5924-A2F7-4DD9-9FD2-5545ACD55D6B',
              '9DBB0D7B-2CDF-440E-A886-134E853705BB',
              'B298412BB206519738CFD5AEFB066264',
            ]),
          );
          unawaited(MobileAds.instance.initialize());
        } catch (e) {
          AppLogger.e('[Ads] SDK 준비 실패', error: e);
        }
      }();

  final _InterstitialAdController _interstitial = _InterstitialAdController();
  final _RewardedAdController _rewarded = _RewardedAdController();

  /// 전면 광고를 미리 로드한다.
  void loadInterstitialAd() => _interstitial.load();

  /// 전면 광고를 보여준다.
  /// 전면 광고를 보여 준다. [onClosed]는 광고가 닫히거나, 띄우지 못했거나,
  /// 준비된 광고가 없어 그냥 지나갈 때 불린다(5차 372).
  /// 준비된 광고가 있어 띄웠으면 true.
  bool showInterstitialAd({VoidCallback? onClosed}) =>
      _interstitial.show(onClosed: onClosed);

  /// 보상형 광고를 미리 로드한다.
  void loadRewardedAd() => _rewarded.load();

  /// 보상형 광고를 보여준다.
  void showRewardedAd({required void Function(int? coins) onRewarded}) =>
      _rewarded.show(onRewarded: onRewarded);

  /// 받아 둔 광고를 버리고 새로 받는다. 앱을 한참 떠났다 돌아왔을 때 부른다.
  ///
  /// AdMob 광고는 받은 지 한 시간이 지나면 안 뜬다. 앱을 끄지 않고 쓰는 사람은
  /// 다음 날 '광고 보고 패롯'을 누를 때마다 '아직 준비 중이에요'만 봤다(손님 눈
  /// 목록 39 '바3', 12-26). 받아 둔 것이 없으면 부르지 않는다.
  void renewLoadedAds() {
    _interstitial.renew();
    _rewarded.renew();
  }

  /// 보상형 광고가 시청 가능한 상태인지 여부. 준비 중일 때 로딩 UI를 보여줄 때 구독한다.
  ValueListenable<bool> get isRewardedAdReadyListenable =>
      _rewarded.readyNotifier;

  /// 보상형 광고를 불러오지 못했는지. 예전엔 실패해도 다시 부르지 않아 버튼이
  /// '광고 준비 중'으로 계속 돌았다(5차). 실패하면 버튼이 '다시 불러오기'가 된다.
  ValueListenable<bool> get isRewardedAdFailedListenable =>
      _rewarded.failedNotifier;
}

/// 전체 화면 광고가 사라졌음을 **한 번** 알린다.
///
/// 안드로이드에서 광고가 떠 있을 때 알림을 눌러 앱으로 돌아오면, 시스템이 광고
/// 화면을 그냥 걷어 내고 SDK는 닫혔다고 알리지 않는다. 그러면 쇼츠 영상이 멈춘
/// 채로 남았다(안드로이드 점검 217번). 광고는 다른 화면이라 앱 화면이 다시 앞에
/// 왔으면 광고는 이미 없다. 아이폰은 광고가 앱 안에 떠서 나갔다 와도 남아 있으니
/// SDK가 알릴 때만 닫는다.
///
/// 보통은 SDK도 곧 알리므로 [_grace]만큼 기다려 본다. 이렇게 닫을 때는 광고를
/// 버리지(dispose) 않는다 - 늦게 오는 보상 알림을 못 받게 된다.
class _AdClosing {
  _AdClosing(this._onClosed) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      _lifecycle = AppLifecycleListener(onResume: () {
        _waiting?.cancel();
        _waiting = Timer(_grace, call);
      });
    }
  }

  static const _grace = Duration(seconds: 1);

  final VoidCallback _onClosed;
  AppLifecycleListener? _lifecycle;
  Timer? _waiting;
  bool _done = false;

  void call() {
    if (_done) return;
    _done = true;
    _waiting?.cancel();
    _lifecycle?.dispose();
    _onClosed();
  }
}

/// 전면 광고 (Interstitial)
class _InterstitialAdController {
  InterstitialAd? _ad;
  bool _isLoading = false;

  String get _adUnitId =>
      AdService.adUnitIdForTest ??
      resolveAdUnitId(
        androidProd: 'ADMOB_INTERSTITIAL_ANDROID_PROD',
        iosProd: 'ADMOB_INTERSTITIAL_IOS_PROD',
        androidTest: 'ADMOB_INTERSTITIAL_ANDROID_TEST',
        iosTest: 'ADMOB_INTERSTITIAL_IOS_TEST',
      );

  Future<void> load() async {
    if (_isLoading || _ad != null || _adUnitId.isEmpty) return;
    _isLoading = true;
    await AdService._prepare();

    unawaited(InterstitialAd.load(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _isLoading = false;
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          _ad = null;
          AppLogger.e('[Ads][Interstitial] load failed', error: error);
        },
      ),
    ));
  }

  void renew() {
    final old = _ad;
    if (old == null) return;
    _ad = null;
    old.dispose();
    load();
  }

  /// [onClosed]는 광고가 닫힌 뒤(또는 띄우지 못했을 때) 한 번 불린다.
  ///
  /// 전에는 부르는 쪽이 show() 바로 다음 줄에서 영상을 다시 틀었다. 광고는
  /// 그제야 올라오니, 광고를 보는 내내 뒤에서 소리가 났다(5차 372).
  bool show({VoidCallback? onClosed}) {
    final ad = _ad;
    if (ad == null) {
      load();
      onClosed?.call();
      return false;
    }

    _ad = null;
    final closed = _AdClosing(() {
      onClosed?.call();
      load();
    });
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (_) {
        ad.dispose();
        closed();
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        ad.dispose();
        AppLogger.e('[Ads][Interstitial] show failed', error: error);
        closed();
      },
    );
    ad.show();
    return true;
  }
}

/// 보상형 광고 (Rewarded)
class _RewardedAdController {
  /// 광고 상태 감지용: 초기 진입시 UI 버튼을 비활성한다.
  final ValueNotifier<bool> readyNotifier = ValueNotifier(false);

  /// 마지막 불러오기가 실패했는지(광고 단위 ID가 없을 때 포함).
  final ValueNotifier<bool> failedNotifier = ValueNotifier(false);

  RewardedAd? __ad;
  RewardedAd? get _ad => __ad;
  set _ad(RewardedAd? value) {
    __ad = value;
    readyNotifier.value = value != null;
  }

  bool _isLoading = false;

  String get _adUnitId =>
      AdService.adUnitIdForTest ??
      resolveAdUnitId(
        androidProd: 'ADMOB_REWARDED_ANDROID_PROD',
        iosProd: 'ADMOB_REWARDED_IOS_PROD',
        androidTest: 'ADMOB_REWARDED_ANDROID_TEST',
        iosTest: 'ADMOB_REWARDED_IOS_TEST',
      );

  Future<void> load() async {
    if (_isLoading || _ad != null) return;
    if (_adUnitId.isEmpty) {
      failedNotifier.value = true;
      return;
    }
    _isLoading = true;
    failedNotifier.value = false;
    await AdService._prepare();

    unawaited(RewardedAd.load(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _isLoading = false;
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          _ad = null;
          failedNotifier.value = true;
          AppLogger.e('[Ads][Rewarded] load failed', error: error);
        },
      ),
    ));
  }

  void renew() {
    final old = _ad;
    if (old == null) return;
    _ad = null;
    old.dispose();
    load();
  }

  void show({required void Function(int? coins) onRewarded}) {
    if (_ad == null) {
      load();
      onRewarded(null); // 준비 안 됨
      return;
    }

    final ad = _ad!;
    _ad = null;
    final closed = _AdClosing(load);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (_) {
        ad.dispose();
        closed();
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        ad.dispose();
        AppLogger.e('[Ads][Rewarded] show failed', error: error);
        closed();
        // 받아 둔 지 오래된 광고는 안 뜬다. 눌렀는데 아무 일이 없으면 안 된다.
        onRewarded(null);
      },
    );
    // AdMob 서버 측 확인(SSV) 콜백에 누구의 광고인지 싣는다. 로그인하지 않았으면
    // 싣지 않는다(서버는 user_id 없는 콜백에 지급하지 않는다).
    final options = AdService.rewardVerificationOptions(AdService.currentUid());
    Future<void> showAd() => ad.show(
          onUserEarnedReward: (ad, reward) {
            onRewarded(AdService.rewardCoins);
          },
        );
    if (options == null) {
      showAd();
      return;
    }
    ad.setServerSideOptions(options).catchError((Object error) {
      // 못 실어도 광고는 보여준다. 확인 기록만 빠진다.
      AppLogger.e('[Ads][Rewarded] SSV 옵션 설정 실패', error: error);
    }).whenComplete(showAd);
  }
}
