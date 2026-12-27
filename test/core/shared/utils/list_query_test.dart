// ignore_for_file: subtype_of_sealed_class
// 인터넷이 끊기면 Firestore의 get()은 오류 없이 빈 목록을 준다. 그것을 '없다'로
// 읽지 않는지(손님 눈 목록 28 '포2').
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/list_query.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';

typedef _Data = Map<String, dynamic>;

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.isFromCache);
  @override
  final bool isFromCache;
}

class _Doc extends Fake implements QueryDocumentSnapshot<_Data> {}

class _Snapshot extends Fake implements QuerySnapshot<_Data> {
  _Snapshot(this.docs, {required bool cached}) : metadata = _Metadata(cached);
  @override
  final List<QueryDocumentSnapshot<_Data>> docs;
  @override
  final SnapshotMetadata metadata;
}

class _Query extends Fake implements Query<_Data> {
  _Query(this.answer);
  final QuerySnapshot<_Data> answer;
  @override
  Future<QuerySnapshot<_Data>> get([GetOptions? options]) async => answer;
}

void main() {
  Future<int> read(List<QueryDocumentSnapshot<_Data>> docs,
          {required bool cached}) async =>
      (await _Query(_Snapshot(docs, cached: cached)).getList()).docs.length;

  test('서버가 없다고 하면 빈 목록이다', () async {
    expect(await read([], cached: false), 0);
  });

  test('기기에 남은 것이 있으면 그것을 보인다', () async {
    expect(await read([_Doc()], cached: true), 1);
  });

  test('기기에도 없으면 빈 목록이 아니라 인터넷이 끊긴 것이다', () async {
    await expectLater(
        read([], cached: true), throwsA(predicate((e) => looksOffline(e!))));
  });
}
