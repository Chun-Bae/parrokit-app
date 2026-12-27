// lib/provider/user_provider.dart

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/core/infrastructure/repositories/user_repository.dart';
import 'package:parrokit/core/content/author_profile.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';

/// 앱 전역에서 사용하는 "현재 유저" 상태를 관리하는 Provider.
///
/// 역할:
/// - 앱 시작 시 로컬(UserPrefs)에서 유저를 복원하거나, 없으면 게스트 유저 생성
/// - 현재 유저(AppUser)와 코인 값을 UI에 노출
/// - 코인 증감, 로그아웃 등의 액션을 AuthService를 통해 위임
///
/// 현재는 외부 인증/서버 연동 없이 로컬 전용 동작만 하지만,
/// 나중에 Firebase/Auth 서버를 붙이더라도 이 클래스의 public API는
/// 최대한 그대로 유지하는 것을 목표로 합니다.
class UserProvider extends ChangeNotifier {
  final UserRepository _userRepository;

  AppUser? _currentUser;
  bool _isLoading = false;
  StreamSubscription<AppUser?>? _userSubscription;
  String? _watchedUserId;

  /// Firebase 로그인 uid 흐름(없으면 듣지 않음 — 테스트·저장소를 못 연 때).
  final Stream<String?>? _authUidChanges;
  StreamSubscription<String?>? _authSubscription;

  /// 라우터 새로고침 전용 Notifier (로그인 상태, 온보딩 상태 변경 시에만 호출)
  final ChangeNotifier routerRefreshNotifier = ChangeNotifier();

  // 라우팅 상태 캐싱용 변수
  bool _lastIsLoggedIn = false;
  bool _lastHasNickname = false;

  UserProvider(this._userRepository, {Stream<String?>? authUidChanges})
      : _authUidChanges = authUidChanges;

  /// 현재 로그인된 유저(없을 수도 있음)
  AppUser? get currentUser => _currentUser;

  /// 유저 정보를 로딩 중인지 여부
  bool get isLoading => _isLoading;

  /// "로그인된 상태"라고 볼 수 있는지 여부
  /// 게스트 유저(이메일이 없는 경우)는 false 로 처리합니다.
  bool get isLoggedIn => _currentUser?.email != null;

  /// 현재 코인 수 (유저가 없으면 0)
  int get coins => _currentUser?.coins ?? 0;

  /// 현재 차단한 유저 ID 목록
  List<String> get blockedUserIds => _currentUser?.blockedUserIds ?? const [];

  /// 읽지 않은 알림 수
  int get unreadNotificationCount => _currentUser?.unreadNotificationCount ?? 0;

  /// 앱 시작 시 혹은 필요한 시점에 호출해서
  /// - 저장된 유저를 불러오거나
  /// - 없으면 게스트 유저를 생성합니다.
  ///
  /// 이 기기에 적어 둔 유저가 있으면 그것으로 바로 끝내고, 서버 것은 뒤에서
  /// 읽는다. 첫 화면이 이것을 기다리는데, 서버를 읽느라 온라인에서 2~4초, 느린
  /// 망에서 5초를 스플래시에 머물렀다(안드로이드 점검 216번).
  Future<void> init() async {
    final cached = _userRepository.cachedCurrentUser();
    if (cached == null) {
      await _whileLoading(() async {
        _currentUser = await _userRepository.getCurrentUser();
        _startUserSubscription();
        _checkAndNotifyRouter();
      });
    } else {
      _currentUser = cached;
      _startUserSubscription();
      _checkAndNotifyRouter();
      notifyListeners();
      unawaited(_refreshAfterCachedStart(cached));
    }
    _authSubscription ??= _authUidChanges?.listen(_handleAuthUid);
  }

  /// 적어 둔 것으로 켠 뒤 서버 것을 읽어 바꾼다(기기에도 다시 적힌다).
  ///
  /// 그 사이 문서 지켜보기나 사용자가 무엇이든 바꿨으면 그쪽이 더 새것이라
  /// 그대로 둔다.
  Future<void> _refreshAfterCachedStart(AppUser cached) async {
    try {
      final user = await _userRepository.getCurrentUser();
      if (user == null || !identical(_currentUser, cached)) return;
      _currentUser = user;
      notifyListeners();
      _checkAndNotifyRouter();
    } catch (e) {
      AppLogger.w('[UserProvider] 켠 뒤 사용자 정보를 못 읽음: $e');
    }
  }

