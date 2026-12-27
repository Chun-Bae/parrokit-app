// 연습 보상과 레벨 보따리를 받아 오는 길(정리 잡 반복 333).
//
// `practice_reward_grant.dart`·`parrot_level_grant.dart`는 화면 셋이 크래커를
// 받을 때 거치는 자리인데, 테스트는 글자만 봤고(wiring) 실제로는 거의 돌지
// 않았다(14줄 중 11줄, 7줄 중 7줄이 안 돌았다). 크래커는 환전하면 패롯이 된다.
// 깨지면 조용하다 - 로그인 안 한 사람 몫으로 서버를 부르거나, 레벨을 잘못 보내
// 하루 상한이 틀리거나, 화면이 "300까지"라고 틀린 상한을 적는다.
//
// 실행: flutter test test/core/state/reward_grant_test.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_reminder.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/reward_service.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/state/parrot_level_grant.dart';
import 'package:parrokit/core/state/practice_reward_grant.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 서버를 부르지 않고 받은 레벨만 적는 가짜.
class _Service extends RewardService {
  RewardGrant practice = const RewardGrant(crackers: 0);
  int levelCrackers = 0;
  final practiceLevels = <int>[];
  final levelLevels = <int>[];

  @override
  Future<RewardGrant> practiceReward(
      {required int level, String? requestId}) async {
    practiceLevels.add(level);
    return practice;
  }

  @override
  Future<int> levelReward({required int level}) async {
    levelLevels.add(level);
    return levelCrackers;
  }
}

class _User extends ChangeNotifier implements UserProvider {
  _User(this.user);
  final AppUser? user;

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const me = 'me';
  late _Service service;

  /// Lv.4가 되는 XP. 레벨 식이 바뀌어도 같이 따라가게 식으로 구한다.
  final xpForLevel4 = cumulativeXpFor(4);

  setUp(() {
    service = _Service();
    SharedPreferences.setMockInitialValues({parrotXpKey(me): xpForLevel4});
  });

  /// 잔액을 들고 있는 쪽([user])을 위에 두고 화면 하나를 띄운다.
  /// [withProvider]가 거짓이면 그런 쪽이 아예 없다.
  Future<BuildContext> open(WidgetTester tester,
      {AppUser? user, bool withProvider = true}) async {
    late BuildContext context;
    final screen = Builder(builder: (c) {
      context = c;
      return const SizedBox();
    });
    await tester.pumpWidget(withProvider
        ? ChangeNotifierProvider<UserProvider>.value(
            value: _User(user), child: screen)
        : screen);
    return context;
  }

  const signedIn = AppUser(id: 'u1');

  test('테스트가 쓰는 XP는 Lv.4다', () {
    expect(levelForXp(xpForLevel4), 4);
    expect(rewardDailyCapFor(4), greaterThan(rewardDailyCap),
        reason: '레벨 1과 다른 상한이어야 레벨을 잘못 보낸 것이 드러난다');
  });

