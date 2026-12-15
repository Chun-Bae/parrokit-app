// 차단·차단 해제가 **같은 감싸개**로 돈다(정리 잡 반복 119).
//
// 전에는 로딩 켜기·끄기와 `catch`가 차단(닉네임)·차단(uid)·차단 해제 셋에
// 글자까지 같게 있었다. 한 곳만 `finally`를 빠뜨리면 **그 동작이 실패했을 때
// 로딩이 영영 돌고**, `catch`를 빠뜨리면 **예외 원문이 사람에게 그대로
// 뜬다**(5차에 그랬다).
//
// 실행: flutter test test/features/community/block/block_guard_test.dart
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/block/data/repositories/block_repository_impl.dart';
import 'package:parrokit/features/community/block/domain/entities/blocked_user.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';

class _MockUserProvider extends Mock implements UserProvider {}

/// 무엇을 물어도 터지는 저장소. [reason]을 던진다.
///
/// 기본값은 **영어**다. `userErrorMessage`는 영어 원문을 사람에게 보이지 않고
/// fallback으로 바꾼다 — 그것이 5차에 고친 것이다.
class _ThrowingRepository extends BlockRepositoryImpl {
  _ThrowingRepository({this.reason = 'server unavailable'})
      : super(FirebaseUserService(firestore: FakeFirebaseFirestore()));

  final String reason;

  @override
  Future<String?> resolveUserIdByUid(String uid) async =>
      throw StateError(reason);

  @override
  Future<String?> resolveUserIdByDisplayName(String displayName) async =>
      throw StateError(reason);

  @override
  Future<void> unblockUser({
    required String uid,
    required String blockedUserId,
  }) async =>
      throw StateError(reason);
}

