// 로그인·가입 길이 서버 문서를 읽고 없으면 만드는지(정리 잡 반복 220).
//
// `user_repository.dart`는 지갑(반복 192)·세션(반복 218) 길을 묶은 뒤에도 197줄 중 127줄이
// 테스트에서 안 돌았다. 남은 것은 로그인 길 여섯(이메일 가입·이메일·구글·카카오·네이버·애플)과
// 메일 인증이다. **계정 문서를 만드는 자리**라 한 길만 빠뜨려도 그 길로 처음 들어온 사람에게
// 패롯·닉네임이 앉을 자리가 없다(반복 117에서 소셜 넷을 `_loadOrInitUserDocument`로 모았다).
//
// 묶는 약속:
// - 소셜 넷: 취소면 null·아무 데도 안 부름 / 문서가 없으면 만든다 / 있으면 안 만든다 /
//   읽기가 터져도 로그인은 이어 가고 만들기를 부른다(만들기는 문서가 있으면 그냥 돌아온다)
// - 이메일 로그인: 없으면 만들고 **다시 읽는다** / 읽기가 터지면 **그대로 던진다**(소셜과 다르다, 지금 동작)
// - 가입: 문서를 만들고 0에서 시작, 인증 메일은 켜 두었고 아직 인증 안 했을 때만
// - 남의 기기 캐시는 안 쓴다
//
// 실행: flutter test test/core/infrastructure/user_repository_sign_in_test.dart
import 'dart:io';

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

final _log = <String>[];

class _User implements fb.User {
  _User(this.uid,
      {this.email, this.displayName, this.emailVerified = false, this.photo});
  @override
  final String uid;
  @override
  final String? email;
  @override
  final String? displayName;
  // 반복 307: 소셜 꼬리가 사진을 넘기는지 보려고 받는다.
  final String? photo;
  @override
  String? get photoURL => photo;
  @override
  bool emailVerified;
  @override
  Future<void> sendEmailVerification(
      [fb.ActionCodeSettings? actionCodeSettings]) async {
    _log.add('sendVerification $uid');
    if (mailFails) throw fb.FirebaseAuthException(code: 'too-many-requests');
  }

