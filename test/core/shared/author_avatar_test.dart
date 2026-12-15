// 올린 사람 프로필 사진 위젯(5차 338).

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/author_profile.dart';
import 'package:parrokit/core/shared/widgets/author_avatar.dart';

Widget app(String authorId) =>
    MaterialApp(home: Scaffold(body: AuthorAvatar(authorId: authorId)));

/// 사진 주소를 테스트가 정한 때에 돌려주는 Firestore. 쓰는 길만 이름으로 받는다.
class _SlowFirestore implements FirebaseFirestore {
  // 위젯 테스트의 시간 안에서 만들어야 답을 준 뒤 이어지는 일이 그 안에서 돈다.
  Completer<DocumentSnapshot<Map<String, dynamic>>>? _answer;
  Completer<DocumentSnapshot<Map<String, dynamic>>> get answer =>
      _answer ??= Completer();
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _SlowCollection(this);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _SlowCollection implements CollectionReference<Map<String, dynamic>> {
  _SlowCollection(this.db);
  final _SlowFirestore db;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _SlowDoc(db);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _SlowDoc implements DocumentReference<Map<String, dynamic>> {
  _SlowDoc(this.db);
  final _SlowFirestore db;
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      db.answer.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _Snap implements DocumentSnapshot<Map<String, dynamic>> {
  @override
  Map<String, dynamic> data() => {'photoUrl': 'https://example.com/a.jpg'};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    AuthorProfiles.resetForTest();
    AuthorProfiles.firestore = FakeFirebaseFirestore();
  });

  tearDown(AuthorProfiles.resetForTest);

  testWidgets('사진이 없으면 사람 아이콘을 보여 준다', (tester) async {
    await tester.pumpWidget(app('mina'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets('사진이 있으면 읽어 오고, 못 내려받으면 아이콘으로 돌아간다', (tester) async {
    await (AuthorProfiles.firestore!)
        .collection('profiles')
        .doc('mina')
        .set({'photoUrl': 'https://example.com/mina.jpg'});

    await tester.pumpWidget(app('mina'));
    await tester.pumpAndSettle();

    // 위젯이 사진 주소를 읽어 와 그 주소로 내려받는다.
    expect(AuthorProfiles.cached('mina'), 'https://example.com/mina.jpg');
    expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .imageUrl,
        'https://example.com/mina.jpg');
    // 못 받는 동안에는 사람 아이콘이 자리를 지킨다.
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
  });

  testWidgets('프로필 사진을 바꾸면 그 자리도 바로 바뀐다', (tester) async {
    await tester.pumpWidget(app('me'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);

    // 사용자가 프로필 사진을 바꾸면 UserProvider가 이렇게 알려 준다.
    AuthorProfiles.remember('me', 'https://example.com/new.jpg');
    await tester.pump();

    expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .imageUrl,
        'https://example.com/new.jpg');
  });

  // 반복 693: 같음 검사 둘을 뒤집어도 통과했다.
  // - 같은 자리에서 올린 사람이 바뀌면 그 사람 사진으로 바꾼다(`old.authorId !=
  //   widget.authorId`). `==`면 앞 사람 사진이 뒤 사람 자리에 그대로 남는다
  // - 들고 있던 사진을 잊으면(`forget`) 다시 읽는다(`next == null`이면 읽기).
  //   `!=`면 잊은 자리가 아이콘으로 남고 새 사진을 안 읽는다
  testWidgets('같은 자리에서 사람이 바뀌면 그 사람 사진으로 바뀐다', (tester) async {
    AuthorProfiles.remember('a', 'https://example.com/a.jpg');
    AuthorProfiles.remember('b', null);
    final id = ValueNotifier('a');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ValueListenableBuilder<String>(
                valueListenable: id,
                builder: (_, v, __) => AuthorAvatar(authorId: v)))));
    await tester.pump();
    expect(find.byType(CachedNetworkImage), findsOneWidget);

    id.value = 'b';
    await tester.pumpAndSettle();
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
  });

  testWidgets('들고 있던 사진을 잊으면 다시 읽어 새 사진을 보인다', (tester) async {
    await (AuthorProfiles.firestore!)
        .collection('profiles')
        .doc('me')
        .set({'photoUrl': 'https://example.com/fresh.jpg'});
    AuthorProfiles.remember('me', 'https://example.com/old.jpg');
    await tester.pumpWidget(app('me'));
    await tester.pumpAndSettle();

    AuthorProfiles.forget('me');
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .imageUrl,
        'https://example.com/fresh.jpg');
  });

  test('사진을 지우면 들고 있던 값도 비운다', () {
    AuthorProfiles.remember('me', 'https://example.com/a.jpg');
    expect(AuthorProfiles.cached('me'), 'https://example.com/a.jpg');
    AuthorProfiles.remember('me', null);
    expect(AuthorProfiles.cached('me'), isNull);

    AuthorProfiles.remember('other', 'https://example.com/b.jpg');
    final before = AuthorProfiles.revision.value;
    AuthorProfiles.forget('other');
    expect(AuthorProfiles.cached('other'), isNull);
    expect(AuthorProfiles.revision.value, before + 1);
  });

  // 늦게 온 옛 답은 버린다. 읽는 동안 다른 사람으로 바뀌거나 화면에서 빠지면
  // 그 답을 그리지 않는다. 답이 늘 바로 와서 `!mounted || requested !=
  // widget.authorId`의 `||`를 `&&`로 바꿔도 통과했다(정리 잡 반복 647) -
  // 그러면 목록을 빨리 넘길 때 앞 사람 사진이 뒤 사람 자리에 그려지고, 빠진
  // 위젯에서 setState가 불린다.
  group('늦게 온 답', () {
    late _SlowFirestore slow;
    setUp(() {
      slow = _SlowFirestore();
      AuthorProfiles.firestore = slow;
      AuthorProfiles.remember('b', null);
    });

    testWidgets('읽는 동안 다른 사람으로 바뀌면 앞 사람 사진을 그리지 않는다', (tester) async {
      final id = ValueNotifier('a');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: ValueListenableBuilder<String>(
                  valueListenable: id,
                  builder: (_, v, __) => AuthorAvatar(authorId: v)))));
      id.value = 'b';
      await tester.pump();
      slow.answer.complete(_Snap());
      await tester.pumpAndSettle();
      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    });

    testWidgets('읽는 동안 화면에서 빠지면 아무것도 하지 않는다', (tester) async {
      await tester.pumpWidget(app('a'));
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      slow.answer.complete(_Snap());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
