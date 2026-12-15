// 차단 Provider: 차단·해제가 **되는 길**(정리 잡 반복 249).
//
// `block_guard_test.dart`는 막히는 길(로그인 안 함·서버가 터짐·잘못 적은 닉네임)만
// 봤다. 되는 길 — 서버 문서에 적고, 내 사람 정보에 맞춰 넣고, 목록을 다시
// 읽는 것 — 은 테스트가 없었다. 깨지면 차단했는데 그 사람 글이 계속 보인다.
//
// 가짜 Firestore 위의 진짜 `FirebaseUserService`·`BlockRepositoryImpl`로 돈다.
//
// - 닉네임으로 차단: 앞뒤 공백을 떼고 찾아, 서버와 내 정보에 넣고 목록을 다시 읽는다
// - 이미 차단한 사람이면 서버에 또 쓰지 않고, 내 정보에도 두 번 넣지 않는다
// - 못 찾으면 '찾지 못했어요', 나 자신(uid)이면 막는다
// - 해제: 서버와 내 정보에서 빼고 목록을 다시 읽는다
// - 목록: 지워진 사람은 빼고, 로그인 안 했으면 비운다
//
// 실행: flutter test test/features/community/block/block_provider_success_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/block/data/repositories/block_repository_impl.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';

class _Users extends Fake implements UserProvider {
  _Users(this.user);
  AppUser? user;
  final updates = <AppUser>[];

  @override
  AppUser? get currentUser => user;

  @override
  Future<void> updateUser(AppUser next) async {
    updates.add(next);
    user = next;
  }
}

void main() {
  late FakeFirebaseFirestore firestore;
  late _Users users;
  late BlockProvider provider;

  // 사람 문서와, 서버(mirrorPublicProfile)가 옮겨 두는 공개 프로필을 같이
  // 만든다. 남을 찾을 때는 공개 프로필만 읽는다(users/{uid}는 주인만 읽는다).
  Future<void> person(String uid, String name, {List<String>? blocked}) async {
    await firestore.collection('users').doc(uid).set({
      'displayName': name,
      'photoUrl': 'https://img/$uid',
      if (blocked != null) 'blockedUserIds': blocked,
    });
    await firestore
        .collection('profiles')
        .doc(uid)
        .set({'displayName': name, 'photoUrl': 'https://img/$uid'});
  }

  Future<List<String>> serverBlocked() async {
    final data = (await firestore.collection('users').doc('me').get()).data()!;
    return List<String>.from(data['blockedUserIds'] as List? ?? const []);
  }

  setUp(() async {
    firestore = FakeFirebaseFirestore();
    await person('me', '나', blocked: []);
    await person('u2', '친구');
    await person('u3', '이웃');
    users = _Users(const AppUser(id: 'me', displayName: '나'));
    provider = BlockProvider(
        BlockRepositoryImpl(FirebaseUserService(firestore: firestore)), users);
  });

  group('닉네임으로 차단', () {
    test('공백을 떼고 찾아 서버·내 정보에 넣고 목록을 다시 읽는다', () async {
      expect(await provider.blockUserByDisplayName('  친구 '), isTrue);
      expect(await serverBlocked(), ['u2']);
      expect(users.user!.blockedUserIds, ['u2']);
      expect(provider.blockedUserIds, ['u2']);
      expect(provider.blockedUsers.single.id, 'u2');
      expect(provider.blockedUsers.single.displayName, '친구');
      expect(provider.blockedUsers.single.photoUrl, 'https://img/u2');
      expect(provider.errorMessage, isNull);
      expect(provider.isLoading, isFalse);
    });

    test('못 찾으면 찾지 못했다고 하고 아무것도 안 바꾼다', () async {
      expect(await provider.blockUserByDisplayName('없는사람'), isFalse);
      expect(provider.errorMessage, '차단할 사용자를 찾지 못했어요.');
      expect(await serverBlocked(), isEmpty);
      expect(users.updates, isEmpty);
      expect(provider.isLoading, isFalse);
    });
  });

  group('uid로 차단', () {
    test('서버·내 정보에 넣고 목록을 다시 읽는다', () async {
      expect(await provider.blockUserByUid('u3'), isTrue);
      expect(await serverBlocked(), ['u3']);
      expect(provider.blockedUsers.map((u) => u.id), ['u3']);
    });

    test('이미 차단했으면 서버에 또 쓰지 않고 두 번 넣지 않는다', () async {
      await provider.blockUserByUid('u2');
      // 서버에서 지워 두고 다시 차단한다. 앱은 이미 안다고 보고 쓰지 않는다.
      await firestore
          .collection('users')
          .doc('me')
          .update({'blockedUserIds': <String>[]});
      expect(await provider.blockUserByUid('u2'), isTrue);
      expect(await serverBlocked(), isEmpty);
      expect(users.user!.blockedUserIds, ['u2']);
    });

    test('없는 사람이면 찾지 못했다고', () async {
      expect(await provider.blockUserByUid('ghost'), isFalse);
      expect(provider.errorMessage, '차단할 사용자를 찾지 못했어요.');
    });

    test('나 자신은 막는다', () async {
      expect(await provider.blockUserByUid('me'), isFalse);
      expect(provider.errorMessage, '자기 자신은 차단할 수 없습니다.');
      expect(await serverBlocked(), isEmpty);
      expect(provider.isLoading, isFalse);
    });
  });

  test('해제: 서버·내 정보에서 빼고 목록을 다시 읽는다', () async {
    await provider.blockUserByUid('u2');
    await provider.blockUserByUid('u3');
    expect(await provider.unblockUser('u2'), isTrue);
    expect(await serverBlocked(), ['u3']);
    expect(users.user!.blockedUserIds, ['u3']);
    expect(provider.blockedUsers.map((u) => u.id), ['u3']);
  });

  group('목록', () {
    test('지워진 사람은 빼고 읽는다', () async {
      users.user = const AppUser(
          id: 'me', displayName: '나', blockedUserIds: ['u2', 'gone']);
      await provider.loadBlockedUsers();
      expect(provider.blockedUsers.map((u) => u.id), ['u2']);
      expect(provider.isLoading, isFalse);
    });

    test('로그인 안 했으면 비운다', () async {
      await provider.blockUserByUid('u2');
      users.user = null;
      await provider.loadBlockedUsers();
      expect(provider.blockedUsers, isEmpty);
      expect(provider.blockedUserIds, isEmpty);
    });

    test('밖에서 목록을 못 고친다', () async {
      await provider.blockUserByUid('u2');
      expect(() => provider.blockedUsers.clear(), throwsUnsupportedError);
    });
  });
}