void main() {
  BlockProvider provider({AppUser? user, BlockRepositoryImpl? repository}) {
    final userProvider = _MockUserProvider();
    when(userProvider.currentUser).thenReturn(user);
    return BlockProvider(
      repository ??
          BlockRepositoryImpl(
              FirebaseUserService(firestore: FakeFirebaseFirestore())),
      userProvider,
    );
  }

  group('로그인하지 않았으면', () {
    test('셋 다 묻지 않고 까닭을 적는다', () async {
      for (final run in <Future<bool> Function(BlockProvider)>[
        (p) => p.blockUserByDisplayName('앵무'),
        (p) => p.blockUserByUid('u2'),
        (p) => p.unblockUser('u2'),
      ]) {
        // 터지는 저장소를 주고도 묻지 않아야 한다.
        final p = provider(user: null, repository: _ThrowingRepository());
        expect(await run(p), isFalse);
        expect(p.errorMessage, communityLoginRequiredText);
        // 로딩은 아예 켜지지 않는다.
        expect(p.isLoading, isFalse);
      }
    });
  });

  group('서버가 터지면', () {
    test('셋 다 사람에게 적을 말로 바꾸고 로딩을 끈다', () async {
      for (final run in <Future<bool> Function(BlockProvider)>[
        (p) => p.blockUserByDisplayName('앵무'),
        (p) => p.blockUserByUid('u2'),
        (p) => p.unblockUser('u2'),
      ]) {
        final p = provider(
            user: const AppUser(id: 'u1'), repository: _ThrowingRepository());

        expect(await run(p), isFalse);
        // 영어 원문을 그대로 띄우지 않는다(5차).
        expect(p.errorMessage, actionFailedMessage);
        expect(p.errorMessage, isNot(contains('StateError')));
        expect(p.errorMessage, isNot(contains('server unavailable')));
        // 끝났으면 로딩이 돌고 있으면 안 된다.
        expect(p.isLoading, isFalse);
      }
    });
  });

  // 앱이 한국어로 적어 둔 짧은 까닭은 그대로 보여 준다
  // (`userErrorMessage`의 규칙). 감싸개가 그 규칙을 거치는지도 본다.
  test('앱이 적은 한국어 까닭은 그대로 보여 준다', () async {
    final p = provider(
        user: const AppUser(id: 'u1'),
        repository: _ThrowingRepository(reason: '차단할 수 없는 사람이에요.'));

    expect(await p.blockUserByUid('u2'), isFalse);
    expect(p.errorMessage, '차단할 수 없는 사람이에요.');
    expect(p.isLoading, isFalse);
  });

  // 감싸개에 닿기 전에 막는 갈래다. 그때는 로딩을 켜지 않는다.
  group('닉네임을 잘못 적으면', () {
    test('빈 닉네임과 내 닉네임은 묻지 않고 막는다', () async {
      final p = provider(
          user: const AppUser(id: 'u1', displayName: '나'),
          repository: _ThrowingRepository());

      expect(await p.blockUserByDisplayName('   '), isFalse);
      expect(p.errorMessage, '닉네임을 적어 주세요.');
      expect(p.isLoading, isFalse);

      expect(await p.blockUserByDisplayName(' 나 '), isFalse);
      expect(p.errorMessage, '내 닉네임은 차단할 수 없어요.');
      expect(p.isLoading, isFalse);
    });
  });

  group('손으로 적어 둔 곳이 없다', () {
    final source =
        File('lib/features/community/block/presentation/providers/block_provider.dart')
            .readAsLinesSync()
            .where((line) => !line.trimLeft().startsWith('//'))
            .join('\n');

    String body(String head) {
      final at = source.indexOf(head);
      expect(at, greaterThan(0), reason: '$head을 찾지 못했다');
      final ends = [
        source.indexOf('\n  Future<', at + head.length),
        source.indexOf('\n  AppUser?', at + head.length),
        source.indexOf('\n}', at + head.length),
      ].where((i) => i > 0);
      return source.substring(
          at, ends.isEmpty ? source.length : ends.reduce((a, b) => a < b ? a : b));
    }

    test('셋 다 감싸개와 로그인 검사를 쓴다', () {
      for (final head in [
        'Future<bool> blockUserByDisplayName(',
        'Future<bool> blockUserByUid(',
        'Future<bool> unblockUser(',
      ]) {
        final region = body(head);
        expect(region, contains('_requireSignedIn()'), reason: head);
        expect(region, contains('_guarded(() async {'), reason: head);
        // 제 손으로 로딩을 켜거나 끄면 안 된다.
        expect(region, isNot(contains('_isLoading = ')), reason: head);
        expect(region, isNot(contains('AppLogger.e(')), reason: head);
      }
    });

    test('감싸개는 한 곳이고 네 가지를 다 한다', () {
      expect('Future<bool> _guarded('.allMatches(source).length, 1);
      final region = body('Future<bool> _guarded(');
      expect(region, contains('_isLoading = true;'));
      expect(region, contains('_errorMessage = null;'));
      expect(region, contains('catch (e, st) {'));
      expect(region, contains('userErrorMessage(e, fallback: actionFailedMessage)'));
      expect(region, contains('} finally {'));
      expect(region, contains('_isLoading = false;'));
    });

    // 목록 불러오기는 일부러 다르다. 적는 말과 로그 꼬리표가 다르고 돌려주는
    // 것도 없다.
    test('목록 불러오기는 묶지 않았다', () {
      final region = body('Future<void> loadBlockedUsers(');
      expect(region, isNot(contains('_guarded(')));
      expect(region, contains("AppLogger.e('차단 목록 불러오기 실패'"));
      expect(region, contains("fallback: '차단 목록을 불러오지 못했어요.'"));
    });
  });

  // 목록 불러오기는 감싸개 밖이다(위 테스트). 그래서 실패 갈래도 따로 본다.
  // 깨지면 차단 목록 화면이 영영 돌거나, 영어 원문이 뜨거나, 보던 목록이
  // 사라진다(정리 잡 반복 553).
  test('목록 불러오기가 터지면 까닭을 적고 로딩을 끄고 보던 목록은 둔다', () async {
    final firestore = FakeFirebaseFirestore();
    await firestore
        .collection('profiles')
        .doc('u2')
        .set({'displayName': '친구', 'photoUrl': ''});
    final repository = _LoadFails(firestore);
    final p = provider(
        user: const AppUser(id: 'u1', blockedUserIds: ['u2']),
        repository: repository);

    await p.loadBlockedUsers();
    expect(p.blockedUsers.single.id, 'u2');

    repository.fail = true;
    await p.loadBlockedUsers();
    expect(p.errorMessage, '차단 목록을 불러오지 못했어요.');
    expect(p.errorMessage, isNot(contains('server unavailable')));
    expect(p.isLoading, isFalse);
    expect(p.blockedUsers.single.id, 'u2', reason: '보던 목록은 지우지 않는다');

    // 다시 되면 까닭을 지운다.
    repository.fail = false;
    await p.loadBlockedUsers();
    expect(p.errorMessage, isNull);
  });
}

/// [fail]일 때만 목록 불러오기가 터지는 저장소.
class _LoadFails extends BlockRepositoryImpl {
  _LoadFails(FakeFirebaseFirestore firestore)
      : super(FirebaseUserService(firestore: firestore));

  bool fail = false;

  @override
  Future<List<BlockedUser>> loadBlockedUsers(List<String> blockedUserIds) {
    if (fail) throw StateError('server unavailable');
    return super.loadBlockedUsers(blockedUserIds);
  }
}