  /// Firebase가 앱 몰래 로그아웃시켰을 때(uid가 null로 바뀜) 로그인 화면으로 보낸다.
  ///
  /// 전에는 시작할 때 한 번만 currentUser를 읽어, 실행 중이나 켠 직후에 Firebase가
  /// "자격 증명이 더 이상 유효하지 않음"으로 로그아웃시켜도(다른 기기에서 탈퇴, 계정
  /// 막힘) 탭 화면이 그대로 남고 읽기가 모두 PERMISSION_DENIED였다 — 커뮤니티가 비고
  /// 더보기에 '횟수를 확인하지 못했어요'(안드로이드 점검 0번, 12-20). 앱이 스스로
  /// 로그아웃·탈퇴하는 중(읽는 중 표시가 켜짐)에는 그쪽이 정리하므로 건드리지 않는다.
  void _handleAuthUid(String? uid) {
    if (uid != null || _currentUser == null || _isLoading) return;
    AppLogger.w('[UserProvider] Firebase가 로그아웃시킴 — 로그인 화면으로 보낸다');
    unawaited(signOut());
  }

  /// 내부적으로 라우팅에 영향을 주는 상태가 바뀌었는지 확인하고 알림
  void _checkAndNotifyRouter() {
    final currentIsLoggedIn = isLoggedIn;
    final currentHasNickname = _currentUser?.displayName != null &&
        _currentUser!.displayName!.isNotEmpty;

    if (_lastIsLoggedIn != currentIsLoggedIn ||
        _lastHasNickname != currentHasNickname) {
      _lastIsLoggedIn = currentIsLoggedIn;
      _lastHasNickname = currentHasNickname;
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      routerRefreshNotifier.notifyListeners();
    }
  }

  /// 코인을 delta 만큼 증감시키고, 변경 사항을 UI에 반영합니다.
  /// - delta는 음수도 허용됩니다.
  Future<void> addCoins(int delta) async {
    if (_currentUser == null) return;

    final updated = await _userRepository.addCoins(delta);
    if (updated != null) {
      _currentUser = updated;
      notifyListeners();
      _checkAndNotifyRouter();
    }
  }

  /// 크래커를 delta 만큼 증감시키고, 변경 사항을 UI에 반영합니다(연습 보상).
  Future<void> addCrackers(int delta) async {
    if (_currentUser == null) return;

    final updated = await _userRepository.addCrackers(delta);
    if (updated != null) {
      _currentUser = updated;
      notifyListeners();
    }
  }

  /// 유저 정보를 외부(서버, 프로필 편집 화면 등)에서 갱신했을 때 호출합니다.
  Future<void> updateUser(AppUser user) async {
    await _userRepository.saveUser(user);
    _currentUser = user;
    _startUserSubscription();
    notifyListeners();
    _checkAndNotifyRouter();
  }

  /// 로그인·가입으로 들어온 [user]를 지금 사람으로 걸고, 문서 지켜보기를
  /// 켜고, 결제(RevenueCat)에 그 id로 들어간다.
  ///
  /// 화면·라우터 알림은 부르는 쪽이 한다 — 순서가 길마다 다르고(네이버·
  /// 애플은 라우터 먼저), 카카오는 라우터를 안 깨운다(결함 후보, 반복 223).
  /// 그 차이는 그대로 두고 같은 세 줄만 모았다. 여섯 길(가입·이메일·구글·
  /// 카카오·네이버·애플)이 따로 적고 있었다(정리 잡 반복 308). 한 길만 결제
  /// 로그인을 빠뜨리면 그 길로 들어온 사람의 구독이 앱에 안 보인다.
  void _adoptSignedInUser(AppUser user) {
    _currentUser = user;
    _startUserSubscription();
    unawaited(_logInPurchases(user.id));
  }

