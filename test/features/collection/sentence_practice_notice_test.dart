// 문장 상세에서 따라 말하기를 마친 뒤의 알림(정리 잡 반복 824, `==`·`!=` 바꾸기).
//
// 알림은 '점수 · (단계가 오르면) 문장 단계가 올랐어요 · (오늘 몫을 다 채우면)
// 그렇다고 · (XP가 있으면) +XP · 기록했어요'로 붙는다. 이 알림을 보는 테스트가
// 없어서 `total != null && result.leveledTo != null`의 어느 쪽을 뒤집어도
// 통과했다 - 그러면 단계가 오르지 않아도 '올랐어요'가 붙거나, 올라도 안 붙는다.
//
// 실행: flutter test test/features/collection/sentence_practice_notice_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/reward_service.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:parrokit/core/state/practice_reward_grant.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', displayName: '앵무');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 답을 테스트가 주는 서버. 줄 때까지 기다리게 한다.
class _SlowReward extends RewardService {
  Completer<RewardGrant> answer = Completer();

  @override
  Future<RewardGrant> practiceReward({required int level, String? requestId}) =>
      answer.future;

  int bundle = 0;
  final List<int> levels = [];

  @override
  Future<int> levelReward({required int level}) async {
    levels.add(level);
    return bundle;
  }
}

void main() {
  testWidgets('첫 연습은 단계가 올랐다고, 다음은 안 붙이고, 오늘 몫을 채우면 그렇다고 알린다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    final repo =
        FirestoreSharedSentenceRepository(firestore: FakeFirebaseFirestore());
    await MySentenceStore.add('guest', language: '영어', text: 'Hello there!');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SentenceCollectionPreview(repository: repo))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();

    Future<String> practice() async {
      tester
          .widget<SpeechPracticeView>(
              find.byKey(const ValueKey('sentence-speech-practice')))
          .onComplete(1.0);
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      return tester.widget<Text>(find.textContaining('따라 말하기 완료').last).data!;
    }

    expect(await practice(), '따라 말하기 완료 · 100점 · 문장 단계가 올랐어요 · +4 XP · 기록했어요');
    expect(await practice(), '따라 말하기 완료 · 100점 · 기록했어요');
    expect(await practice(), '따라 말하기 완료 · 100점 · 오늘은 이 문장을 충분히 익혔어요 · 기록했어요');
  });

  // 전에는 서버 답을 기다린 뒤에야 완료를 알렸다. 인터넷이 끊기면 체크를 눌러도 10초
  // 넘게 아무 일이 없었고, 크래커를 못 받았다는 말도 없었다(손님 눈 목록 22 '자2').
  testWidgets('크래커를 기다리지 않고 완료를 알리고, 못 받으면 한 번만 말한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    final server = _SlowReward();
    debugRewardService = server;
    addTearDown(() => debugRewardService = null);
    await MySentenceStore.add('me', language: '영어', text: 'Hello there!');
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>(
      create: (_) => _User(),
      child: MaterialApp(
          home: Scaffold(
              body: SentenceCollectionPreview(
                  repository: FirestoreSharedSentenceRepository(
                      firestore: FakeFirebaseFirestore())))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 문장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello there!'));
    await tester.pumpAndSettle();

    Future<void> wait() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
    }

    Future<void> practice() async {
      server.answer = Completer();
      tester
          .widget<SpeechPracticeView>(
              find.byKey(const ValueKey('sentence-speech-practice')))
          .onComplete(1.0);
      await wait();
    }

    Future<void> reply(RewardGrant grant) async {
      server.answer.complete(grant);
      await wait();
    }

    const failed = RewardGrant(crackers: 0, failed: true);
    final missed = find.text(practiceRewardMissedMessage(some: false));
    final done = find.textContaining('따라 말하기 완료');

    await practice();
    expect(done, findsOneWidget, reason: '서버가 답하기 전이다');
    await reply(failed);
    expect(missed, findsOneWidget);

    await practice();
    await reply(failed);
    expect(missed, findsNothing, reason: '이미 말했다');
    expect(done, findsOneWidget);

    await practice();
    await reply(const RewardGrant(crackers: 30));
    expect(find.textContaining('기록했어요 · ${practiceRewardEarned(30)}'),
        findsOneWidget);

    await practice();
    await reply(failed);
    expect(missed, findsOneWidget, reason: '다시 받은 뒤 또 끊겼다');
    expect(server.levels, isEmpty, reason: '레벨이 안 올랐으면 묻지 않는다');

    // 다섯 번째로 오늘 목표(5)를 채운다. 여기까지 4 XP라 6을 더하면 10, 5를 미리
    // 얹어 두어 이번에 Lv.2(15)가 된다. 목표 XP도 레벨 알림도 보따리도 전에는
    // 홈에만 있었다(손님 눈 목록 27 '소2', 12-26).
    await addParrotXp('me', 5);
    server.bundle = 300;
    await practice();
    expect(
        find.textContaining(
            '$dailyGoalDoneText · +6 XP · ${parrotLevelUpText(2)}'),
        findsOneWidget);
    await reply(const RewardGrant(crackers: 3));
    expect(server.levels, [2]);
    expect(
        find.text('${parrotLevelUpText(2)} · ${levelBundleEarned(300)} · '
            '${practiceRewardEarned(3)}'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });
}
