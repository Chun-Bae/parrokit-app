// 로그아웃·탈퇴·지금 사람 읽기·이름과 사진 바꾸기의 순서(정리 잡 반복 218).
//
// `user_repository.dart`에서 지갑 길(반복 192)을 뺀 나머지는 테스트에서 돈 적이 없다.
// `nickname_change_order_test.dart`는 가짜를 끼울 수 없다고 보고 **원본 글자**로
// 순서를 쟀지만, 이 저장소는 생성자로 서비스를 받으므로 가짜로 **실제로 돌려** 잰다.
//
// 묶는 약속:
// - 로그아웃: 네 곳을 차례로 부르고, 하나가 실패해도 나머지와 캐시 비우기를 한다
// - 탈퇴: 서버가 실패하면 그대로 던지고 **아무것도 치우지 않는다**(다시 누르면 된다).
//   서버가 끝냈으면 로그아웃이 실패해도 캐시는 비운다
// - 지금 사람: 로그인 안 했으면 null(캐시도 안 건드린다), 서버 문서를 못 읽으면
//   캐시로 채우고 다시 적는다
// - 이름·사진: 옛 이름을 **먼저** 읽고, 서버를 바꾼 **뒤에** Auth를 바꾼다.
//   서버가 막히면 Auth도 캐시도 그대로다
//
// 실행: flutter test test/core/infrastructure/user_repository_session_test.dart
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/repositories/user_repository.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_auth_service.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/apple_sso_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/google_sso_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/kakao_sso_service.dart';
import 'package:parrokit/core/infrastructure/services/sso/naver_sso_service.dart';
import 'package:parrokit/data/local/prefs/user_prefs.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 부른 차례를 한 줄로 적는다.
final _log = <String>[];

/// 실패하게 할 자리 이름.
final _failing = <String>{};

Future<void> _step(String name) async {
  _log.add(name);
  if (_failing.contains(name)) throw StateError('$name 실패');
}

