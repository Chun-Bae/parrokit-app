import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';

/// 폰 시계가 틀린 사람도 커뮤니티에서는 진짜 시각을 쓰게 한다(손님 눈 목록 32
/// '즈2', 12-26).
///
/// 글과 댓글의 시각을 폰 시계로 적어서, 시계가 하루 빠른 사람의 글이 하루 내내
/// 모두의 목록 맨 위에 있었다. 하루 느리면 올리자마자 '1일 전'으로 묻혔다. 오늘
/// 공유 횟수를 적는 문서 이름도 날짜라, 하루만 틀려도 규칙에 막혀 문장을 아예
/// 공유하지 못했다.
///
/// 서버가 답에 붙이는 시각(`Date`)과 폰 시계의 차이를 적어 두고 더한다.
Duration _gap = Duration.zero;
DateTime? _syncedAt;

/// 이만큼까지는 맞는 시계로 본다. `Date`는 초까지만 있고 오가는 시간도 든다.
const Duration _tolerance = Duration(minutes: 2);

/// 한번 잰 차이를 이만큼 믿는다. 폰 시계를 바꾸면 그 사이라도 다시 잰다.
const Duration _fresh = Duration(minutes: 10);

/// 지금(서버 기준). 아직 못 쟀으면 폰 시계 그대로다.
DateTime serverNow() => newDayClock().add(_gap);

/// 서버와의 차이를 재고 [serverNow]를 돌려준다. 못 재면 아는 만큼으로 답한다.
Future<DateTime> syncServerClock() async {
  final since = _syncedAt == null ? null : newDayClock().difference(_syncedAt!);
  if (since != null && !since.isNegative && since < _fresh) return serverNow();
  final server = await serverDateLookup();
  if (server != null) {
    final phone = newDayClock();
    final gap = server.difference(phone);
    _gap = gap.abs() <= _tolerance ? Duration.zero : gap;
    _syncedAt = phone;
  }
  return serverNow();
}

/// 서버 시각을 묻는 길. 못 물으면 null. 테스트에서 바꿔 끼운다.
@visibleForTesting
Future<DateTime?> Function() serverDateLookup = _lookup;

@visibleForTesting
void resetServerClock() {
  _gap = Duration.zero;
  _syncedAt = null;
  serverDateLookup = _lookup;
}

Future<DateTime?> _lookup() async {
  // 자동 테스트는 인터넷에 나가지 않는다.
  if (Platform.environment.containsKey('FLUTTER_TEST')) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
  try {
    // 앱이 이미 쓰는 서버다. 답의 내용은 보지 않고 머리의 시각만 읽는다.
    final request =
        await client.headUrl(Uri.https('firestore.googleapis.com', '/'));
    final response = await request.close().timeout(const Duration(seconds: 2));
    return response.headers.date;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