  bool mailFails = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Cred implements fb.UserCredential {
  _Cred(this.user);
  @override
  final fb.User? user;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OAuth implements fb.OAuthCredential {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements FirebaseAuthService {
  _User? current;

  /// 로그인·가입이 돌려줄 사람. null이면 '사람 없는 자격'.
  _User? signedIn;

  /// reload 뒤에 currentUser가 될 사람(없으면 그대로).
  _User? afterReload;
  bool clearOnReload = false;

  @override
  fb.User? get currentUser => current;

  Future<fb.UserCredential> _signIn(String what) async {
    _log.add(what);
    current = signedIn;
    return _Cred(signedIn);
  }

  @override
  Future<fb.UserCredential> signUpWithEmail(
      {required String email, required String password}) async {
    if (taken) {
      _log.add('auth.signUp $email');
      throw fb.FirebaseAuthException(code: 'email-already-in-use');
    }
    return _signIn('auth.signUp $email');
  }

  /// 그 이메일로 이미 계정이 있다.
  bool taken = false;
  bool wrongPassword = false;

  @override
  Future<fb.UserCredential> signInWithEmail(
      {required String email, required String password}) async {
    if (wrongPassword) {
      throw fb.FirebaseAuthException(code: 'invalid-credential');
    }
    return _signIn('auth.signIn $email');
  }

  @override
  Future<fb.UserCredential> signInWithCredential(
          fb.OAuthCredential credential) =>
      _signIn('auth.credential');

  @override
  Future<void> reloadCurrentUser() async {
    _log.add('auth.reload');
    if (clearOnReload) current = null;
    if (afterReload != null) current = afterReload;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Server implements FirebaseUserService {
  /// 차례로 돌려줄 문서 읽기 답. AppUser·null·던질 것. 비면 null.
  final loads = <Object?>[];

  @override
  Future<AppUser?> loadUserDocument({required String uid}) async {
    _log.add('load $uid');
    if (loads.isEmpty) return null;
    final next = loads.removeAt(0);
    if (next is AppUser?) return next;
    throw next;
  }

  @override
  Future<void> initUserDocument(
      {required String uid, required String email, String? photoUrl}) async {
    _log.add('init $uid "$email"');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 구글·카카오: 자격만 준다. 네이버·애플: Firebase 로그인까지 해서 돌려준다.
class _Google implements GoogleSsoService {
  bool cancel = false;
  @override
  Future<fb.OAuthCredential?> getCredential() async {
    _log.add('google.credential');
    return cancel ? null : _OAuth();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Kakao implements KakaoSsoService {
  bool cancel = false;
  @override
  Future<fb.OAuthCredential?> getCredential() async {
    _log.add('kakao.credential');
    return cancel ? null : _OAuth();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Naver implements NaverSsoService {
  _Naver(this.auth);
  final _Auth auth;
  bool cancel = false;
  @override
  Future<fb.UserCredential?> getCredentialAndSignIn() async {
    _log.add('naver.signIn');
    if (cancel) return null;
    auth.current = auth.signedIn;
    return _Cred(auth.signedIn);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Apple implements AppleSsoService {
  _Apple(this.auth);
  final _Auth auth;
  bool cancel = false;
  @override
  Future<fb.UserCredential?> getCredentialAndSignIn() async {
    _log.add('apple.signIn');
    if (cancel) return null;
    auth.current = auth.signedIn;
    return _Cred(auth.signedIn);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserPrefs prefs;
  late _Auth auth;
  late _Server server;
  late _Google google;
  late _Kakao kakao;
  late _Naver naver;
  late _Apple apple;
  late UserRepository repo;

  setUp(() async {
    _log.clear();
    SharedPreferences.setMockInitialValues({});
    prefs = UserPrefs(await SharedPreferences.getInstance());
    auth = _Auth();
    server = _Server();
    google = _Google();
    kakao = _Kakao();
    naver = _Naver(auth);
    apple = _Apple(auth);
    repo = UserRepository(prefs, auth, server,
        googleSsoService: google,
        kakaoSsoService: kakao,
        naverSsoService: naver,
        appleSsoService: apple);
  });

  // 소셜 넷은 약속이 같다. 공급자마다 같은 테스트를 돈다.
  final social = <String,
      ({
    Future<AppUser?> Function(UserRepository) signIn,
    void Function(bool) setCancel,
    List<String> head,
  })
          Function()>{
    'google': () => (
          signIn: (r) => r.signInWithGoogle(),
          setCancel: (c) => google.cancel = c,
          head: ['google.credential', 'auth.credential'],
        ),
    'kakao': () => (
          signIn: (r) => r.signInWithKakao(),
          setCancel: (c) => kakao.cancel = c,
          head: ['kakao.credential', 'auth.credential'],
        ),
    'naver': () => (
          signIn: (r) => r.signInWithNaver(),
          setCancel: (c) => naver.cancel = c,
          head: ['naver.signIn'],
        ),
    'apple': () => (
          signIn: (r) => r.signInWithApple(),
          setCancel: (c) => apple.cancel = c,
          head: ['apple.signIn'],
        ),
  };

  social.forEach((name, of) {
    group('$name 로그인', () {
      test('취소하면 null이고 서버도 캐시도 안 건드린다', () async {
        final p = of();
        p.setCancel(true);
        await prefs.saveUser(const AppUser(id: 'old', parrots: 3));
        expect(await p.signIn(repo), isNull);
        expect(_log, [p.head.first]);
        expect(prefs.loadUser()?.id, 'old');
      });

      test('사람 없는 자격이면 던지고 문서를 안 만든다', () async {
        final p = of();
        await expectLater(p.signIn(repo), throwsStateError);
        expect(_log.where((s) => s.startsWith('init')), isEmpty);
      });

      test('처음이면 문서를 만들고 0에서 시작한다(메일 없으면 빈 글)', () async {
        final p = of();
        auth.signedIn = _User('u1', displayName: '앵무');
        final user = await p.signIn(repo);
        expect(_log, [...p.head, 'load u1', 'init u1 ""']);
        expect(user?.id, 'u1');
        expect(user?.parrots, 0);
        expect(user?.email, '');
        expect(user?.createdAt, isNotNull);
        expect(prefs.loadUser()?.displayName, '앵무');
        expect(repo.createdAccount, isTrue);
      });

      test('문서가 있으면 안 만들고 서버 숫자를 쓴다', () async {
        final p = of();
        auth.signedIn = _User('u1', email: 'a@b.c');
        server.loads.add(const AppUser(id: 'u1', parrots: 40, crackers: 7));
        final user = await p.signIn(repo);
        expect(_log, [...p.head, 'load u1']);
        expect(user?.parrots, 40);
        expect(user?.crackers, 7);
        expect(prefs.loadUser()?.parrots, 40);
        expect(repo.createdAccount, isFalse);
      });

      test('읽기가 터져도 로그인은 이어 가고, 만들기를 부르고, 남의 캐시는 안 쓴다', () async {
        final p = of();
        auth.signedIn = _User('u1', email: 'a@b.c');
        await prefs.saveUser(const AppUser(id: 'someone', parrots: 99));
        server.loads.add(StateError('timeout'));
        final user = await p.signIn(repo);
        expect(_log, [...p.head, 'load u1', 'init u1 "a@b.c"']);
        expect(user?.id, 'u1');
        expect(user?.parrots, 0, reason: '전 사람의 패롯이 새면 안 된다');
        expect(repo.createdAccount, isFalse, reason: '못 읽은 것이지 새 계정이 아니다');
      });

      // 네 경로의 꼬리를 _finishSocialSignIn 하나로 모았다(반복 307).
      test('Auth의 이름·메일·사진을 서버 값보다 먼저 쓴다', () async {
        final p = of();
        auth.signedIn = _User('u1',
            email: 'a@b.c', displayName: '앵무', photo: 'https://p/1.jpg');
        server.loads.add(const AppUser(
            id: 'u1',
            email: 'old@b.c',
            displayName: '옛 이름',
            photoUrl: 'https://p/old.jpg'));
        final user = await p.signIn(repo);
        expect(user?.email, 'a@b.c');
        expect(user?.displayName, '앵무');
        expect(user?.photoUrl, 'https://p/1.jpg');
      });
    });
  });

  group('이메일 로그인', () {
    test('문서가 없으면 만들고 다시 읽어 그 값을 쓴다', () async {
      auth.signedIn = _User('u1', email: 'a@b.c');
      server.loads.addAll([null, const AppUser(id: 'u1', parrots: 0)]);
      final user = await repo.signInWithEmail(email: 'a@b.c', password: 'x');
      expect(
          _log, ['auth.signIn a@b.c', 'load u1', 'init u1 "a@b.c"', 'load u1']);
      expect(user.id, 'u1');
    });

    test('Auth에 메일이 없으면 입력한 메일로 만든다', () async {
      auth.signedIn = _User('u1');
      await repo.signInWithEmail(email: 'typed@b.c', password: 'x');
      expect(_log, contains('init u1 "typed@b.c"'));
    });

    test('문서가 있으면 안 만들고 서버 숫자를 쓴다', () async {
      auth.signedIn = _User('u1', email: 'a@b.c');
      server.loads.add(const AppUser(id: 'u1', parrots: 12));
      final user = await repo.signInWithEmail(email: 'a@b.c', password: 'x');
      expect(_log, ['auth.signIn a@b.c', 'load u1']);
      expect(user.parrots, 12);
      expect(prefs.loadUser()?.parrots, 12);
    });

    test('지금 동작: 읽기가 터지면 소셜과 달리 그대로 던지고 캐시에 안 적는다', () async {
      auth.signedIn = _User('u1', email: 'a@b.c');
      server.loads.add(StateError('timeout'));
      await expectLater(repo.signInWithEmail(email: 'a@b.c', password: 'x'),
          throwsStateError);
      expect(_log.where((s) => s.startsWith('init')), isEmpty);
      expect(prefs.loadUser(), isNull);
    });

    test('사람 없는 자격이면 던진다', () async {
      await expectLater(repo.signInWithEmail(email: 'a@b.c', password: 'x'),
          throwsStateError);
      expect(_log, ['auth.signIn a@b.c']);
    });
  });

  group('이메일 가입', () {
    test('문서를 만들고 인증 메일을 보내고 0에서 시작한다', () async {
      auth.signedIn = _User('u1', email: 'a@b.c');
      final user = await repo.signUpWithEmail(email: 'a@b.c', password: 'x');
      expect(_log,
          ['auth.signUp a@b.c', 'init u1 "a@b.c"', 'sendVerification u1']);
      expect(user.parrots, 0);
      expect(user.crackers, 0);
      expect(user.createdAt, isNotNull);
      expect(prefs.loadUser()?.id, 'u1');
    });

    test('인증 메일을 끄거나 이미 인증했으면 안 보낸다', () async {
      auth.signedIn = _User('u1', email: 'a@b.c');
      await repo.signUpWithEmail(
          email: 'a@b.c', password: 'x', sendEmailVerification: false);
      auth.signedIn = _User('u2', email: 'b@b.c', emailVerified: true);
      await repo.signUpWithEmail(email: 'b@b.c', password: 'x');
      expect(_log.where((s) => s.startsWith('sendVerification')), isEmpty);
    });

    // 계정은 이미 만들어졌는데 '가입하지 못했어요'가 떴다(12-26).
    test('인증 메일을 못 보내도 가입은 된다', () async {
      auth.signedIn = _User('u1', email: 'a@b.c')..mailFails = true;
      final user = await repo.signUpWithEmail(email: 'a@b.c', password: 'x');
      expect(user.id, 'u1');
      expect(prefs.loadUser()?.id, 'u1');
    });

    group('만든 바로 뒤에 끊겨 다시 누르면', () {
      setUp(() {
        auth
          ..taken = true
          ..current = _User('u1', email: 'A@b.c')
          ..signedIn = _User('u1', email: 'a@b.c');
      });

      test('방금 만든 계정으로 이어 간다', () async {
        final user = await repo.signUpWithEmail(email: 'a@b.c', password: 'x');
        expect(user.id, 'u1');
        expect(_log, [
          'auth.signUp a@b.c',
          'auth.signIn a@b.c',
          'init u1 "a@b.c"',
          'sendVerification u1'
        ]);
      });

      final inUse = throwsA(isA<fb.FirebaseAuthException>()
          .having((e) => e.code, 'code', 'email-already-in-use'));

      test('비밀번호를 다르게 쳤으면 이미 있는 이메일이라고 한다', () async {
        auth.wrongPassword = true;
        await expectLater(
            repo.signUpWithEmail(email: 'a@b.c', password: 'y'), inUse);
      });

      test('남의 이메일이면 들어가 보지도 않는다', () async {
        for (final someone in [null, _User('u9', email: 'other@b.c')]) {
          _log.clear();
          auth.current = someone;
          await expectLater(
              repo.signUpWithEmail(email: 'a@b.c', password: 'x'), inUse);
          expect(_log, ['auth.signUp a@b.c']);
        }
      });
    });

    test('사람 없는 자격이면 던지고 문서를 안 만든다', () async {
      await expectLater(repo.signUpWithEmail(email: 'a@b.c', password: 'x'),
          throwsStateError);
      expect(_log, ['auth.signUp a@b.c']);
    });
  });

  group('메일 인증', () {
    test('인증 여부는 지금 사람 것, 로그인 없으면 false', () async {
      expect(await repo.isEmailVerified(), isFalse);
      auth.current = _User('u1', emailVerified: true);
      expect(await repo.isEmailVerified(), isTrue);
    });

    test('다시 보내기는 새로 읽은 뒤 아직 인증 안 했을 때만', () async {
      auth.current = _User('u1');
      auth.afterReload = _User('u1', emailVerified: true);
      await repo.sendEmailVerification();
      expect(_log, ['auth.reload']);

      _log.clear();
      auth.afterReload = _User('u2');
      await repo.sendEmailVerification();
      expect(_log, ['auth.reload', 'sendVerification u2']);
    });

    test('새로 읽기: 로그인 없으면 null, 새로 읽은 뒤 사라져도 null', () async {
      expect(await repo.reloadFirebaseUser(), isNull);
      expect(_log, isEmpty);
      auth.current = _User('u1');
      auth.clearOnReload = true;
      expect(await repo.reloadFirebaseUser(), isNull);
      expect(_log, ['auth.reload']);
    });

    test('새로 읽기: 새로 읽은 사람 기준으로 서버 숫자를 합쳐 적는다', () async {
      auth.current = _User('u1');
      auth.afterReload = _User('u1', displayName: '새', emailVerified: true);
      server.loads.add(const AppUser(id: 'u1', parrots: 8));
      final user = await repo.reloadFirebaseUser();
      expect(_log, ['auth.reload', 'load u1']);
      expect(user?.displayName, '새');
      expect(user?.parrots, 8);
      expect(prefs.loadUser()?.parrots, 8);
    });
  });

  test('소셜 네 경로는 꼬리를 한 함수에 맡긴다(반복 307)', () {
    final code =
        File('lib/core/infrastructure/repositories/user_repository.dart')
            .readAsLinesSync()
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
    expect('return _finishSocialSignIn('.allMatches(code).length, 4);
    // 기본값 둘을 켜는 합치기는 그 함수 한 곳뿐이다.
    expect('createdAtDefaultsToNow: true'.allMatches(code).length, 1);
    expect('emailDefaultsToEmpty: true'.allMatches(code).length, 1);
    expect('_loadOrInitUserDocument('.allMatches(code).length, 2,
        reason: '선언 하나와 꼬리 함수의 부름 하나');
  });
}
