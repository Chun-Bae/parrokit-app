// 닉네임 바꾸기의 트랜잭션과 사진 바꾸기(정리 잡 반복 463).
//
// 닉네임은 `nicknames/{닉네임}` 문서로 주인을 적어 겹치지 않게 한다. 화면이
// 미리 비었는지 묻지만, 그 사이에 남이 같은 닉네임을 잡을 수 있어 트랜잭션
// 안에서 한 번 더 본다. 그 '남이 이미 쓴다' 갈래가 테스트로 돈 적이 없었다.
// 깨지면 남의 닉네임을 덮어써 둘이 같은 닉네임을 쓴다.
//
// 실행: flutter test test/core/infrastructure/services/firebase/firebase_user_service_nickname_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FirebaseUserService service;

  setUp(() async {
    firestore = FakeFirebaseFirestore();
    service = FirebaseUserService(firestore: firestore);
    await firestore.collection('users').doc('u1').set({'displayName': '옛이름'});
    await firestore.collection('nicknames').doc('옛이름').set({'uid': 'u1'});
  });

  Future<Map<String, dynamic>?> user() async =>
      (await firestore.collection('users').doc('u1').get()).data();
  Future<String?> ownerOf(String nickname) async =>
      (await firestore.collection('nicknames').doc(nickname).get())
          .data()?['uid'] as String?;

  test('남이 이미 쓰는 닉네임이면 던지고 아무것도 안 바꾼다', () async {
    await firestore.collection('nicknames').doc('인기이름').set({'uid': 'u2'});

    await expectLater(
        service.updateUserDisplayName(
            uid: 'u1', newNickname: '인기이름', oldNickname: '옛이름'),
        throwsA(isA<Exception>()
            .having((e) => '$e', 'message', contains('이미 사용 중인 닉네임이에요.'))));

    expect((await user())!['displayName'], '옛이름');
    expect(await ownerOf('인기이름'), 'u2', reason: '남의 것을 덮어쓰지 않는다');
    expect(await ownerOf('옛이름'), 'u1', reason: '내 옛 닉네임도 그대로');
  });

  test('내 닉네임을 그대로 다시 저장하는 것은 통과하고, 그것을 풀지 않는다', () async {
    await service.updateUserDisplayName(
        uid: 'u1', newNickname: '옛이름', oldNickname: '옛이름');

    expect((await user())!['displayName'], '옛이름');
    expect(await ownerOf('옛이름'), 'u1');
  });

  test('주인 칸이 없는 닉네임 문서는 막지 않는다(새로 잡는다)', () async {
    await firestore.collection('nicknames').doc('빈문서').set({'note': 'x'});

    await service.updateUserDisplayName(
        uid: 'u1', newNickname: '빈문서', oldNickname: '옛이름');

    expect(await ownerOf('빈문서'), 'u1');
    expect(await ownerOf('옛이름'), isNull, reason: '옛 닉네임은 푼다');
  });

  // 구글·카카오가 준 이름으로 들어온 사람은 그 이름을 선점한 적이 없다. 규칙은
  // 없는 문서나 남의 문서를 지우는 것을 거절하므로(test_rules의 '닉네임'), 지우려
  // 들면 저장이 통째로 막힌다(손님 눈 목록 31 '느2').
  test('선점한 적 없는 옛 이름은 지우려 하지 않는다', () async {
    await service.updateUserDisplayName(
        uid: 'u1', newNickname: '새이름', oldNickname: '구글이름');

    expect((await user())!['displayName'], '새이름');
    expect(await ownerOf('새이름'), 'u1');
  });

  test('남이 선점한 옛 이름은 그대로 둔다', () async {
    await firestore.collection('nicknames').doc('김민수').set({'uid': 'u2'});

    await service.updateUserDisplayName(
        uid: 'u1', newNickname: '새이름', oldNickname: '김민수');

    expect((await user())!['displayName'], '새이름');
    expect(await ownerOf('김민수'), 'u2', reason: '남의 선점을 풀면 안 된다');
  });

  for (final old in ['김민수/영업팀', '.', '..', '__나__']) {
    test("문서로 둘 수 없는 옛 이름('$old')이어도 바꿀 수 있다", () async {
      await service.updateUserDisplayName(
          uid: 'u1', newNickname: '새이름', oldNickname: old);
      expect((await user())!['displayName'], '새이름');

      // 풀 것이 없으니 그냥 지나간다.
      await service.releaseNickname(uid: 'u1', nickname: old);
    });
  }

  test('새 닉네임이 비었으면 아무것도 안 한다', () async {
    await service.updateUserDisplayName(
        uid: 'u1', newNickname: '', oldNickname: '옛이름');
    await service.updateUserDisplayName(
        uid: 'u1', newNickname: null, oldNickname: '옛이름');

    expect((await user())!['displayName'], '옛이름');
    expect(await ownerOf('옛이름'), 'u1');
  });

  test('사진 바꾸기는 그 사람 문서의 사진 칸만 바꾼다(지우기는 null)', () async {
    await service.updateUserPhoto(uid: 'u1', photoUrl: 'https://p/1.jpg');
    expect((await user())!['photoUrl'], 'https://p/1.jpg');
    expect((await user())!['displayName'], '옛이름');

    await service.updateUserPhoto(uid: 'u1', photoUrl: null);
    expect((await user())!.containsKey('photoUrl'), isTrue);
    expect((await user())!['photoUrl'], isNull);
  });
}
