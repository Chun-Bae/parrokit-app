// lib/services/auth_repository.dart (지금은 한 파일 안에 두고, 나중에 분리해도 됨)

// firebase_auth accessed via FirebaseAuthService
import 'package:firebase_auth/firebase_auth.dart'
    show FirebaseAuthException, User, UserCredential;
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/data/local/prefs/user_prefs.dart';
import 'package:parrokit/core/infrastructure/repositories/app_user_merge.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_auth_service.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/apple_sso_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/google_sso_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/kakao_sso_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/naver_sso_service.dart';

/// 앱 도메인 기준의 인증/유저 레포지토리.
///
/// 책임:
/// - FirebaseAuthService 를 이용해 이메일 회원가입/로그인 수행
/// - UserPrefs 를 통해 로컬에 AppUser 저장/로드
/// - 코인/게스트 유저/이메일 인증 상태 등 **앱에서 쓰는 유저 상태 관리**
class UserRepository {
  final UserPrefs _userPrefs;
  final FirebaseAuthService _authService;
  final FirebaseUserService _firebaseUserService;
  final GoogleSsoService _googleSsoService;
  final KakaoSsoService _kakaoSsoService;
  final NaverSsoService _naverSsoService;
  final AppleSsoService _appleSsoService;

  UserRepository(
    this._userPrefs,
    this._authService,
    this._firebaseUserService, {
    GoogleSsoService? googleSsoService,
    KakaoSsoService? kakaoSsoService,
    NaverSsoService? naverSsoService,
    AppleSsoService? appleSsoService,
  })  : _googleSsoService = googleSsoService ?? GoogleSsoService(),
        _kakaoSsoService = kakaoSsoService ?? KakaoSsoService(),
        _naverSsoService = naverSsoService ?? NaverSsoService(),
        _appleSsoService = appleSsoService ?? AppleSsoService();

  /// 현재 로컬에 저장된 유저를 반환합니다.
  /// 저장된 유저가 없으면 null을 반환합니다.
  /// 현재 로그인된 Firebase 유저 + Firestore 유저 문서를 기준으로
  /// 최신 AppUser 를 만들어서 반환합니다.
  /// - 로그인 안 되어 있으면 null
  /// - Firestore 문서가 없으면 최소한 Auth 정보 + 로컬 캐시로 구성
  Future<AppUser?> getCurrentUser() async {
    // 1. Firebase Auth 에 현재 로그인된 유저가 있는지 확인
    final fbUser = _authService.currentUser;
    if (fbUser == null) {
      // 로그인 자체가 안 되어 있으면 null
      return null;
    }

    // 2. Firestore 기준 유저 문서 조회 (timeout 시 로컬 캐시로 폴백)
    AppUser? serverUser;
    try {
      serverUser = await _firebaseUserService.loadUserDocument(uid: fbUser.uid);
    } catch (_) {
      serverUser = null;
    }

    // 읽는 사이 로그아웃·탈퇴했거나 다른 계정으로 바뀌었으면 버린다. 적어 두면
    // 떠난 사람의 이름·메일이 이 기기에 다시 남는다.
    if (_authService.currentUser?.uid != fbUser.uid) return null;

    // 3. 로컬 캐시(SharedPreferences)에 저장된 유저를 폴백으로 합친다
    final user = _mergeWithAuth(fbUser, server: serverUser);

    // 4. 최신 상태를 로컬에도 다시 캐싱
    await _userPrefs.saveUser(user);

    return user;
  }

  /// 인증 정보·서버 문서·기기 캐시를 합친다(합치는 규칙은 한 곳에서, 5차 385).
  AppUser _mergeWithAuth(User fbUser, {AppUser? server}) => mergeAppUser(
        uid: fbUser.uid,
        authDisplayName: fbUser.displayName,
        authEmail: fbUser.email,
        authPhotoUrl: fbUser.photoURL,
        server: server,
        local: _userPrefs.loadUser(),
      );

