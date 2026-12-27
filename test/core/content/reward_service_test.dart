// 크래커 보상을 서버에서 받아 오는 길(정리 잡 반복 210, `reward_service` 미커버 28줄).
//
// 연습 보상은 '한 번 연습했다'와 레벨·요청 id만 보낸다 - 뽑기와 상한은 서버가 쥔다
// (5차 568). 레벨 보따리는 레벨만 보낸다(요청 id는 2026-12-02 뺐다 - 서버가 구간으로
// 키를 만든다). **둘 다 실패를 조용히 넘긴다** - 보상이 연습을 막으면 안 된다.
//
// 실행: flutter test test/core/content/reward_service_test.dart
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/reward_service.dart';

class _Functions extends Fake implements FirebaseFunctions {
  final sent = <String, Map<String, dynamic>>{};
  final answers = <String, Object>{};
  Object? error;

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _Callable(this, name);
}

class _Callable extends Fake implements HttpsCallable {
  _Callable(this.functions, this.name);
  final _Functions functions;
  final String name;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    functions.sent[name] = Map<String, dynamic>.from(parameters as Map);
    if (functions.error != null) throw functions.error!;
    return _Result<T>(functions.answers[name] as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

void main() {
  late _Functions functions;
  late RewardService service;

  setUp(() {
    functions = _Functions();
    service = RewardService(functions: functions);
  });

  group('연습 보상', () {
    test('레벨과 요청 id를 보내고 준 크래커·뽑은 액수·걸린 상한을 받는다', () async {
      functions.answers['grantPracticeReward'] = <Object?, Object?>{
        'crackers': 10,
        'rolled': 30,
        'cap': 'week',
      };
      final grant =
          await service.practiceReward(level: 4, requestId: 'rw_12345678');
      expect(functions.sent['grantPracticeReward'],
          {'level': 4, 'requestId': 'rw_12345678'});
      expect(grant.crackers, 10);
      expect(grant.rolled, 30);
      expect(grant.cap, RewardCap.week);
    });

    test('요청 id를 안 주면 새로 만든다(서버 꼴)', () async {
      functions.answers['grantPracticeReward'] = <Object?, Object?>{
        'crackers': 1
      };
      await service.practiceReward(level: 1);
      final id = functions.sent['grantPracticeReward']!['requestId'] as String;
      expect(RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id), isTrue);
      expect(id, startsWith('rw'));
    });

    test('칸이 없으면 0과 상한 없음', () async {
      functions.answers['grantPracticeReward'] = <Object?, Object?>{};
      final grant = await service.practiceReward(level: 1);
      expect(grant.crackers, 0);
      expect(grant.rolled, 0);
      expect(grant.cap, isNull);
      expect(grant.failed, isFalse);
    });

    test('실패해도 던지지 않고 0(연습을 막지 않는다)', () async {
      functions.error = Exception('down');
      final grant = await service.practiceReward(level: 1);
      expect(grant.crackers, 0);
      // 상한을 다 써서 0인 것과 갈라야 화면이 까닭을 말한다(12-25).
      expect(grant.failed, isTrue);
    });
  });

  group('레벨 보따리', () {
    test('레벨만 보내고 받은 크래커', () async {
      functions.answers['claimLevelReward'] = <Object?, Object?>{
        'crackers': 500
      };
      expect(await service.levelReward(level: 7), 500);
      expect(functions.sent['claimLevelReward'], {'level': 7});
    });

    test('실패해도 던지지 않고 0', () async {
      functions.error = Exception('down');
      expect(await service.levelReward(level: 7), 0);
    });

    // 받을 것이 없을 때 서버가 칸을 빼고 돌려줘도 0이어야 한다(정리 잡
    // 반복 842). 연습 보상만 이 경우를 봐서, 보따리 쪽 `?? 0`을 `?? 1`로
    // 바꿔도 통과했다 - 그러면 레벨이 오를 때마다 없는 크래커 1개를 받았다고 뜬다.
    test('칸이 없으면 0', () async {
      functions.answers['claimLevelReward'] = <Object?, Object?>{};
      expect(await service.levelReward(level: 7), 0);
    });
  });

  test('서버 상한 이름 옮기기, 모르면 null', () {
    expect(rewardCapFrom('day'), RewardCap.day);
    expect(rewardCapFrom('week'), RewardCap.week);
    expect(rewardCapFrom('month'), RewardCap.month);
    expect(rewardCapFrom('year'), isNull);
    expect(rewardCapFrom(null), isNull);
  });
}
