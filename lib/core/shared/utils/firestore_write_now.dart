import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';

/// 사람이 누르고 결과를 기다리는 쓰기. 서버에 닿지 못하면 **실패로 끝난다.**
///
/// `set`·`update`·배치는 인터넷이 없으면 기기에 쌓아 두고, 다시 이어질 때까지
/// 끝나지 않는다. 기다리는 화면은 영영 돌고 아무 말도 못 한다. 트랜잭션은 쌓아
/// 두지 않지만, 와이파이만 붙고 인터넷이 안 되면 30초를 기다린다(손님 눈 목록
/// 30 '푸2'·31 '후2', 12-26).
extension FirestoreWriteNow on FirebaseFirestore {
  Future<T> transactNow<T>(TransactionHandler<T> handler) =>
      runTransaction(handler, timeout: shortCallTimeout).timeout(
        shortCallTimeout,
        // 'network'가 들어 있어야 인터넷을 확인하라는 말로 바뀐다(looksOffline).
        onTimeout: () => throw TimeoutException('network', shortCallTimeout),
      );

  /// [data]에 적은 칸만 바꾼다. 문서가 없으면 만든다.
  Future<void> mergeNow(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> data,
  ) =>
      transactNow((transaction) async {
        final exists = (await transaction.get(ref)).exists;
        exists ? transaction.update(ref, data) : transaction.set(ref, data);
      });
}
