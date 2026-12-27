// 닉네임을 바꿀 때 **순서**가 맞는지(6차 반복 79).
//
// 전에는 ①Auth → ②옛 닉네임 읽기 → ③Firestore 순서였다. 두 가지가 틀어졌다.
//
// 하나. 옛 닉네임을 Auth를 바꾼 **뒤에** 읽으니, mergeAppUser가 Auth를 먼저
// 보므로 그때 읽은 이름이 이미 새 이름이었다. 그러면 updateUserDisplayName의
// oldNickname이 새 이름과 같아져 `oldNickname != newNickname` 가드에 걸리고
// **옛 선점이 해제되지 않는다.** isNicknameAvailable은 문서가 있는지만 보므로,
// 한번 버린 닉네임은 아무도 다시 쓸 수 없다(탈퇴 쪽에서 같은 결함을 고쳤다).
//
// 둘. Firestore가 막히면 Auth만 바뀐 채 남아, 나만 새 이름으로 보이고 남들은
// 옛 이름으로 본다.
//
// UserRepository는 FirebaseAuthService·FirebaseUserService를 **구체 타입으로**
// 받고, 그 둘은 기본값으로 FirebaseAuth.instance를 만든다. 가짜를 끼우려면
// Firebase를 띄워야 해서, 순서는 **원본을 읽어** 본다
// (functions/test/accountDeleteR2.test.mjs가 쓰는 것과 같은 방법).
//
// 실행: flutter test test/core/infrastructure/nickname_change_order_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/repositories/app_user_merge.dart';
import 'package:parrokit/data/models/user.dart';

void main() {
  // 이 전제가 깨지면 위 '하나'가 성립하지 않는다. 그래서 같이 못 박는다.
  group('앱이 보는 이름은 Auth가 이긴다', () {
    AppUser user(String name) => AppUser(id: 'u1', displayName: name);

    test('Auth 이름이 있으면 그것을 쓴다', () {
      final merged = mergeAppUser(
        uid: 'u1',
        authDisplayName: '새이름',
        server: user('옛이름'),
        local: user('더옛이름'),
      );
      expect(merged.displayName, '새이름');
    });

    test('Auth 이름이 없으면 서버 것을 쓴다', () {
      final merged = mergeAppUser(
        uid: 'u1',
        authDisplayName: null,
        server: user('옛이름'),
        local: user('더옛이름'),
      );
      expect(merged.displayName, '옛이름');
    });
  });

  group('바꾸는 순서', () {
    late String body;

    setUp(() {
      final source =
          File('lib/core/infrastructure/repositories/user_repository.dart')
              .readAsStringSync()
              .replaceAll(RegExp(r'\s+'), ' ');
      final at = source.indexOf('Future<void> updateDisplayName(');
      expect(at, greaterThan(0));
      // 다음 멤버 선언까지만 본다. 파일 전체에서 찾으면 다른 자리가 걸린다
      // (6차 반복 70·71·75에서 세 번 겪었다).
      final end = source.indexOf('Future<bool> isNicknameAvailable(', at);
      expect(end, greaterThan(at));
      body = source.substring(at, end);
    });

    test('옛 닉네임을 아무것도 바꾸기 전에 읽는다', () {
      final read = body.indexOf('getCurrentUser()');
      final firestore = body.indexOf('_firebaseUserService.updateUserDisplayName(');
      final auth = body.indexOf('_authService.updateDisplayName(');
      expect(read, greaterThan(0), reason: '옛 닉네임을 읽는 자리가 없다');
      expect(read, lessThan(firestore), reason: 'Firestore보다 뒤에서 읽는다');
      expect(read, lessThan(auth), reason: 'Auth보다 뒤에서 읽는다');
    });

    test('Auth를 맨 마지막에 바꾼다', () {
      final firestore = body.indexOf('_firebaseUserService.updateUserDisplayName(');
      final auth = body.indexOf('_authService.updateDisplayName(');
      expect(firestore, greaterThan(0));
      expect(auth, greaterThan(0));
      expect(firestore, lessThan(auth),
          reason: 'Auth가 먼저면, Firestore가 막힐 때 나만 새 이름으로 보인다');
    });

    test('미리 읽어 둔 이름을 옛 닉네임으로 넘긴다', () {
      // 넘기는 자리에서 다시 읽으면 Auth가 바꿔 놓은 값이 들어온다.
      expect(body, contains('oldNickname: previousNickname'));
      final assign = body.indexOf('previousNickname =');
      final pass = body.indexOf('oldNickname: previousNickname');
      expect(assign, greaterThan(0));
      expect(assign, lessThan(pass));
    });
  });

  // 프사도 같은 순서여야 한다(6차 반복 80). 닉네임만 고치고 사진을 두면
  // 'Auth 먼저'가 한 자리에 남는다 - 이 리포가 자주 겪는 '셋 중 하나만' 꼴이다.
  test('프사도 Auth를 맨 마지막에 바꾼다', () {
    final source =
        File('lib/core/infrastructure/repositories/user_repository.dart')
            .readAsStringSync()
            .replaceAll(RegExp(r'\s+'), ' ');
    final at = source.indexOf('Future<void> updatePhotoUrl(');
    expect(at, greaterThan(0));
    final end = source.indexOf('Future<void> exchangeCurrency(', at);
    expect(end, greaterThan(at));
    final body = source.substring(at, end);

    final firestore = body.indexOf('_firebaseUserService.updateUserPhoto(');
    final auth = body.indexOf('_authService.updatePhotoUrl(');
    expect(firestore, greaterThan(0));
    expect(auth, greaterThan(0));
    expect(firestore, lessThan(auth),
        reason: 'Auth가 먼저면, Firestore가 막힐 때 나만 새 사진으로 보인다');
  });

  // 해제가 실제로 일어나는지는 서비스 쪽 트랜잭션이 맡는다. 가드만 확인한다.
  test('옛 선점을 지우는 자리가 그대로 있다', () {
    final service = File(
            'lib/core/infrastructure/services/firebase/firebase_user_service.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    final at = service.indexOf('Future<void> updateUserDisplayName(');
    expect(at, greaterThan(0));
    final body = service.substring(at, service.indexOf('Future<void> blockUser(', at));
    expect(body, contains('oldNickname != newNickname'));
    // 내가 선점한 것인지 읽어 본 뒤에만 지운다(손님 눈 목록 31 '느2').
    expect(body, contains('ownsOldNickname'));
    expect(body, contains('transaction.delete(oldNickRef)'));
  });
}