  /// RevenueCat이 켜져 있을 때만 결제 계정에 로그인한다.
  ///
  /// 키가 없어 안 켠 빌드(안드로이드 키 비움)나 켜기 전에 부르면 `no singleton`
  /// 오류가 아무도 안 받은 채 Crashlytics에 '죽음'으로 올라갔다(안드로이드 점검 185).
  /// 켜기 전에 들어온 사람은 부트스트랩 RevenueCat 단계가 켠 뒤 로그인시킨다.
  Future<void> _logInPurchases(String userId) async {
    try {
      if (!await Purchases.isConfigured) return;
      await Purchases.logIn(userId);
    } catch (e) {
      AppLogger.w('[UserProvider] Purchases.logIn 실패: $e');
    }
  }

  /// 이메일 + 비밀번호 회원가입 래핑
  Future<void> signUpWithEmail({
    required String email,
    required String password,
    String? nickname,
    bool sendEmailVerification = true,
  }) async {
    await _whileLoading(() async {
      final user = await _userRepository.signUpWithEmail(
        email: email,
        password: password,
        sendEmailVerification: sendEmailVerification,
      );

      // 회원가입 직후 닉네임 설정이 있다면 연달아 세팅
      if (nickname != null && nickname.isNotEmpty) {
        await _userRepository.updateDisplayName(nickname);
      }

      // 최신 상태 다시 불러오기
      final updatedUser = await _userRepository.getCurrentUser();
      _adoptSignedInUser(updatedUser ?? user);
      notifyListeners();
      _checkAndNotifyRouter();
    });
  }