  group('연습 보상', () {
    testWidgets('잔액을 들고 있는 쪽이 없으면 서버를 부르지 않고 빈손으로 온다', (tester) async {
      final context = await open(tester, withProvider: false);
      final grant = await tester
          .runAsync(() => grantPracticeReward(context, me, service: service));
      expect(grant!.isEmpty, isTrue);
      expect(service.practiceLevels, isEmpty);
    });

    testWidgets('로그인하지 않았으면 서버를 부르지 않는다', (tester) async {
      final context = await open(tester);
      final grant = await tester
          .runAsync(() => grantPracticeReward(context, me, service: service));
      expect(grant!.isEmpty, isTrue);
      expect(service.practiceLevels, isEmpty);
    });

    testWidgets('서버에 닿지 못했으면 그렇다고 넘긴다', (tester) async {
      service.practice = const RewardGrant(crackers: 0, failed: true);
      final context = await open(tester, user: signedIn);
      final grant = await tester
          .runAsync(() => grantPracticeReward(context, me, service: service));
      expect(grant!.failed, isTrue);
    });

    testWidgets('기기에 쌓인 XP의 레벨을 보내고, 받은 것에 그 레벨의 하루 상한을 붙인다', (tester) async {
      service.practice =
          const RewardGrant(crackers: 40, rolled: 55, cap: RewardCap.week);
      final context = await open(tester, user: signedIn);

      final grant = await tester
          .runAsync(() => grantPracticeReward(context, me, service: service));

      expect(service.practiceLevels, [4]);
      expect(grant!.crackers, 40);
      expect(grant.rolled, 55);
      expect(grant.cap, RewardCap.week);
      // 서버는 받은 레벨로 상한을 정한다. 화면 글귀도 같은 값을 써야 한다.
      expect(grant.dailyCap, rewardDailyCapFor(4));
    });

    testWidgets('쌓인 XP가 없으면 Lv.1로 보내고 기본 상한을 붙인다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      service.practice = const RewardGrant(crackers: 10, rolled: 10);
      final context = await open(tester, user: signedIn);

      final grant = await tester
          .runAsync(() => grantPracticeReward(context, me, service: service));

      expect(service.practiceLevels, [1]);
      expect(grant!.dailyCap, rewardDailyCap);
    });

    testWidgets('다른 계정의 XP로 세지 않는다', (tester) async {
      service.practice = const RewardGrant(crackers: 10, rolled: 10);
      final context = await open(tester, user: signedIn);
      await tester.runAsync(
          () => grantPracticeReward(context, 'someone-else', service: service));
      expect(service.practiceLevels, [1]);
    });

    testWidgets('서버가 아무것도 안 줘도 그 레벨의 상한은 붙여 돌려준다', (tester) async {
      service.practice = const RewardGrant(crackers: 0, cap: RewardCap.day);
      final context = await open(tester, user: signedIn);

      final grant = await tester
          .runAsync(() => grantPracticeReward(context, me, service: service));

      expect(grant!.isEmpty, isTrue);
      expect(grant.cap, RewardCap.day);
      expect(grant.dailyCap, rewardDailyCapFor(4));
    });
  });

  // 오늘 받을 것을 다 받았으면 오늘 남은 알림은 지킬 수 없는 약속이다
  // ("따라 말하면 크래커를 받아요"). 그 자리에서 알림을 다시 깔아 오늘치를
  // 뺀다(5차 505). 다시 깔면 적어 둔 알림 문장 목록이 새로 적힌다.
  group('오늘 상한을 채웠을 때의 연습 알림', () {
    Future<List<String>?> linesAfter(
        WidgetTester tester, RewardGrant from) async {
      SharedPreferences.setMockInitialValues({
        parrotXpKey(me): xpForLevel4,
        PracticeReminder.enabledKey: true,
      });
      service.practice = from;
      final context = await open(tester, user: signedIn);
      return tester.runAsync<List<String>?>(() async {
        // 문장이 하나도 없는 사람의 알림은 적어 둔 문장을 지운다.
        await MySentenceStore.add(me, language: '영어', text: '적어 둔 문장');
        await PracticeReminder.saveLines(['적어 둔 문장']);
        await grantPracticeReward(context, me, service: service);
        return PracticeReminder.loadLines();
      });
    }

    testWidgets('오늘 상한에 걸려 받았으면 알림을 다시 깐다', (tester) async {
      final lines = await linesAfter(tester,
          const RewardGrant(crackers: 20, rolled: 50, cap: RewardCap.day));
      expect(lines, isNot(['적어 둔 문장']));
      expect(lines!.toSet(), {'적어 둔 문장'}, reason: '같은 문장으로 날마다 다시 깐다');
    });

    for (final cap in [RewardCap.week, RewardCap.month, null]) {
      testWidgets('${cap?.label ?? '상한 없이'} 받았으면 알림을 건드리지 않는다', (tester) async {
        final lines = await linesAfter(
            tester, RewardGrant(crackers: 20, rolled: 50, cap: cap));
        expect(lines, ['적어 둔 문장']);
      });
    }

    // 지금 동작: 오늘 상한에 걸렸어도 받은 것이 0이면 알림을 다시 깔지 않는다.
    // (직전 연습이 상한을 '딱 맞게' 채웠다면 그때는 걸렸다는 표시가 없다.)
    testWidgets('지금 동작: 받은 것이 0이면 오늘 상한이어도 알림은 그대로다', (tester) async {
      final lines = await linesAfter(
          tester, const RewardGrant(crackers: 0, cap: RewardCap.day));
      expect(lines, ['적어 둔 문장']);
    });
  });

  group('레벨 보따리', () {
    testWidgets('기기에 쌓인 XP의 레벨을 보내고 받은 크래커를 돌려준다', (tester) async {
      service.levelCrackers = 700;
      final context = await open(tester, user: signedIn);
      final got = await tester
          .runAsync(() => grantLevelRewards(context, me, service: service));
      expect(got, 700);
      expect(service.levelLevels, [4]);
    });

    testWidgets('잔액을 들고 있는 쪽이 없으면 서버를 부르지 않는다', (tester) async {
      service.levelCrackers = 700;
      final context = await open(tester, withProvider: false);
      final got = await tester
          .runAsync(() => grantLevelRewards(context, me, service: service));
      expect(got, 0);
      expect(service.levelLevels, isEmpty);
    });

    testWidgets('로그인하지 않았으면 서버를 부르지 않는다', (tester) async {
      service.levelCrackers = 700;
      final context = await open(tester);
      final got = await tester
          .runAsync(() => grantLevelRewards(context, me, service: service));
      expect(got, 0);
      expect(service.levelLevels, isEmpty);
    });

    // 연습을 마치고 화면이 이미 닫혔을 때다.
    testWidgets('화면이 이미 닫혔으면 서버를 부르지 않는다', (tester) async {
      service.levelCrackers = 700;
      final context = await open(tester, user: signedIn);
      await tester.pumpWidget(const SizedBox());
      expect(context.mounted, isFalse);

      final got = await tester
          .runAsync(() => grantLevelRewards(context, me, service: service));
      expect(got, 0);
      expect(service.levelLevels, isEmpty);
    });
  });
}