class _User implements fb.User {
  _User(this.uid);
  @override
  final String uid;
  @override
  String? displayName;
  @override
  String? photoURL;
  @override
  String? get email => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements FirebaseAuthService {
  _User? user;
  @override
  fb.User? get currentUser => user;

  @override
  Future<void> updateDisplayName(String? displayName) async {
    await _step('auth.name $displayName');
    user?.displayName = displayName;
  }

  @override
  Future<void> updatePhotoUrl(String? photoUrl) async {
    await _step('auth.photo $photoUrl');
    user?.photoURL = photoUrl;
  }

  @override
  Future<void> signOut() => _step('firebase.signOut');

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _step('auth.reset $email');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Server implements FirebaseUserService {
  AppUser? doc;

  /// 문서를 읽는 동안 일어나는 일(로그아웃 따위).
  Future<void> Function()? whileLoading;

  @override
  Future<AppUser?> loadUserDocument({required String uid}) async {
    await _step('load $uid');
    await whileLoading?.call();
    return doc;
  }

  @override
  Future<void> updateUserDisplayName({
    required String uid,
    required String? newNickname,
    String? oldNickname,
  }) =>
      _step('server.name $uid $oldNickname->$newNickname');

  @override
  Future<void> updateUserPhoto({
    required String uid,
    required String? photoUrl,
  }) =>
      _step('server.photo $uid $photoUrl');

  @override
  Future<void> deleteAccount() => _step('server.deleteAccount');

  @override
  Stream<AppUser?> watchUserDocument({required String uid}) {
    _log.add('watch $uid');
    return Stream.value(doc);
  }

  @override
  Future<bool> isNicknameAvailable(String nickname) async {
    await _step('nickname $nickname');
    return nickname != '이미있음';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Google implements GoogleSsoService {
  @override
  Future<void> signOut() => _step('google.signOut');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Kakao implements KakaoSsoService {
  @override
  Future<void> signOut() => _step('kakao.signOut');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Naver implements NaverSsoService {
  @override
  Future<void> signOut() => _step('naver.signOut');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Apple implements AppleSsoService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserPrefs prefs;
  late _Auth auth;
  late _Server server;
  late UserRepository repo;

  setUp(() async {
    _log.clear();
    _failing.clear();
    SharedPreferences.setMockInitialValues({});
    prefs = UserPrefs(await SharedPreferences.getInstance());
    auth = _Auth();
    server = _Server();
    repo = UserRepository(prefs, auth, server,
        googleSsoService: _Google(),
        kakaoSsoService: _Kakao(),
        naverSsoService: _Naver(),
        appleSsoService: _Apple());
  });

  // 화면 길(UserProvider)이 부르는 얇은 위임 넷(정리 잡 반복 459). 넘기는 값을
  // 바꿔 끼우거나 다른 사람을 보면 조용히 엉뚱한 일이 된다.
  group('얇은 위임', () {
    test('비밀번호 재설정 메일은 받은 주소 그대로 보낸다', () async {
      await repo.sendPasswordResetEmail('me@x.com');
      expect(_log, ['auth.reset me@x.com']);
    });

    test('사람 문서 지켜보기는 그 uid를 본다', () async {
      server.doc = const AppUser(id: 'u7', parrots: 3);
      expect(await repo.watchUserById('u7').first, server.doc);
      expect(_log, ['watch u7']);
    });

    test('닉네임 확인은 서버 답을 그대로 돌려준다', () async {
      expect(await repo.isNicknameAvailable('새이름'), isTrue);
      expect(await repo.isNicknameAvailable('이미있음'), isFalse);
      expect(_log, ['nickname 새이름', 'nickname 이미있음']);
    });

    // repo.saveUser는 고친 시각(updatedAt)을 지금으로 찍지만, 기기 캐시
    // (UserPrefs)는 그 칸을 적지 않는다. 그래서 찍은 시각은 남지 않는다.
    test('지금 동작: 사람 저장은 캐시에 두되 고친 시각은 캐시에 안 남는다', () async {
      await repo.saveUser(AppUser(
          id: 'u1', displayName: '앵무', parrots: 4, updatedAt: DateTime(2020)));
      final saved = prefs.loadUser()!;
      expect([saved.id, saved.displayName, saved.parrots], ['u1', '앵무', 4]);
      expect(saved.updatedAt, isNull);
      expect(_log, isEmpty, reason: '서버는 부르지 않는다');
    });
  });

  // 앱을 켤 때 첫 화면이 서버를 기다리지 않게 한다(안드로이드 점검 216번).
  group('적어 둔 지금 사람', () {
    const saved = AppUser(
        id: 'u1',
        displayName: '앵무',
        parrots: 9,
        subParrots: 30,
        crackers: 5,
        blockedUserIds: ['x']);

    test('서버를 부르지 않고 적어 둔 것으로 만든다', () async {
      auth.user = _User('u1');
      await prefs.saveUser(saved);
      final user = repo.cachedCurrentUser()!;
      expect([user.id, user.displayName, user.parrots, user.crackers],
          ['u1', '앵무', 9, 5]);
      expect(user.coins, 39, reason: '구독 패롯까지 센다');
      expect(user.blockedUserIds, ['x']);
      expect(_log, isEmpty);
    });

    test('적어 둔 것이 없거나, 다른 계정 것이거나, 로그인 전이면 null', () async {
      auth.user = _User('u1');
      expect(repo.cachedCurrentUser(), isNull);
      await prefs.saveUser(saved);
      auth.user = _User('u2');
      expect(repo.cachedCurrentUser(), isNull);
      auth.user = null;
      expect(repo.cachedCurrentUser(), isNull);
    });

    test('닉네임을 모르면 null(서버에 물어봐야 한다)', () async {
      auth.user = _User('u1');
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      expect(repo.cachedCurrentUser(), isNull);
    });
  });

  test('서버를 읽는 사이 로그아웃하면 떠난 사람을 다시 적지 않는다', () async {
    auth.user = _User('u1');
    server.doc = const AppUser(id: 'u1', displayName: '앵무', parrots: 3);
    server.whileLoading = () async {
      auth.user = null;
      await prefs.clear();
    };
    expect(await repo.getCurrentUser(), isNull);
    expect(prefs.loadUser(), isNull);
  });

  group('로그아웃', () {
    const all = [
      'naver.signOut',
      'kakao.signOut',
      'google.signOut',
      'firebase.signOut',
    ];

    test('네 곳을 차례로 부르고 캐시를 비운다', () async {
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      await repo.signOut();
      expect(_log, all);
      expect(prefs.loadUser(), isNull);
    });

    for (final broken in all) {
      test('$broken이 실패해도 나머지와 캐시 비우기를 한다', () async {
        await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
        _failing.add(broken);
        await repo.signOut();
        expect(_log, all);
        expect(prefs.loadUser(), isNull);
      });
    }
  });

  group('탈퇴', () {
    test('서버가 실패하면 그대로 던지고 세션도 캐시도 그대로다', () async {
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      _failing.add('server.deleteAccount');
      await expectLater(repo.deleteAccount(), throwsStateError);
      expect(_log, ['server.deleteAccount']);
      expect(prefs.loadUser()?.parrots, 9);
    });

    test('서버가 끝냈으면 Firebase만 로그아웃하고 캐시를 비운다', () async {
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      await repo.deleteAccount();
      expect(_log, ['server.deleteAccount', 'firebase.signOut']);
      expect(prefs.loadUser(), isNull);
    });

    test('서버가 끝냈으면 로그아웃이 실패해도 캐시는 비운다', () async {
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      _failing.add('firebase.signOut');
      await repo.deleteAccount();
      expect(prefs.loadUser(), isNull);
    });
  });

  group('지금 사람 읽기(getCurrentUser)', () {
    test('로그인 안 했으면 null이고 서버도 캐시도 안 건드린다', () async {
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      expect(await repo.getCurrentUser(), isNull);
      expect(_log, isEmpty);
      expect(prefs.loadUser()?.parrots, 9);
    });

    test('서버 문서를 못 읽으면 같은 계정 캐시로 채우고 다시 적는다', () async {
      auth.user = _User('u1')..displayName = '앵무';
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9, crackers: 4));
      _failing.add('load u1');
      final user = await repo.getCurrentUser();
      expect(user?.id, 'u1');
      expect(user?.displayName, '앵무');
      expect(user?.parrots, 9);
      expect(user?.crackers, 4);
      expect(prefs.loadUser()?.displayName, '앵무', reason: '합친 값을 다시 적는다');
    });

    test('서버 문서가 있으면 숫자는 서버 것을 쓰고 캐시에 적는다', () async {
      auth.user = _User('u1');
      await prefs.saveUser(const AppUser(id: 'u1', parrots: 9));
      server.doc = const AppUser(id: 'u1', parrots: 50);
      final user = await repo.getCurrentUser();
      expect(user?.parrots, 50);
      expect(prefs.loadUser()?.parrots, 50);
    });
  });

  group('이름 바꾸기(updateDisplayName)', () {
    test('옛 이름을 먼저 읽고, 서버 다음에 Auth를 바꾸고, 캐시에 날짜를 적는다', () async {
      auth.user = _User('u1')..displayName = '옛이름';
      await repo.updateDisplayName('새이름');
      expect(_log, [
        'load u1',
        'server.name u1 옛이름->새이름',
        'auth.name 새이름',
      ]);
      final cached = prefs.loadUser();
      expect(cached?.displayName, '새이름');
      expect(cached?.lastNicknameChangedAt, isNotNull);
    });

    test('서버가 막히면 Auth도 캐시도 그대로다(다시 누르면 된다)', () async {
      auth.user = _User('u1')..displayName = '옛이름';
      await repo.getCurrentUser(); // 캐시에 옛 이름을 적어 둔다
      _log.clear();
      _failing.add('server.name u1 옛이름->새이름');
      await expectLater(repo.updateDisplayName('새이름'), throwsStateError);
      expect(_log.where((s) => s.startsWith('auth.')), isEmpty);
      expect(auth.user!.displayName, '옛이름');
      expect(prefs.loadUser()?.displayName, '옛이름');
      expect(prefs.loadUser()?.lastNicknameChangedAt, isNull);
    });
  });

  group('사진 바꾸기(updatePhotoUrl)', () {
    test('서버 다음에 Auth를 바꾸고 캐시에 적는다', () async {
      auth.user = _User('u1');
      await repo.updatePhotoUrl('https://p/new.png');
      expect(_log.take(2), [
        'server.photo u1 https://p/new.png',
        'auth.photo https://p/new.png',
      ]);
      expect(prefs.loadUser()?.photoUrl, 'https://p/new.png');
    });

    test('서버가 막히면 Auth는 안 바뀐다', () async {
      auth.user = _User('u1')..photoURL = 'https://p/old.png';
      _failing.add('server.photo u1 null');
      await expectLater(repo.updatePhotoUrl(null), throwsStateError);
      expect(auth.user!.photoURL, 'https://p/old.png');
      expect(_log, ['server.photo u1 null']);
    });

    test('지우면(null) 캐시의 사진도 지운다', () async {
      auth.user = _User('u1')..photoURL = 'https://p/old.png';
      await repo.getCurrentUser();
      await repo.updatePhotoUrl(null);
      expect(prefs.loadUser()?.photoUrl, isNull);
    });
  });
}
