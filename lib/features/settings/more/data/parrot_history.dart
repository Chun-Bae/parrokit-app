import 'package:cloud_firestore/cloud_firestore.dart';

/// 패롯이 늘거나 준 일 하나.
class ParrotHistoryEntry {
  const ParrotHistoryEntry({
    required this.label,
    required this.amount,
    required this.at,
  });

  final String label;

  /// 늘면 양수, 줄면 음수. 구독 패롯과 보통 패롯을 합친 값이다.
  final int amount;
  final DateTime at;
}

/// 연습할 때마다 쌓이는 크래커 기록. 하루에 수십 개라 읽지 않는다.
const String _practiceReason = 'practice_reward';

/// 패롯이 오간 기록을 새것부터 돌려준다. 서버가 패롯·크래커를 바꿀 때마다 남기는
/// 장부(`functions/src/wallet.ts`)이고, 앱은 자기 것을 읽기만 한다.
///
/// 서버에만 묻는다. 받아 둔 것으로 답하면 인터넷이 없을 때 '기록이 없어요'라고
/// 잘못 말하게 된다.
Future<List<ParrotHistoryEntry>> loadParrotHistory(
  String uid, {
  FirebaseFirestore? firestore,
}) async {
  final snapshot = await (firestore ?? FirebaseFirestore.instance)
      .collection('users')
      .doc(uid)
      .collection('wallet_ledger')
      .where('reason', isNotEqualTo: _practiceReason)
      .get(const GetOptions(source: Source.server))
      .timeout(const Duration(seconds: 10));
  return [
    for (final doc in snapshot.docs)
      if (_entryOf(doc.data()) case final entry?) entry,
  ]..sort((a, b) => b.at.compareTo(a.at));
}

ParrotHistoryEntry? _entryOf(Map<String, dynamic> data) {
  int number(Object? value) => value is num ? value.toInt() : 0;
  final amount = number(data['parrots']) + number(data['subParrots']);
  final at = data['at'];
  // 크래커만 오간 것(질문 보상 등)은 패롯 기록이 아니다.
  if (amount == 0 || at is! Timestamp) return null;
  final meta = data['meta'];
  return ParrotHistoryEntry(
    label: parrotHistoryLabel(
      data['reason'],
      amount: amount,
      credits: meta is Map ? number(meta['credits']) : 0,
    ),
    amount: amount,
    at: at.toDate(),
  );
}

/// 장부의 까닭(`reason`)을 손님이 아는 말로 바꾼다. [credits]는 자동 채우기를
/// 몇 번 샀는지다.
String parrotHistoryLabel(
  Object? reason, {
  required int amount,
  int credits = 0,
}) =>
    switch (reason) {
      'coin_purchase' => '패롯 충전',
      'coin_refund' => '충전 환불',
      'ad_reward' => '광고 보상',
      'sub_grant' => '구독 패롯',
      'sub_expire' => '구독 패롯 기간 끝',
      'caption' => '자동 자막',
      'caption_refund' => '자동 자막 실패, 돌려받음',
      'tts' => '음성 만들기',
      'tts_refund' => '음성 만들기 실패, 돌려받음',
      'video' => '영상 만들기',
      'video_refund' => '영상 만들기 실패, 돌려받음',
      'assist_credits' => '뜻·발음·원문 생성 +$credits번',
      'example_credits' => '예문 생성 +$credits번',
      'exchange' => amount > 0 ? '크래커를 패롯으로 환전' : '패롯을 크래커로 환전',
      _ => '그 밖',
    };
