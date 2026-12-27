// 로그인·가입·프로필 바꾸기·탈퇴를 화면 상태로 옮기는 손잡이(정리 잡 반복 223).
//
// `user_provider.dart`는 지갑·지켜보기(반복 204)만 묶여 209줄 중 111줄이 안 돌았다.
// 남은 것은 로그인 여섯 길 래퍼, 가입, 프로필 사진·닉네임 바꾸기, 탈퇴, 라우터 깨우기다.
// 라우터는 `routerRefreshNotifier`만 듣는다(`app_router.dart:81`). 이 알림이 빠지면
// 로그인해도 로그인 화면에 머문다.
//
// 묶는 약속:
// - 로그인하면 사람을 바꾸고, 문서 지켜보기를 켜고, 결제(RevenueCat)에 그 id로 들어가고, 라우터를 깨운다
// - 취소(null)면 아무것도 안 바뀐다, 실패면 던지고 로딩을 끈다
// - **지금 동작(결함 후보): 카카오만 라우터를 안 깨운다**
// - 사진·닉네임은 먼저 화면에 반영하고, 저장이 실패해도 **되돌리지 않는다**(지금 동작)
// - 탈퇴가 실패하면 사람이 그대로 남는다
//
// 실행: flutter test test/core/state/user_provider_sign_in_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/author_profile.dart';
import 'package:parrokit/core/infrastructure/repositories/user_repository.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';

class _Repo implements UserRepository {
  AppUser? current;
  AppUser? signedIn;
  AppUser? signedUp;
  AppUser? reloaded;
  Object? failWith;
  final calls = <String>[];
  final watch = StreamController<AppUser?>.broadcast();

  Future<T> _do<T>(String call, T value) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
    return value;
  }

  @override
  Future<AppUser?> getCurrentUser() async => current;
  @override
  AppUser? cachedCurrentUser() => null;
  @override
  Stream<AppUser?> watchUserById(String uid) {
    calls.add('watch $uid');
    return watch.stream;
  }

  @override
  Future<AppUser> signInWithEmail(
          {required String email, required String password}) =>
      _do('email $email', signedIn).then((u) => u!);
  @override
  Future<AppUser> signUpWithEmail(
          {required String email,
          required String password,
          bool sendEmailVerification = true}) =>
      _do('signUp $email $sendEmailVerification', signedUp).then((u) => u!);
  @override
  Future<AppUser?> signInWithGoogle() => _do('google', signedIn);
  @override
  Future<AppUser?> signInWithKakao() => _do('kakao', signedIn);
  @override
  Future<AppUser?> signInWithNaver() => _do('naver', signedIn);
  @override
  Future<AppUser?> signInWithApple() => _do('apple', signedIn);
  @override
  Future<AppUser?> reloadFirebaseUser() => _do('reload', reloaded);
  @override
  Future<void> updateDisplayName(String? displayName) =>
      _do('name $displayName', null);
  @override
  Future<void> updatePhotoUrl(String? photoUrl) => _do('photo $photoUrl', null);
  @override
  Future<void> deleteAccount() => _do('deleteAccount', null);
  @override
  Future<void> saveUser(AppUser user) => _do('save ${user.id}', null);
  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _do('reset $email', null);
  @override
  Future<bool> isEmailVerified() => _do('verified?', emailVerified);
  bool emailVerified = true;
  bool verifiedAfterReload = false;
  @override
  Future<void> reloadAuthUser() async {
    await _do('reloadAuth', null);
    emailVerified = verifiedAfterReload;
  }

  @override
  Future<void> sendEmailVerification() => _do('sendVerification', null);
  @override
  Future<bool> isNicknameAvailable(String nickname) =>
      _do('available $nickname', false);

  @override
  Future<void> exchangeCurrency(
          {required int amountToDeduct,
          required int amountToAdd,
          required bool isParrotsToCrackers,
          required String requestId}) =>
      _do('exchange', null);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _me = AppUser(id: 'u1', email: 'a@b.c', displayName: '앵무', parrots: 3);

/// RevenueCat 채널. 받은 부름을 적는다(켜졌는지 묻는 것은 빼고).
final _purchases = <String>[];

