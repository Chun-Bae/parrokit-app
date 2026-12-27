import 'package:cloud_firestore/cloud_firestore.dart';

/// 화면에 보일 목록을 읽는 길.
extension ListQuery<T> on Query<T> {
  /// [get]은 인터넷이 끊기면 오류 없이 기기에 남은 것만 준다. 남은 것이 없으면 빈
  /// 목록이라, 화면이 '아직 질문이 없어요'·'알림이 없어요'라고 거짓말을 했다(손님
  /// 눈 목록 28 '포2', 12-26 에뮬레이터). 그때는 못 읽은 것으로 친다.
  Future<QuerySnapshot<T>> getList() async {
    final snapshot = await get();
    if (snapshot.docs.isEmpty && snapshot.metadata.isFromCache) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'offline, and nothing saved on this device',
      );
    }
    return snapshot;
  }
}