  /// 이메일 + 비밀번호 로그인 래핑
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await _whileLoading(() async {
      final user = await _userRepository.signInWithEmail(
        email: email,
        password: password,
      );
      _adoptSignedInUser(user);
      notifyListeners();
      _checkAndNotifyRouter();
    });
  }

  /// 방금 한 소셜 로그인이 계정을 새로 만들었는지.
  bool get createdAccount => _userRepository.createdAccount;

  /// Google 로그인 래핑
  Future<void> signInWithGoogle() async {
    await _whileLoading(() async {
      final user = await _userRepository.signInWithGoogle();
      if (user != null) {
        _adoptSignedInUser(user);
        notifyListeners();
        _checkAndNotifyRouter();
      }
    });
  }

  /// Kakao 로그인 래핑
  Future<void> signInWithKakao() async {
    await _whileLoading(() async {
      final user = await _userRepository.signInWithKakao();
      if (user != null) {
        _adoptSignedInUser(user);
        notifyListeners();
      }
    });
  }

  /// Naver 계정으로 로그인 (또는 회원가입)을 수행합니다.
  Future<void> signInWithNaver() async {
    await _whileLoading(() async {
      final user = await _userRepository.signInWithNaver();
      if (user != null) {
        _adoptSignedInUser(user);
        _checkAndNotifyRouter();
        notifyListeners();
      }
    });
  }

  Future<void> signInWithApple() async {
    await _whileLoading(() async {
      final user = await _userRepository.signInWithApple();
      if (user != null) {
        _adoptSignedInUser(user);
        _checkAndNotifyRouter();
        notifyListeners();
      }
    });
  }

  /// 비밀번호 재설정 이메일 전송
  ///
  /// 보내는 동안 읽는 중으로 둔다. 전에는 단추가 그대로라 느린 망에서 여러 번
  /// 눌러 메일이 여러 통 갔다(12-26). 인증 메일도 같다.
  Future<void> sendPasswordResetEmail(String email) async {
    await _whileLoading(() => _userRepository.sendPasswordResetEmail(email));
  }

  /// 이메일 인증 여부 반환
  Future<bool> isEmailVerified() async {
    return await _userRepository.isEmailVerified();
  }

  /// 이메일 인증 메일 재발송
  Future<void> sendEmailVerification() async {
    await _whileLoading(() => _userRepository.sendEmailVerification());
  }

  /// 메일에서 인증을 마치고 돌아왔는지 조용히 본다. 못 읽으면 그대로 둔다.
  Future<void> refreshEmailVerified() async {
    try {
      if (await _userRepository.isEmailVerified()) return;
      await _userRepository.reloadAuthUser();
      if (await _userRepository.isEmailVerified()) notifyListeners();
    } catch (e) {
      AppLogger.w('[UserProvider] 이메일 인증 여부를 못 읽음: $e');
    }
  }

  /// Firebase 유저 정보 새로고침 (주로 이메일 인증 직후 사용)
  Future<void> reloadFirebaseUser() async {
    await _whileLoading(() async {
      final refreshed = await _userRepository.reloadFirebaseUser();
      if (refreshed != null) {
        _currentUser = refreshed;
        _startUserSubscription();
        notifyListeners();
        _checkAndNotifyRouter();
      }
    });
  }

  /// 프로필 아바타(사진) URL 업데이트. 못 바꿨으면 던진다.
  ///
  /// 저장한 뒤에 화면에 반영한다. 전에는 먼저 바꿔 보이고 실패는 로그에만
  /// 적어서, 저장이 안 됐는데도 '프로필을 바꿨어요.'가 떴다. 프로필 편집은 그
  /// 말을 믿고 예전 사진 파일까지 지웠다(손님 눈 목록 31 '후2', 12-26).
  Future<void> updatePhotoUrl(String? photoUrl) async {
    await _whileLoading(() async {
      await _userRepository.updatePhotoUrl(photoUrl);
      // 저장한 값을 그대로 쓴다. reloadFirebaseUser()로 바로 다시 읽으면 아직
      // 안 바뀐 옛 값이 와서 화면이 되돌아갈 수 있다.
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(
          photoUrl: photoUrl,
          clearPhotoUrl: photoUrl == null,
        );
        // 공유 문장 같은 다른 화면의 작은 프로필 사진도 바로 바뀌게 한다(5차 344).
        AuthorProfiles.remember(_currentUser!.id, photoUrl);
        notifyListeners();
        _checkAndNotifyRouter();
      }
    });
  }

  /// 패롯과 크래커 상호 환전
  Future<void> exchangeCurrency({
    required int amountToDeduct,
    required int amountToAdd,
    required bool isParrotsToCrackers,
    required String requestId,
  }) async {
    final before = _currentUser;
    if (before == null) return;

    // 1. Optimistic Update (화면에 남은 돈/받은 돈 즉시 반영)
    int newParrots = _currentUser!.parrots;
    int newCrackers = _currentUser!.crackers;

    if (isParrotsToCrackers) {
      newParrots -= amountToDeduct;
      newCrackers += amountToAdd;
    } else {
      newCrackers -= amountToDeduct;
      newParrots += amountToAdd;
    }

    _currentUser = _currentUser!.copyWith(
      parrots: newParrots,
      crackers: newCrackers,
    );
    notifyListeners();

    await _whileLoading(() async {
      try {
        await _userRepository.exchangeCurrency(
          amountToDeduct: amountToDeduct,
          amountToAdd: amountToAdd,
          isParrotsToCrackers: isParrotsToCrackers,
          requestId: requestId,
        );
      } catch (e) {
        AppLogger.e('[UserProvider] 환전 실패', error: e);
        // 미리 바꿔 보인 잔액을 되돌린다. 전에는 서버에서 다시 읽기만 해서,
        // 인터넷이 없으면 그 읽기도 실패해 바꾼 잔액이 그대로 남았다(손님 눈
        // 목록 31 '후2'). 그 사이 서버 값이 왔으면 건드리지 않는다.
        final now = _currentUser;
        if (now != null &&
            now.id == before.id &&
            now.parrots == newParrots &&
            now.crackers == newCrackers) {
          _currentUser = now.copyWith(
            parrots: before.parrots,
            crackers: before.crackers,
          );
          notifyListeners();
        }
        // 답만 못 받고 서버에서는 바뀌었을 수 있어 다시 읽어 맞춘다.
        try {
          await reloadFirebaseUser();
        } catch (reloadError) {
          AppLogger.w('[UserProvider] 환전 뒤 잔액을 못 읽음: $reloadError');
        }
        rethrow;
      }
    });
  }

  /// 닉네임(DisplayName) 업데이트. 못 바꿨으면 던진다.
  ///
  /// 사진과 같은 까닭으로 저장한 뒤에 반영한다. 처음 가입한 사람은 이름이 먼저
  /// 바뀐 것으로 보여 온보딩을 지나쳤다가, 앱을 다시 켜면 이름이 없었다.
  Future<void> updateDisplayName(String? displayName) async {
    await _whileLoading(() async {
      await _userRepository.updateDisplayName(displayName);
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(
          displayName: displayName,
          clearDisplayName: displayName == null,
        );
        notifyListeners();
        _checkAndNotifyRouter();
      }
    });
  }

  /// 닉네임 중복 여부를 확인합니다.
  Future<bool> isNicknameAvailable(String nickname) async {
    return await _userRepository.isNicknameAvailable(nickname);
  }

  /// 회원탈퇴.
  /// Firestore 문서, Firebase Auth 계정, 로컬 캐시를 모두 삭제합니다.
  Future<void> deleteAccount() async {
    await _whileLoading(() async {
      await _userRepository.deleteAccount();
      _logOutPurchasesInBackground();
      _currentUser = null;
      _stopUserSubscription();
      _checkAndNotifyRouter();
      notifyListeners();
    });
  }

  /// 로그아웃/초기화.
  /// 로컬 저장소를 비우고 메모리에 있는 유저도 제거합니다.
  Future<void> signOut() async {
    await _whileLoading(() async {
      await _userRepository.signOut();
      _logOutPurchasesInBackground();
      _currentUser = null;
      _stopUserSubscription();
      _checkAndNotifyRouter();
      notifyListeners();
    });
  }

  /// RevenueCat 로그아웃.
  ///
  /// 결제 쪽이 느리거나 막혀도 앱 로그아웃·탈퇴가 기다리게 하지 않으려고
  /// 일부러 await 하지 않는다. 다만 전에는 빈 catch로 삼켜서, 실패해서
  /// 결제 신원이 남아 있어도 알 수가 없었다.
  void _logOutPurchasesInBackground() {
    unawaited(() async {
      try {
        await Purchases.logOut();
      } catch (e) {
        AppLogger.w('[UserProvider] Purchases.logOut 실패: $e');
      }
    }());
  }

  /// 읽는 중 표시를 켜고 [body]를 돌린 뒤, 끝나거나 던져도 끈다.
  ///
  /// 전에는 열세 곳이 저마다 `_setLoading(true)` + `try`/`finally`를 손으로
  /// 적었다(정리 잡 반복 796). 한 곳이라도 `finally`를 빠뜨리면 실패한 뒤
  /// 로그인·설정 화면이 읽는 중에 갇힌다.
  Future<T> _whileLoading<T>(Future<T> Function() body) async {
    _setLoading(true);
    try {
      return await body();
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool value) {
    if (_isLoading == value) return;
    _isLoading = value;
    notifyListeners();
  }

  void _startUserSubscription() {
    final userId = _currentUser?.id;
    if (userId == null || userId.isEmpty) {
      _stopUserSubscription();
      return;
    }

    if (_watchedUserId == userId && _userSubscription != null) {
      return;
    }

    _stopUserSubscription();
    _watchedUserId = userId;

    _userSubscription = _userRepository.watchUserById(userId).listen(
      (user) {
        if (user == null) return;
        _currentUser = _currentUser == null
            ? user
            : _currentUser!.copyWith(
                displayName: user.displayName,
                email: user.email,
                photoUrl: user.photoUrl,
                parrots: user.parrots,
                crackers: user.crackers,
                subParrots: user.subParrots,
                unreadNotificationCount: user.unreadNotificationCount,
                blockedUserIds: user.blockedUserIds,
                createdAt: user.createdAt,
                updatedAt: user.updatedAt,
                lastNicknameChangedAt: user.lastNicknameChangedAt,
              );
        notifyListeners();
      },
      onError: (error) {
        AppLogger.e('[UserProvider] user watch failed userId=$userId',
            error: error);
      },
    );
  }

  void _stopUserSubscription() {
    unawaited(_userSubscription?.cancel());
    _userSubscription = null;
    _watchedUserId = null;
  }

  @override
  void dispose() {
    _stopUserSubscription();
    unawaited(_authSubscription?.cancel());
    // 라우터가 refreshListenable로 붙잡고 있는 Notifier도 같이 닫는다.
    routerRefreshNotifier.dispose();
    super.dispose();
  }
}