  /// 서버를 기다리지 않고, 이 기기에 적어 둔 것만으로 만든 지금 유저.
  ///
  /// 앱을 켤 때 첫 화면을 바로 띄우려고 쓴다. 적어 둔 것이 없거나 다른 계정
  /// 것이면 null. 닉네임을 모를 때도 null이다 - 라우터가 닉네임이 없으면 닉네임
  /// 정하기로 보내므로, 그때는 서버에 물어봐야 한다.
  AppUser? cachedCurrentUser() {
    final fbUser = _authService.currentUser;
    if (fbUser == null || _userPrefs.loadUser()?.id != fbUser.uid) return null;
    final user = _mergeWithAuth(fbUser);
    return (user.displayName ?? '').isEmpty ? null : user;
  }

  /// 특정 UID의 유저 정보를 단건으로 불러옵니다. (주로 다른 유저 프로필 조회용)
  Future<AppUser?> getUserById(String uid) async {
    try {
      return await _firebaseUserService.loadUserDocument(uid: uid);
    } catch (_) {
      return null;
    }
  }

  Stream<AppUser?> watchUserById(String uid) {
    return _firebaseUserService.watchUserDocument(uid: uid);
  }

  /// 이메일 + 비밀번호로 회원가입을 수행합니다.
  /// - Firebase Auth 에 사용자 생성
  /// - 생성된 사용자 정보를 기반으로 AppUser 생성
  /// - 로컬(UserPrefs)에 저장
  /// - 필요시 이메일 인증 메일 발송
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
    bool sendEmailVerification = true,
  }) async {
    final cred = await _createAccount(email: email, password: password);

    final fbUser = cred.user;
    if (fbUser == null) {
      throw StateError('FirebaseAuth: user is null after signUp');
    }

    await _firebaseUserService.initUserDocument(
      uid: fbUser.uid,
      email: fbUser.email ?? email,
    );

    // 메일을 못 보냈다고 가입까지 실패로 끝내지 않는다. 계정은 이미 만들어졌는데
    // '가입하지 못했어요'가 떴다(12-26). 메일은 더보기에서 다시 보낼 수 있다.
    if (sendEmailVerification && !fbUser.emailVerified) {
      try {
        await fbUser.sendEmailVerification();
      } catch (e) {
        AppLogger.w('[UserRepository] 가입 인증 메일을 못 보냄: $e');
      }
    }

    final now = DateTime.now();
    final user = AppUser(
      id: fbUser.uid,
      displayName: fbUser.displayName,
      email: fbUser.email,
      parrots: 0,
      crackers: 0,
      unreadNotificationCount: 0,
      createdAt: now,
      updatedAt: now,
    );

    await _userPrefs.saveUser(user);
    return user;
  }

  /// 계정을 만든다.
  ///
  /// 만든 바로 뒤에 끊기면 '가입하지 못했어요'를 보고 다시 누르게 되는데, 계정은
  /// 이미 있어서 '이미 가입한 이메일'로 막혔다(12-26). 방금 만든 그 계정이면 같은
  /// 비밀번호로 들어가 나머지를 이어 간다.
  Future<UserCredential> _createAccount({
    required String email,
    required String password,
  }) async {
    final madeHere =
        _authService.currentUser?.email?.toLowerCase() == email.toLowerCase();
    try {
      return await _authService.signUpWithEmail(
          email: email, password: password);
    } on FirebaseAuthException catch (e) {
      if (!madeHere || e.code != 'email-already-in-use') rethrow;
      try {
        return await _authService.signInWithEmail(
            email: email, password: password);
      } catch (_) {
        throw e;
      }
    }
  }

  /// 이메일 + 비밀번호로 로그인합니다.
  /// - Firebase Auth 에 로그인 요청
  /// - 로그인된 Firebase User 로부터 AppUser 를 구성
  /// - 로컬(UserPrefs)에 저장
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final cred = await _authService.signInWithEmail(
      email: email,
      password: password,
    );

    final fbUser = cred.user;
    if (fbUser == null) {
      throw StateError('FirebaseAuth: user is null after signIn');
    }

    // 1) 서버(Firestore) 기준으로 유저 문서를 먼저 조회
    // FirebaseUserService 쪽에 uid로 유저 문서를 로드하는 메서드가 있다고 가정합니다.
    // 예: Future<AppUser?> loadUserDocument({required String uid});
    var serverUser =
        await _firebaseUserService.loadUserDocument(uid: fbUser.uid);

    if (serverUser == null) {
      await _firebaseUserService.initUserDocument(
        uid: fbUser.uid,
        email: fbUser.email ?? email,
      );
      serverUser = await _firebaseUserService.loadUserDocument(uid: fbUser.uid);
    }

    // 2) 로컬에 저장된 유저는 캐시/폴백 용도로만 사용
    final existingLocal = _userPrefs.loadUser();
    final user = mergeAppUser(
      uid: fbUser.uid,
      authDisplayName: fbUser.displayName,
      authEmail: fbUser.email,
      authPhotoUrl: fbUser.photoURL,
      server: serverUser,
      local: existingLocal,
    );

    await _userPrefs.saveUser(user);
    return user;
  }

  /// Google 계정으로 로그인 (또는 회원가입)을 수행합니다.
  Future<AppUser?> signInWithGoogle() async {
    // 1. Google OAuth 인증 얻기
    final googleCred = await _googleSsoService.getCredential();
    if (googleCred == null) {
      // 사용자가 취소함
      return null;
    }

    // 2. 파이어베이스에 해당 정보로 로그인
    final cred = await _authService.signInWithCredential(googleCred);

    final fbUser = cred.user;
    if (fbUser == null) {
      throw StateError('FirebaseAuth: user is null after signInWithGoogle');
    }

    return _finishSocialSignIn(
      uid: fbUser.uid,
      displayName: fbUser.displayName,
      email: fbUser.email,
      photoUrl: fbUser.photoURL,
    );
  }

  /// Kakao 계정으로 로그인 (또는 회원가입)을 수행합니다.
  Future<AppUser?> signInWithKakao() async {
    // 1. Kakao OAuth 인증 얻기
    final kakaoCred = await _kakaoSsoService.getCredential();
    if (kakaoCred == null) {
      // 사용자가 취소함
      return null;
    }

    // 2. 파이어베이스에 해당 정보로 로그인
    final cred = await _authService.signInWithCredential(kakaoCred);

    final fbUser = cred.user;
    if (fbUser == null) {
      throw StateError('FirebaseAuth: user is null after signInWithKakao');
    }

    return _finishSocialSignIn(
      uid: fbUser.uid,
      displayName: fbUser.displayName,
      email: fbUser.email,
      photoUrl: fbUser.photoURL,
    );
  }

  /// Naver 계정으로 로그인 (또는 회원가입)을 수행합니다.
  Future<AppUser?> signInWithNaver() async {
    // 1. Naver OAuth 인증 + Cloud Functions 호출하여 Firebase 로그인
    final cred = await _naverSsoService.getCredentialAndSignIn();
    if (cred == null) {
      // 사용자가 취소하거나 에러 발생
      return null;
    }

    final fbUser = cred.user;
    if (fbUser == null) {
      throw StateError('FirebaseAuth: user is null after signInWithNaver');
    }

    return _finishSocialSignIn(
      uid: fbUser.uid,
      displayName: fbUser.displayName,
      email: fbUser.email,
      photoUrl: fbUser.photoURL,
    );
  }

  /// 비밀번호 재설정 이메일을 전송합니다.
  Future<void> sendPasswordResetEmail(String email) async {
    await _authService.sendPasswordResetEmail(email);
  }

  /// 현재 로그인된 Firebase 유저 기준으로 이메일 인증 여부를 반환합니다.
  Future<bool> isEmailVerified() async {
    final fbUser = _authService.currentUser;
    return fbUser?.emailVerified ?? false;
  }

  /// Firebase가 기기에 들고 있는 유저 정보만 새로 읽는다.
  Future<void> reloadAuthUser() => _authService.reloadCurrentUser();

  /// 현재 로그인된 Firebase 유저에게 이메일 인증 메일을 다시 보냅니다.
  Future<void> sendEmailVerification() async {
    await _authService.reloadCurrentUser();
    final fbUser = _authService.currentUser;

    if (fbUser != null && !fbUser.emailVerified) {
      await fbUser.sendEmailVerification();
    }
  }

  /// Firebase 에서 현재 유저 정보를 새로고침하고,
  /// 그 결과를 기반으로 AppUser 를 갱신합니다.
  /// (예: 이메일 인증을 완료하고 앱으로 돌아온 경우)
  Future<AppUser?> reloadFirebaseUser() async {
    final fbUser = _authService.currentUser;
    if (fbUser == null) {
      return null;
    }

    await _authService.reloadCurrentUser();
    final refreshed = _authService.currentUser;
    if (refreshed == null) {
      return null;
    }

    // 서버의 유저 문서를 먼저 조회해서 parrots 등을 동기화
    final serverUser =
        await _firebaseUserService.loadUserDocument(uid: refreshed.uid);

    final existingLocal = _userPrefs.loadUser();
    final user = mergeAppUser(
      uid: refreshed.uid,
      authDisplayName: refreshed.displayName,
      authEmail: refreshed.email,
      authPhotoUrl: refreshed.photoURL,
      server: serverUser,
      local: existingLocal,
    );

    await _userPrefs.saveUser(user);
    return user;
  }

  /// 유저 정보를 저장(업데이트)합니다.
  /// 예: 서버에서 프로필/코인 값을 받아온 경우 등에 사용.
  Future<void> saveUser(AppUser user) async {
    final updated = user.copyWith(updatedAt: DateTime.now());
    await _userPrefs.saveUser(updated);
  }

  /// 코인을 delta 만큼 증감시키고, 갱신된 유저를 반환합니다.
  /// - delta는 음수도 허용됩니다.
  /// - 유저가 없으면 null을 반환합니다.
  Future<AppUser?> addCoins(int delta) async {
    final current = _userPrefs.loadUser();
    if (current == null) {
      return null;
    }

    // 서버 값 기준으로 바꾸고, 서버가 돌려준 값으로 캐시를 맞춘다. 전에는
    // 캐시 값을 먼저 바꿔 저장한 뒤 그 패롯·크래커를 서버에 통째로 썼다.
    // 그러면 캐시가 옛 값일 때 서버에서 생긴 크래커 변화가 지워졌고, 서버
    // 쓰기가 실패해도 캐시에는 바뀐 값이 남았다.
    final balances = await _firebaseUserService.addParrots(
      uid: current.id,
      delta: delta,
    );
    final updated = current.copyWith(
      parrots: balances.parrots,
      crackers: balances.crackers,
      updatedAt: DateTime.now(),
    );
    await _userPrefs.saveUser(updated);

    return updated;
  }

  /// 크래커를 delta 만큼 증감시키고, 갱신된 유저를 반환합니다(연습 보상).
  ///
  /// 로그인하지 않았으면 서버에 사용자 문서가 없어서 기기에만 적는다.
  Future<AppUser?> addCrackers(int delta) async {
    final current = _userPrefs.loadUser();
    if (current == null) return null;

    if (_authService.currentUser == null) {
      final updated = current.copyWith(
        crackers: current.crackers + delta,
        updatedAt: DateTime.now(),
      );
      await _userPrefs.saveUser(updated);
      return updated;
    }

    // 서버 값 기준으로 더하고, 서버가 돌려준 값으로 캐시를 맞춘다.
    final balances = await _firebaseUserService.addCrackers(
      uid: current.id,
      delta: delta,
    );
    final updated = current.copyWith(
      parrots: balances.parrots,
      crackers: balances.crackers,
      updatedAt: DateTime.now(),
    );
    await _userPrefs.saveUser(updated);
    return updated;
  }

  /// 프로필 이미지를 업데이트합니다.
  /// - Firestore 업데이트 (photoUrl 필드)
  /// - Firebase Auth 업데이트 (updatePhotoURL)
  /// - 로컬 캐시 업데이트
  ///
  /// **Auth를 맨 마지막에 바꾼다**(6차 반복 80). 닉네임과 같은 까닭이다.
  ///
  /// 전에는 Auth를 먼저 바꿨다. Firestore가 막히면(권한·네트워크, users
  /// 문서 없음) Auth만 바뀐 채 남는데, `mergeAppUser`는 Auth를 먼저 보므로
  /// (`authPhotoUrl ?? server ?? cached`) **나만 새 사진으로 보이고** 남들이
  /// 보는 `users.photoUrl`은 옛 사진이다. 순서를 바꾸면 앞이 막힐 때 아무것도
  /// 바뀌지 않아 다시 누르면 된다.
  Future<void> updatePhotoUrl(String? photoUrl) async {
    // 1. Firestore 업데이트
    final user = _authService.currentUser;
    if (user != null) {
      await _firebaseUserService.updateUserPhoto(
        uid: user.uid,
        photoUrl: photoUrl,
      );
    }

    // 2. Firebase Auth. 맨 마지막이다.
    await _authService.updatePhotoUrl(photoUrl);

    // 3. 로컬 캐시 업데이트
    // getCurrentUser()는 Firebase 인증 유저만 반환하므로,
    // 게스트 유저(로컬 전용)인 경우 _userPrefs.loadUser()로 조회해야 함.
    final current = await getCurrentUser() ?? _userPrefs.loadUser();
    if (current != null) {
      final updated = current.copyWith(
        photoUrl: photoUrl,
        clearPhotoUrl: photoUrl == null,
        updatedAt: DateTime.now(),
      );
      await _userPrefs.saveUser(updated);
    }
  }

  /// 패롯과 크래커를 교환합니다.
  Future<void> exchangeCurrency({
    required int amountToDeduct,
    required int amountToAdd,
    required bool isParrotsToCrackers,
    required String requestId,
  }) async {
    final uid = _authService.currentUser?.uid;
    if (uid == null) throw Exception('로그인이 필요합니다.');

    // 받을 양은 서버가 환율로 정한다. amountToAdd는 화면 표시용이다.
    final balance = await _firebaseUserService.exchangeCurrency(
      amount: amountToDeduct,
      isParrotsToCrackers: isParrotsToCrackers,
      requestId: requestId,
    );
    final current = _userPrefs.loadUser();
    if (current != null) {
      await _userPrefs.saveUser(current.copyWith(
        parrots: balance.parrots,
        crackers: balance.crackers,
      ));
    }
  }

  /// 닉네임(DisplayName)을 업데이트합니다.
  ///
  /// **순서가 핵심이다**(6차 반복 79). 탈퇴와 같은 까닭이다.
  ///
  /// 전에는 ①Auth → ②옛 닉네임 읽기 → ③Firestore 순서였다. 두 가지가 틀어졌다.
  ///
  /// 하나. 옛 닉네임을 **Auth를 바꾼 뒤에** 읽었다. `mergeAppUser`는
  /// `authDisplayName`을 먼저 보므로(`authDisplayName ?? server ?? cached`)
  /// 그때 읽은 이름은 이미 **새 이름**이다. 그러면
  /// `updateUserDisplayName`의 `oldNickname`이 새 이름과 같아져
  /// **옛 선점이 해제되지 않는다.** `isNicknameAvailable`은 문서가 있는지만
  /// 보므로, 한번 버린 닉네임은 **아무도 다시 쓸 수 없다**(탈퇴 쪽에서
  /// 같은 결함을 고쳤다).
  ///
  /// 둘. Firestore가 막히면(남이 그 사이에 선점, users 문서가 없음, 권한·네트워크)
  /// Auth만 바뀐 채 남는다. 앱이 보는 이름은 Auth가 이기므로 **나만 새 이름으로
  /// 보이고**, 커뮤니티가 쓰는 `users.displayName`은 옛 이름이라 **남들은 옛
  /// 이름으로 본다.** 게다가 그 새 이름은 선점되지 않았다.
  ///
  /// 그래서 **읽기를 맨 앞에, Auth를 맨 뒤에** 둔다. 앞 단계가 막히면 아무것도
  /// 바뀌지 않아 다시 누르면 된다.
  Future<void> updateDisplayName(String? displayName) async {
    // 1. 옛 닉네임을 아무것도 바꾸기 전에 읽는다.
    final current = await getCurrentUser() ?? _userPrefs.loadUser();
    final previousNickname = current?.displayName;

    // 2. Firestore(닉네임 중복 레지스트리). 선점·해제가 한 트랜잭션이다.
    final user = _authService.currentUser;
    if (user != null) {
      await _firebaseUserService.updateUserDisplayName(
        uid: user.uid,
        newNickname: displayName,
        oldNickname: previousNickname,
      );
    }

    // 3. Firebase Auth. 맨 마지막이다.
    await _authService.updateDisplayName(displayName);

    // 4. 로컬 캐시 업데이트
    if (current != null) {
      final updated = current.copyWith(
        displayName: displayName,
        clearDisplayName: displayName == null,
        updatedAt: DateTime.now(),
        lastNicknameChangedAt: DateTime.now(),
      );
      await _userPrefs.saveUser(updated);
    }
  }

  /// 닉네임 중복 여부를 확인합니다.
  Future<bool> isNicknameAvailable(String nickname) async {
    return _firebaseUserService.isNicknameAvailable(nickname);
  }

  /// 로그아웃/유저 초기화.
  /// - Kakao SDK 에서 로그아웃
  /// - Google SDK 에서 로그아웃
  /// - Firebase 에서 로그아웃
  /// - 로컬에 저장된 유저 정보를 모두 삭제합니다.
  Future<void> signOut() async {
    // 네 곳 모두 하나가 실패해도 나머지를 계속 진행한다. 로그아웃은 사용자가
    // 나가겠다는 것이라, 어느 공급자 하나 때문에 막히면 안 된다. 다만 전에는
    // 전부 빈 catch여서 무엇이 실패했는지 흔적이 없었다.
    //
    // 특히 _authService(Firebase)가 실패하면 로컬은 비워지는데 Firebase 세션은
    // 남는다. 그래도 비우는 쪽이 맞지만, 그 일이 일어났다는 건 남겨야 한다.
    await _signOutQuietly('naver', _naverSsoService.signOut);
    await _signOutQuietly('kakao', _kakaoSsoService.signOut);
    await _signOutQuietly('google', _googleSsoService.signOut);
    await _signOutQuietly('firebase', _authService.signOut);

    await _userPrefs.clear();
  }

  Future<void> _signOutQuietly(
      String provider, Future<void> Function() signOut) async {
    try {
      await signOut();
    } catch (e) {
      AppLogger.w('[UserRepository] 로그아웃 실패 provider=$provider: $e');
    }
  }

  /// 회원탈퇴.
  /// - Firestore 유저 문서 삭제
  /// - Firebase Auth 계정 삭제
  /// - 로컬 캐시 삭제
  Future<void> deleteAccount() async {
    // 지우는 일은 전부 서버가 한다(5차).
    //
    // 전에는 여기서 ①문서 삭제 → ②Auth 계정 삭제를 했다. ②는 로그인한 지
    // 오래되면 'requires-recent-login'으로 거절되는데, 그러면 문서는 없고
    // 계정은 살아 있는 상태가 남았다 - 다시 들어가면 온보딩이고 학습 기록은
    // 이미 사라진 뒤다. 그걸 막으려고 "최근에 로그인했나"를 미리 재서 아예
    // 시작을 막았지만, 그 가드는 오래 켜 둔 사람의 탈퇴를 막아 버렸다.
    //
    // 서버는 Admin SDK를 쓰므로 재로그인을 요구하지 않는다. 게다가 계정을
    // **맨 마지막에** 지우므로, 중간에 끊겨도 계정이 남아 다시 부를 수 있다.
    // 그래서 여기서는 실패를 그대로 올려 보내기만 하면 된다 - 다시 누르면
    // 서버가 이어서 끝낸다.
    await _firebaseUserService.deleteAccount();

    // 서버가 계정을 지웠으니 이 기기에 남은 세션과 저장분만 치운다.
    // 토큰은 이미 쓸 수 없지만, 지우지 않으면 다음에 켤 때 지워진 계정으로
    // 로그인한 척한다.
    try {
      await _authService.signOut();
    } catch (e) {
      // 세션 정리가 안 돼도 탈퇴 자체는 끝났다.
      AppLogger.w('[UserRepository] 탈퇴 뒤 로그아웃 실패: $e');
    }

    await _userPrefs.clear();
  }

  /// 방금 한 소셜 로그인이 계정을 **새로 만들었는지**. 문서를 못 읽은 것과는
  /// 가린다.
  ///
  /// 쓰던 사람이 다른 단추를 누르면 빈 계정이 생기는데 '구글로 로그인했어요'
  /// 라고만 해서, 모아 둔 것이 다 사라진 줄 알게 됐다(손님 눈 목록 37 '에2',
  /// 12-26).
  bool createdAccount = false;

  /// Apple SSO 로그인 연동
  Future<AppUser?> signInWithApple() async {
    final cred = await _appleSsoService.getCredentialAndSignIn();
    if (cred == null) {
      return null;
    }

    final fbUser = cred.user;
    if (fbUser == null) {
      throw StateError('FirebaseAuth: user is null after signInWithApple');
    }

    return _finishSocialSignIn(
      uid: fbUser.uid,
      displayName: fbUser.displayName,
      email: fbUser.email,
      photoUrl: fbUser.photoURL,
    );
  }

  /// 소셜 로그인 네 경로(구글·카카오·네이버·애플)의 꼬리. 서버 문서를 읽고
  /// (없으면 만들고), 이 기기 캐시와 합쳐 적는다.
  ///
  /// 처음 들어온 사람은 문서가 비어 있을 수 있어 만든 날·메일의 기본값을
  /// 켠다. 숫자는 다른 로그인 경로와 같이 0에서 시작한다 — 전에는 Apple만
  /// 20·1000이라, 서버 문서는 0인데 첫 화면에 없는 패롯·크래커가 보였다.
  ///
  /// 반복 117에서 문서 만들기를 모은 뒤에도 네 경로가 이 열두 줄(읽기 →
  /// 캐시 → 합치기 → 적기)을 글자까지 같게 따로 적고 있었다(정리 잡 반복
  /// 307). 한 경로만 기본값을 빠뜨리면 그 제공자로 처음 들어온 사람만
  /// 만든 날이 비거나 메일이 null이 된다.
  Future<AppUser> _finishSocialSignIn({
    required String uid,
    required String? displayName,
    required String? email,
    required String? photoUrl,
  }) async {
    final serverUser = await _loadOrInitUserDocument(
      uid: uid,
      email: email ?? '',
    );
    final existingLocal = _userPrefs.loadUser();
    final user = mergeAppUser(
      uid: uid,
      authDisplayName: displayName,
      authEmail: email,
      authPhotoUrl: photoUrl,
      server: serverUser,
      local: existingLocal,
      createdAtDefaultsToNow: true,
      emailDefaultsToEmpty: true,
    );

    await _userPrefs.saveUser(user);
    return user;
  }

  /// 서버(Firestore) 문서를 읽고, **없으면 만든다**(정리 잡 반복 117).
  ///
  /// 돌려주는 것은 **읽은 문서**다. 없어서 새로 만들었으면 null을 그대로
  /// 돌려준다 — 만든 뒤 다시 읽지 않는다(지금 동작 그대로).
  ///
  /// 전에는 이 열세 줄이 **소셜 로그인 네 경로에 글자까지 같게** 있었다
  /// (구글·카카오·네이버·애플). **계정 문서를 만드는 자리라, 한 경로만
  /// 빠뜨리면 그 제공자로 처음 들어온 사람에게 문서가 없다** — 패롯·크래커·
  /// 닉네임이 앉을 자리가 없다. 애플 경로에는 전에 갈라졌던 흔적이 주석으로
  /// 남아 있다('전에는 Apple만 20·1000이라…').
  ///
  /// 읽다가 터지면 **삼키고 null로 본다**. 읽기가 한 번 실패했다고 로그인을
  /// 막지 않으려는 것이다. 이메일 로그인 경로는 이와 달라서 묶지 않았다
  /// (refactor-notes.md 반복 117).
  Future<AppUser?> _loadOrInitUserDocument({
    required String uid,
    required String email,
  }) async {
    AppUser? serverUser;
    createdAccount = false;
    try {
      serverUser = await _firebaseUserService.loadUserDocument(uid: uid);
      createdAccount = serverUser == null;
    } catch (_) {
      serverUser = null;
    }

    if (serverUser == null) {
      await _firebaseUserService.initUserDocument(uid: uid, email: email);
    }
    return serverUser;
  }
}
