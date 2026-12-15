// 모든 테스트 파일이 돌기 전에 한 번 거치는 자리(flutter test가 찾아 부른다).

import 'dart:async';

import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // 커뮤니티 약속(2026-12-15)은 이미 동의한 계정으로 본다. 글쓰기·댓글·문장
  // 공유 테스트마다 동의 창이 끼면 보려던 것에 닿지 못한다. 동의 창과 그
  // 기억은 community_write_gate_test.dart가 따로 본다.
  CommunityTermsStore.debugOverride = CommunityTermsStore.acceptedForTests();
  await testMain();
}