/// RevenueCat이 켜졌는지. 키 없는 빌드는 끈 채로 둔다(안드로이드 점검 185).
var _purchasesConfigured = true;

Map<String, dynamic> _customerInfo(String id) => {
      'entitlements': {'all': {}, 'active': {}},
      'allPurchaseDates': {},
      'activeSubscriptions': [],
      'allPurchasedProductIdentifiers': [],
      'nonSubscriptionTransactions': [],
      'firstSeen': '2026-01-01T00:00:00Z',
      'originalAppUserId': id,
      'allExpirationDates': {},
      'requestDate': '2026-01-01T00:00:00Z',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repo repo;
  late UserProvider provider;
  late int routerWakes;

  setUp(() {
    _purchases.clear();
    _purchasesConfigured = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('purchases_flutter'),
            (call) async {
      if (call.method == 'isConfigured') return _purchasesConfigured;
      if (!_purchasesConfigured) {
        // 안 켠 SDK가 하는 대로 넘어진다.
        throw PlatformException(code: '0', message: 'no singleton');
      }
      final args = call.arguments as Map?;
      _purchases.add('${call.method} ${args?['appUserID'] ?? ''}'.trim());
      if (call.method == 'logIn') {
        return {
          'customerInfo': _customerInfo(args!['appUserID'] as String),
          'created': false,
        };
      }
      return _customerInfo('anon');
    });
    AuthorProfiles.resetForTest();
    repo = _Repo();
    provider = UserProvider(repo);
    routerWakes = 0;
    provider.routerRefreshNotifier.addListener(() => routerWakes++);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('purchases_flutter'), null);
  });

  /// 로딩이 켜졌다 꺼졌는지 본다.
  List<bool> watchLoading() {
    final seen = <bool>[];
    provider.addListener(() => seen.add(provider.isLoading));
    return seen;
  }

  group('앱 시작(init)', () {
    test('저장소의 지금 사람을 걸고, 지켜보기를 켜고, 라우터를 한 번 깨운다', () async {
      repo.current = _me;
      final loading = watchLoading();
      await provider.init();
      expect(provider.currentUser, _me);
      expect(repo.calls, ['watch u1']);
      expect(routerWakes, 1);
      expect(loading.first, isTrue);
      expect(provider.isLoading, isFalse);
    });

    test('로그인 안 했으면 지켜보지 않고 라우터도 안 깨운다(바뀐 게 없다)', () async {
      await provider.init();
      expect(provider.currentUser, isNull);
      expect(repo.calls, isEmpty);
      expect(routerWakes, 0);
    });

    test('라우터는 로그인·닉네임이 바뀔 때만 깨운다', () async {
      repo.current = _me;
      await provider.init();
      await provider.updateUser(_me.copyWith(parrots: 99));
      expect(routerWakes, 1, reason: '패롯만 바뀌면 안 깨운다');
      expect(repo.calls.where((c) => c.startsWith('watch')), hasLength(1),
          reason: '같은 사람이면 지켜보기를 다시 켜지 않는다');
    });

    // 위는 같은 사람만 본다. 다른 사람으로 바뀌면 옛 지켜보기를 끄고 새로
    // 켜야 한다 — `&&`를 `||`로 바꾸면 옛 사람 문서를 계속 지켜보는데도
    // 통과했다(정리 잡 반복 635).
    test('다른 사람으로 바뀌면 그 사람으로 지켜보기를 다시 켠다', () async {
      repo.current = _me;
      await provider.init();
      await provider.updateUser(const AppUser(id: 'u2', email: 'b@b.c'));
      expect(repo.calls.where((c) => c.startsWith('watch')),
          ['watch u1', 'watch u2']);
    });
  });

  final ways = <String, Future<void> Function(UserProvider)>{
    'email': (p) => p.signInWithEmail(email: 'a@b.c', password: 'x'),
    'google': (p) => p.signInWithGoogle(),
    'naver': (p) => p.signInWithNaver(),
    'apple': (p) => p.signInWithApple(),
  };

  ways.forEach((name, signIn) {
    group('$name 로그인', () {
      test('사람을 걸고 지켜보고 결제에 들어가고 라우터를 깨운다', () async {
        repo.signedIn = _me;
        await signIn(provider);
        await pumpEventQueue();
        expect(provider.currentUser, _me);
        expect(repo.calls, contains('watch u1'));
        expect(_purchases, ['logIn u1']);
        expect(routerWakes, 1);
        expect(provider.isLoading, isFalse);
      });

      // 키가 없어 RevenueCat을 안 켠 빌드(안드로이드 키 비움). 결제 로그인을
      // 부르지 않아, 아무도 안 받는 오류가 Crashlytics에 '죽음'으로 가지 않는다.
      test('RevenueCat이 꺼져 있으면 결제 로그인을 건너뛰고 들어간다', () async {
        _purchasesConfigured = false;
        repo.signedIn = _me;
        await signIn(provider);
        await pumpEventQueue();
        expect(provider.currentUser, _me);
        expect(_purchases, isEmpty);
        expect(routerWakes, 1);
      });

      test('실패하면 던지고 로딩을 끄고 아무것도 안 바뀐다', () async {
        repo.failWith = StateError('nope');
        await expectLater(signIn(provider), throwsStateError);
        expect(provider.currentUser, isNull);
        expect(provider.isLoading, isFalse);
        expect(_purchases, isEmpty);
        expect(routerWakes, 0);
      });
    });
  });

  group('소셜 취소', () {
    for (final name in ['google', 'kakao', 'naver', 'apple']) {
      test('$name 취소면 아무것도 안 바뀐다', () async {
        final call = {
          'google': provider.signInWithGoogle,
          'kakao': provider.signInWithKakao,
          'naver': provider.signInWithNaver,
          'apple': provider.signInWithApple,
        }[name]!;
        await call();
        await pumpEventQueue();
        expect(provider.currentUser, isNull);
        expect(repo.calls, [name]);
        expect(_purchases, isEmpty);
        expect(provider.isLoading, isFalse);
      });
    }
  });

  group('카카오 로그인', () {
    test('사람을 걸고 지켜보고 결제에 들어간다', () async {
      repo.signedIn = _me;
      await provider.signInWithKakao();
      await pumpEventQueue();
      expect(provider.currentUser, _me);
      expect(repo.calls, contains('watch u1'));
      expect(_purchases, ['logIn u1']);
    });

    test('지금 동작(결함 후보): 다른 길과 달리 라우터를 안 깨운다', () async {
      repo.signedIn = _me;
      await provider.signInWithKakao();
      expect(routerWakes, 0);
    });
  });

  group('이메일 가입', () {
    test('닉네임을 바로 붙이고, 다시 읽은 사람을 건다', () async {
      repo.signedUp = const AppUser(id: 'u1', email: 'a@b.c');
      repo.current = _me;
      await provider.signUpWithEmail(
          email: 'a@b.c', password: 'x', nickname: '앵무');
      await pumpEventQueue();
      expect(repo.calls.take(2), ['signUp a@b.c true', 'name 앵무']);
      expect(provider.currentUser, _me);
      expect(_purchases, ['logIn u1']);
      expect(routerWakes, 1);
    });

    test('닉네임이 비면 안 붙이고, 다시 읽기가 null이면 가입한 사람을 건다', () async {
      repo.signedUp = const AppUser(id: 'u2', email: 'b@b.c');
      await provider.signUpWithEmail(
          email: 'b@b.c',
          password: 'x',
          nickname: '',
          sendEmailVerification: false);
      expect(repo.calls.first, 'signUp b@b.c false');
      expect(repo.calls.where((c) => c.startsWith('name')), isEmpty);
      expect(provider.currentUser?.id, 'u2');
    });
  });

  group('새로 읽기(reloadFirebaseUser)', () {
    test('null이면 그대로, 사람이 오면 바꾸고 라우터를 깨운다', () async {
      await provider.reloadFirebaseUser();
      expect(provider.currentUser, isNull);
      repo.reloaded = _me;
      await provider.reloadFirebaseUser();
      expect(provider.currentUser, _me);
      expect(routerWakes, 1);
    });
  });

  group('프로필 바꾸기', () {
    setUp(() async {
      repo.current = _me;
      await provider.init();
      routerWakes = 0;
    });

    test('사진은 저장하고 화면과 작성자 사진 캐시에 반영한다', () async {
      await provider.updatePhotoUrl('https://p/new.png');
      expect(provider.currentUser?.photoUrl, 'https://p/new.png');
      expect(AuthorProfiles.cached('u1'), 'https://p/new.png');
      expect(repo.calls.last, 'photo https://p/new.png');
    });

    // 전에는 실패를 삼켜서, 저장이 안 됐는데 '프로필을 바꿨어요.'가 뜨고 예전
    // 사진 파일까지 지웠다(손님 눈 목록 31 '후2').
    test('사진 저장이 실패하면 던지고 화면은 그대로다', () async {
      repo.failWith = StateError('down');
      final before = provider.currentUser?.photoUrl;
      await expectLater(
          provider.updatePhotoUrl('https://p/failed.png'), throwsStateError);
      expect(provider.currentUser?.photoUrl, before);
      expect(AuthorProfiles.cached('u1'), isNot('https://p/failed.png'));
      expect(routerWakes, 0);
      expect(provider.isLoading, isFalse);
    });

    test('닉네임을 지우면 라우터를 깨운다(온보딩으로 가야 한다)', () async {
      await provider.updateDisplayName(null);
      expect(provider.currentUser?.displayName, isNull);
      expect(routerWakes, 1);
      expect(repo.calls.last, 'name null');
    });

    // 처음 가입한 사람이 온보딩을 지나쳤다가, 다시 켜면 이름이 없었다.
    test('닉네임 저장이 실패하면 던지고 화면은 그대로다', () async {
      repo.failWith = StateError('taken');
      final before = provider.currentUser?.displayName;
      await expectLater(provider.updateDisplayName('새이름'), throwsStateError);
      expect(provider.currentUser?.displayName, before);
      expect(routerWakes, 0, reason: '온보딩을 지나치면 안 된다');
      expect(provider.isLoading, isFalse);
    });
  });

  group('탈퇴', () {
    setUp(() async {
      repo.current = _me;
      await provider.init();
      routerWakes = 0;
    });

    test('끝나면 사람을 비우고 결제에서 나가고 라우터를 깨운다', () async {
      await provider.deleteAccount();
      await pumpEventQueue();
      expect(provider.currentUser, isNull);
      expect(_purchases, ['logOut']);
      expect(routerWakes, 1);
    });

    test('실패하면 던지고 사람이 그대로 남는다', () async {
      repo.failWith = StateError('down');
      await expectLater(provider.deleteAccount(), throwsStateError);
      expect(provider.currentUser, _me);
      expect(_purchases, isEmpty);
      expect(routerWakes, 0);
      expect(provider.isLoading, isFalse);
    });

    test('끝난 뒤 늦게 온 문서가 사람을 되살리지 않는다', () async {
      await provider.deleteAccount();
      repo.watch.add(_me);
      await pumpEventQueue();
      expect(provider.currentUser, isNull);
    });
  });

  group('메일에서 인증하고 돌아왔는지 살피기', () {
    test('이미 인증했으면 새로 읽지 않는다', () async {
      await provider.refreshEmailVerified();
      expect(repo.calls, ['verified?']);
    });

    test('마쳤을 때만 화면에 알리고, 읽는 중 표시는 켜지 않는다', () async {
      var told = 0;
      provider.addListener(() => told++);
      repo.emailVerified = false;
      await provider.refreshEmailVerified();
      expect(told, 0);
      repo.verifiedAfterReload = true;
      await provider.refreshEmailVerified();
      expect(told, 1);
      expect(provider.isLoading, isFalse);
    });

    test('못 읽으면 조용히 그대로 둔다', () async {
      repo
        ..emailVerified = false
        ..failWith = Exception('끊김');
      await provider.refreshEmailVerified();
    });
  });

  group('그대로 넘기는 것', () {
    test('비밀번호 재설정·인증 여부·인증 메일·닉네임 확인', () async {
      await provider.sendPasswordResetEmail('a@b.c');
      expect(await provider.isEmailVerified(), isTrue);
      await provider.sendEmailVerification();
      expect(await provider.isNicknameAvailable('앵무'), isFalse);
      expect(repo.calls,
          ['reset a@b.c', 'verified?', 'sendVerification', 'available 앵무']);
    });

    test('지켜보기의 빈 문서·에러는 사람을 안 바꾸고 넘어간다', () async {
      repo.current = _me;
      await provider.init();
      repo.watch.add(null);
      repo.watch.addError(StateError('perm'));
      await pumpEventQueue();
      expect(provider.currentUser, _me);
    });
  });

  // 들어온 사람 걸기·지켜보기·결제 로그인 세 줄을 _adoptSignedInUser 하나로
  // 모았다(정리 잡 반복 308). 알림 순서와 카카오의 라우터 빠짐은 그대로다.
  test('여섯 길이 사람 들이기를 한 곳에 맡긴다', () {
    final code = File('lib/core/state/provider/user_provider.dart')
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    expect('_adoptSignedInUser('.allMatches(code).length, 7,
        reason: '선언 하나와 가입·이메일·구글·카카오·네이버·애플');
    expect('Purchases.logIn('.allMatches(code).length, 1);
  });

  // 읽는 중 표시(정리 잡 반복 796). 열세 곳이 저마다 켜고 `finally`로 끄던 것을
  // `_whileLoading` 하나로 모았다. 예전엔 대부분 '끝나면 꺼졌다'만 봐서, 켜는
  // 줄을 `false`로 바꾸거나(읽는 중이 안 뜸) 끄는 줄을 `true`로 바꿔도(갇힘)
  // 열네 자리가 살아남았다. 이제 모든 길이 켰다가 끄는지, 실패해도 끄는지 본다.
  group('읽는 중 표시(반복 796)', () {
    final ways = <String, Future<void> Function(UserProvider p)>{
      'init': (p) => p.init(),
      '이메일 가입': (p) => p.signUpWithEmail(email: 'a@b.c', password: 'pw'),
      '이메일 로그인': (p) => p.signInWithEmail(email: 'a@b.c', password: 'pw'),
      '구글': (p) => p.signInWithGoogle(),
      '카카오': (p) => p.signInWithKakao(),
      '네이버': (p) => p.signInWithNaver(),
      '애플': (p) => p.signInWithApple(),
      '새로 읽기': (p) => p.reloadFirebaseUser(),
      '비밀번호 재설정 메일': (p) => p.sendPasswordResetEmail('a@b.c'),
      '인증 메일': (p) => p.sendEmailVerification(),
      '사진 바꾸기': (p) => p.updatePhotoUrl('p.png'),
      '환전': (p) => p.exchangeCurrency(
          amountToDeduct: 1,
          amountToAdd: 10,
          isParrotsToCrackers: true,
          requestId: 'r1'),
      '닉네임 바꾸기': (p) => p.updateDisplayName('새 이름'),
      '탈퇴': (p) => p.deleteAccount(),
      '로그아웃': (p) => p.signOut(),
    };

    for (final fail in [false, true]) {
      for (final e in ways.entries) {
        test('${e.key}${fail ? '(실패)' : ''}: 켰다가 끈다', () async {
          // 환전은 사람이 있어야 시작한다.
          repo.current = _me;
          await provider.init();
          repo.signedIn = repo.signedUp = repo.reloaded = _me;
          if (fail) repo.failWith = Exception('끊김');
          final loading = watchLoading();

          try {
            await e.value(provider);
          } catch (_) {/* 실패는 던지는 길도, 삼키는 길도 있다 */}

          expect(loading, contains(isTrue), reason: '읽는 중이 떠야 한다');
          expect(provider.isLoading, isFalse, reason: '끝나면 꺼져야 한다');
        });
      }
    }

    test('켜고 끄는 곳은 한 군데다', () {
      final code = File('lib/core/state/provider/user_provider.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect('_setLoading(true)'.allMatches(code).length, 1);
      expect('_setLoading(false)'.allMatches(code).length, 1);
      expect('await _whileLoading('.allMatches(code).length, 15,
          reason: '열다섯 길');
    });
  });
}
