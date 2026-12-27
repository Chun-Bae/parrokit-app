// 연습하는 자리 셋이 모두 같은 지급 길을 쓴다(5차 505).
//
// 자리마다 따로 크래커를 더하면 상한이 갈라진다. 한 자리만 빠뜨려도
// '연습하면 받는다'는 말이 어느 화면에서는 거짓이 된다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_reward.dart';

void main() {
  const sites = {
    '보관함 문장 창(따라 말하기)':
        'lib/features/collection/shell/presentation/widgets/sentence_collection_preview.dart',
    '홈 무대(따라 말하기)':
        'lib/features/home/dashboard/presentation/character_dashboard_screen.dart',
    '단어 복습':
        'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart',
  };

  String read(String path) => File(path)
      .readAsStringSync()
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  test('연습하는 자리 셋이 grantPracticeReward를 부른다', () {
    sites.forEach((name, path) {
      expect(read(path), contains('grantPracticeReward('), reason: name);
    });
  });

  test('화면이 크래커를 직접 더하지 않는다', () {
    // 상한을 거치지 않고 더하면 장부와 잔액이 어긋난다.
    sites.forEach((name, path) {
      expect(read(path).contains('addCrackers('), isFalse, reason: name);
    });
  });

  test('받은 수는 공용 글귀로 적는다', () {
    sites.forEach((name, path) {
      expect(read(path), contains('practiceRewardEarned('), reason: name);
    });
  });

  // 뽑기와 상한을 서버로 옮겼다(5차 568). 전에는 뽑기 표도 장부도 기기
  // 안에 있어서 마음먹으면 올릴 수 있었고, 크래커는 환전으로 패롯이 된다.
  test('지급은 서버에 청한다', () {
    final src = read('lib/core/state/practice_reward_grant.dart');
    expect(src, contains('practiceReward('));
    // 앱이 스스로 더하지 않는다.
    expect(src.contains('addCrackers('), isFalse);
    // 기기 장부로 상한을 지키지 않는다.
    expect(src.contains('PracticeRewardStore'), isFalse);
  });

  test('레벨 보따리도 서버에 청한다', () {
    final src = read('lib/core/state/parrot_level_grant.dart');
    expect(src, contains('levelReward('));
    expect(src.contains('addCrackers('), isFalse);
  });

  // 연습 숫자가 서버를 기다리지 않는다(5차).
  //
  // 전에는 홈이 크래커 뽑기(서버)를 먼저 기다리고 나서야 '오늘 목표'를
  // 올렸다. 서버가 쉬다 깨면 그 한 번이 15초 타임아웃까지 가고 레벨
  // 보따리까지 또 기다려서, 기기에 이미 적힌 연습이 30초쯤 0/5에
  // 머물렀다. 방금 한 것이 안 세어진 것처럼 보인다.
  test('홈은 적고 숫자부터 올린 뒤에 보상을 청한다', () {
    final src = read(sites['홈 무대(따라 말하기)']!);
    final body =
        src.substring(src.indexOf('Future<void> recordCompletedSentence'));
    final record = body.indexOf('PracticeCalendar.recordOne(');
    final paint = body.indexOf('practiceCounts = data.counts');
    final reward = body.indexOf('grantPracticeReward(');
    final bundle = body.indexOf('grantLevelRewards(');
    expect(record, greaterThan(-1));
    expect(paint, greaterThan(-1));
    expect(reward, greaterThan(-1));
    expect(bundle, greaterThan(-1));
    expect(record, lessThan(paint), reason: '적기가 먼저다');
    expect(paint, lessThan(reward), reason: '숫자가 크래커 뽑기보다 먼저다');
    expect(paint, lessThan(bundle), reason: '숫자가 레벨 보따리보다 먼저다');
    // 무대는 이 함수가 끝나야 다음 문장으로 넘어간다. 서버를 기다리면 완료를
    // 눌러도 몇 초를 같은 문장에 서 있는다(12-26).
    final end = body.indexOf('\n  }\n');
    expect(end, greaterThan(-1));
    expect(body.substring(0, end), contains('unawaited(_receiveRewards('));
    expect(end, lessThan(reward), reason: '서버에 청하는 것은 따로 돈다');
  });

  // 위 '화면이 크래커를 직접 더하지 않는다'는 **연습하는 자리 셋만** 본다.
  // 넷째 화면이 `addCrackers(`를 부르면 전에는 지나갔다 — **상한을 거치지
  // 않고 잔액을 올리는 길**이고, 크래커는 환전으로 패롯이 된다
  // (정리 잡 반복 134). 이제 `lib/` 전체를 본다.
  group('크래커를 더하는 길', () {
    /// 더하기 사슬. **까닭을 적어 둔다**(`audio_focus_guard_test` 꼴).
    const chain = {
      // 화면이 부르는 입구. 서버에 청하고 받은 잔액으로 갈아 끼운다.
      'lib/core/state/provider/user_provider.dart',
      // 서버를 부르고 캐시를 고친다.
      'lib/core/infrastructure/repositories/user_repository.dart',
      // 실제로 Firestore 트랜잭션을 돈다.
      'lib/core/infrastructure/services/firebase/firebase_user_service.dart',
      // 모델의 복사 도우미(잔액 숫자만 바꾼 AppUser를 만든다).
      'lib/data/models/user.dart',
    };

    test('더하는 자리가 그 사슬뿐이다', () {
      final callers = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => read(file.path).contains('addCrackers('))
          .map((file) => file.path)
          .toSet();
      expect(callers.difference(chain), isEmpty,
          reason: '화면이 상한을 거치지 않고 잔액을 올리면 장부와 어긋난다. '
              'grantPracticeReward를 쓴다');
    });

    test('사슬에 적어 둔 파일은 실제로 있다', () {
      for (final path in chain) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    });

    // 연습 보상을 청하는 자리도 셋뿐이다. 넷째가 생기면 위 `sites`에 적어
    // 상한·글귀 검사까지 함께 받게 한다.
    test('연습 보상을 청하는 자리가 셋뿐이다', () {
      final callers = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => read(file.path).contains('grantPracticeReward('))
          .map((file) => file.path)
          .toSet()
        // 만드는 자리는 뺀다.
        ..remove('lib/core/state/practice_reward_grant.dart');
      expect(callers, sites.values.toSet());
    });
  });

  test('상한 글귀는 한 곳에서만 만든다', () {
    // 화면이 각자 '하루 300개'라고 적으면 숫자를 고칠 때 갈라진다.
    for (final path in sites.values) {
      final src = read(path);
      expect(src.contains('$rewardDailyCap개'), isFalse, reason: path);
      expect(src.contains('$rewardWeeklyCap'), isFalse, reason: path);
    }
    expect(practiceRewardCapSummary, contains('$rewardDailyCap'));
  });
}
