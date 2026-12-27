// 모델 넷이 시각을 **저마다 다르게** 읽는다(정리 잡 반복 110).
//
// `_parseDateTime`이 다섯 파일에 있다. 다섯 벌인데 **하나도 같지 않다.**
//
// | 모델 | `Z` 붙은 글(UTC) | Firestore `Timestamp` | ms 숫자 |
// | --- | --- | --- | --- |
// | post | `toLocal()`로 맞춘다 | **못 읽는다(null)** | 읽는다 |
// | community_notification | 안 맞춘다 | 읽는다 | 읽는다 |
// | comment | `toLocal()`로 맞춘다 | **못 읽는다(null)** | 읽는다 |
// | user | 안 맞춘다 | **못 읽는다(null)** | 읽는다 |
// | video_generation | 안 맞춘다 | **못 읽는다(null)** | **못 읽는다(null)** |
//
// 다섯째(`video_generation_models.dart`)는 가드가 찾아냈다. 4줄 창으로는
// 안 걸렸다 - 글 갈래를 `value.isNotEmpty`로 한 줄 더 보기 때문이다.
//
// 서버가 둘 다 쓴다. `questionInput.ts`·`questions.ts`는 `toISOString()`으로
// **Z 붙은 글**을 쓰고, `communityNotifications.ts`는 글 문서에
// `admin.firestore.Timestamp.now()`를 쓴다.
//
// **이 테스트는 지금 동작을 그대로 적어 둔다.** 넷 중 하나를 건드리면 여기서
// 잡힌다.
//
// 글과 댓글은 시간대 없는 옛 글을 **한국 시각**으로 읽는다(`parseKstStamp`,
// 손님 눈 목록 32 '즈2', 12-26). 다른 셋은 그 폰의 시각으로 읽는다.
//
// 실행: flutter test test/data/models/parsed_time_test.dart
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/notification/data/models/community_notification_model.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';

void main() {
  // 2026-12-01 00:00 UTC = 한국 09:00.
  const utcText = '2026-12-01T00:00:00.000Z';
  const naiveText = '2026-12-01T00:00:00.000';
  final epochMs = DateTime.utc(2026, 12, 1).millisecondsSinceEpoch;

  group('넷 다 하는 것', () {
    test('없으면 null, 시간대 없는 글은 그대로 읽는다', () {
      expect(Comment.fromJson({'createdAt': null}).createdAt, isNull);
      expect(Post.fromJson({'createdAt': null}).createdAt, isNull);
      expect(AppUser.fromJson({'id': 'u1', 'createdAt': null}).createdAt, isNull);
      expect(
          CommunityNotificationModel.fromJson(id: 'n1', json: {'readAt': null})
              .readAt,
          isNull);

      final local = DateTime.parse(naiveText);
      final korean = DateTime.parse('$naiveText+09:00').toLocal();
      expect(Comment.fromJson({'createdAt': naiveText}).createdAt, korean);
      expect(Post.fromJson({'createdAt': naiveText}).createdAt, korean);
      expect(AppUser.fromJson({'id': 'u1', 'createdAt': naiveText}).createdAt, local);
    });

    // ms 기준 숫자도 받는다.
    test('숫자는 ms 기준으로 읽는다', () {
      final from = DateTime.fromMillisecondsSinceEpoch(epochMs);
      expect(Comment.fromJson({'createdAt': epochMs}).createdAt, from);
      expect(Post.fromJson({'createdAt': epochMs}).createdAt, from);
      expect(AppUser.fromJson({'id': 'u1', 'createdAt': epochMs}).createdAt, from);
      expect(
          CommunityNotificationModel.fromJson(
                  id: 'n1', json: {'readAt': epochMs})
              .readAt,
          from);
    });
  });

  group('넷이 갈리는 것 — 지금 동작을 적어 둔다', () {
    // 서버가 Z 붙은 글을 쓴다(questionInput.ts, questions.ts).
    test('Z 붙은 글을 글과 댓글만 현지 시각으로 맞춘다', () {
      for (final at in [
        Post.fromJson({'createdAt': utcText}).createdAt!,
        Comment.fromJson({'createdAt': utcText}).createdAt!,
      ]) {
        expect(at.isUtc, isFalse);
        expect(at, DateTime.parse(utcText).toLocal());
      }

      // 나머지는 UTC 그대로 들고 있다. 화면이 그대로 적으면 아홉 시간
      // 어긋난다(한국).
      expect(AppUser.fromJson({'id': 'u1', 'createdAt': utcText}).createdAt!.isUtc, isTrue);
      expect(
          CommunityNotificationModel.fromJson(
                  id: 'n1', json: {'readAt': utcText})
              .readAt!
              .isUtc,
          isTrue);
    });

    // 서버가 글 문서에 Timestamp를 쓴다(communityNotifications.ts의
    // updatedAt·voteEndNotificationSentAt).
    test('Firestore Timestamp는 알림 모델만 읽는다', () {
      final stamp = Timestamp.fromMillisecondsSinceEpoch(epochMs);

      expect(
          CommunityNotificationModel.fromJson(
                  id: 'n1', json: {'readAt': stamp})
              .readAt,
          stamp.toDate());

      // 나머지 셋은 null로 떨어진다 - 시각을 모르는 것으로 보인다.
      expect(Comment.fromJson({'createdAt': stamp}).createdAt, isNull);
      expect(Post.fromJson({'updatedAt': stamp}).updatedAt, isNull);
      expect(AppUser.fromJson({'id': 'u1', 'createdAt': stamp}).createdAt, isNull);
    });

    // 다섯째는 ms 숫자도 못 읽는다. 영상 기록은 서버가 글로 쓰므로 지금은
    // 문제가 안 나지만, 표의 한 칸이므로 적어 둔다.
    test('영상 기록은 숫자를 안 읽는다', () {
      expect(
          VideoGenerationRecord.fromMap({'createdAt': epochMs}).createdAt,
          isNull);
      expect(
          VideoGenerationRecord.fromMap({'createdAt': naiveText}).createdAt,
          DateTime.parse(naiveText));
      // 빈 글은 null이다(넷과 달리 한 줄 더 본다).
      expect(VideoGenerationRecord.fromMap({'createdAt': ''}).createdAt, isNull);
    });
  });

  // 다섯 벌이라는 것 자체를 적어 둔다. 하나를 지우거나 더하면 위 표를 다시
  // 재야 한다.
  test('시각을 읽는 자리가 다섯 곳이다', () {
    final owners = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file
            .readAsStringSync()
            .contains('static DateTime? _parseDateTime(dynamic value)'))
        .map((file) => file.path)
        .toList()
      ..sort();
    expect(owners, [
      'lib/data/models/comment.dart',
      'lib/data/models/post.dart',
      'lib/data/models/user.dart',
      'lib/features/community/notification/data/models/community_notification_model.dart',
      'lib/features/content-studio/video/domain/models/video_generation_models.dart',
    ]);
  });
}
