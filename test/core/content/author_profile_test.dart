// 올린 사람 프로필 사진 읽기(5차 338, 사용자 요청).

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/author_profile.dart';

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    AuthorProfiles.resetForTest();
    firestore = FakeFirebaseFirestore();
    AuthorProfiles.firestore = firestore;
  });

  tearDown(AuthorProfiles.resetForTest);

  test('사진이 있으면 주소를 돌려주고 두 번째부터는 들고 있던 것을 쓴다', () async {
    await firestore
        .collection('profiles')
        .doc('mina')
        .set({'photoUrl': 'https://example.com/mina.jpg'});

    expect(
        await AuthorProfiles.photoUrl('mina'), 'https://example.com/mina.jpg');
    expect(AuthorProfiles.cached('mina'), 'https://example.com/mina.jpg');

    // 서버에서 지워도 들고 있던 값을 쓴다(앱을 켜 둔 동안).
    await firestore.collection('profiles').doc('mina').delete();
    expect(
        await AuthorProfiles.photoUrl('mina'), 'https://example.com/mina.jpg');
  });

  test('사진이 없거나 사람이 없으면 null', () async {
    await firestore.collection('profiles').doc('noPhoto').set({'photoUrl': ''});
    expect(await AuthorProfiles.photoUrl('noPhoto'), isNull);
    expect(await AuthorProfiles.photoUrl('없는사람'), isNull);
  });

  // 서버 사진 주소의 앞뒤 빈칸(정리 잡 반복 868). 위 테스트는 깨끗한 주소와 빈 글만
  // 넣어서 `.trim()`을 빼도 통과했다 - 그러면 빈칸만 든 주소가 '사진 있음'이 되어
  // 기본 얼굴 대신 못 읽는 그림을 그리고, 빈칸 붙은 주소로 사진을 부른다.
  test('사진 주소의 앞뒤 빈칸을 떼고, 빈칸뿐이면 사진이 없다', () async {
    await firestore
        .collection('profiles')
        .doc('spaced')
        .set({'photoUrl': '  https://example.com/a.jpg  '});
    await firestore
        .collection('profiles')
        .doc('blank')
        .set({'photoUrl': '   '});
    expect(await AuthorProfiles.photoUrl('spaced'), 'https://example.com/a.jpg');
    expect(await AuthorProfiles.photoUrl('blank'), isNull);
  });

  test('uid가 비어 있으면 읽지 않는다', () async {
    expect(await AuthorProfiles.photoUrl('  '), isNull);
    expect(AuthorProfiles.cached(''), isNull);
  });

  // uid·주소의 앞뒤 공백을 뗀다. 그 `trim` 넷을 하나씩 빼도 다 통과했다
  // (정리 잡 반복 573). 빠지면 같은 사람을 공백 때문에 다른 사람으로 들고,
  // 사진을 바꿔도 문장 쪽은 옛 사진이 남는다.
  group('앞뒤 공백', () {
    test('읽을 때 uid 공백을 떼고 같은 사람으로 든다', () async {
      await firestore
          .collection('profiles')
          .doc('mina')
          .set({'photoUrl': 'https://example.com/mina.jpg'});
      expect(await AuthorProfiles.photoUrl(' mina '),
          'https://example.com/mina.jpg');
      expect(AuthorProfiles.cached('mina'), 'https://example.com/mina.jpg');
    });

    test('기억할 때 uid·주소 공백을 떼고, 공백뿐인 주소는 없음으로', () {
      AuthorProfiles.remember(' mina ', ' https://example.com/new.jpg ');
      expect(AuthorProfiles.cached('mina'), 'https://example.com/new.jpg');

      AuthorProfiles.remember('mina', '   ');
      expect(AuthorProfiles.cached('mina'), isNull);
    });

    test('잊을 때도 uid 공백을 떼고 다시 읽게 알린다', () {
      AuthorProfiles.remember('mina', 'https://example.com/a.jpg');
      final before = AuthorProfiles.revision.value;
      AuthorProfiles.forget(' mina ');
      expect(AuthorProfiles.revision.value, before + 1);
      expect(AuthorProfiles.cached('mina'), isNull);
    });
  });
}
