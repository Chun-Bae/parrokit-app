// 닉네임 쿨타임 날수를 한 곳에서만 적는지(6차 반복 85).
//
// 전에는 `30`이 **한 파일에 일곱 자리** 있었다 - 쿨타임을 재는 두 자리
// (`diff.inDays < 30`, `_remainingDays = 30 - diff.inDays`)와 글귀 다섯 자리.
//
// 한쪽만 고치면 **'30일에 한 번'이라 적어 두고 14일에 풀리거나**, 반대로
// 적힌 날이 지나도 안 풀린다. **서버·규칙은 이 쿨타임을 보지 않으므로**
// (firestore.rules와 functions/src에 lastNicknameChangedAt 검사가 없다)
// 앱의 이 숫자가 유일한 기준이다.
//
// 실행: flutter test test/features/settings/nickname_cooldown_days_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/settings/more/presentation/profile_edit_screen.dart';

void main() {
  late String source;

  setUp(() {
    source =
        File('lib/features/settings/more/presentation/profile_edit_screen.dart')
            .readAsStringSync();
  });

  test('글귀가 상수에서 나온다', () {
    expect(nicknameCooldownRule, contains('$nicknameChangeCooldownDays일'));
    expect(nicknameCooldownNote(3), startsWith(nicknameCooldownRule));
    expect(nicknameCooldownNote(1), startsWith(nicknameCooldownRule));
    expect(
        profileSaveBlockedReason(
          hasChanges: true,
          hasNicknameChanged: true,
          canChangeNickname: false,
        ),
        nicknameCooldownRule);
    expect(nicknameReadyNote(DateTime(2026, 11, 30), DateTime(2026, 5, 27)),
        contains('$nicknameChangeCooldownDays일 동안'));
  });

  // 쿨타임을 재는 자리도 같은 상수를 봐야 한다. 글귀만 상수로 바꾸고 로직에
  // 숫자를 두면, 적힌 날과 풀리는 날이 갈린다.
  test('쿨타임을 재는 자리도 상수를 본다', () {
    expect(source, contains('diff.inDays < nicknameChangeCooldownDays'));
    expect(source,
        contains('_remainingDays = nicknameChangeCooldownDays - diff.inDays'));
  });

  // 실행되는 코드에 숫자가 하나라도 남으면 안 된다. 주석과 상수 선언만 빼고 본다.
  test('실행되는 코드에 손으로 적은 날수가 없다', () {
    final live = source
        .split('\n')
        .where((line) => !line.trimLeft().startsWith('//'))
        .where((line) => !line.trimLeft().startsWith('///'))
        .where((line) => !line.contains('const int nicknameChangeCooldownDays'))
        .join('\n');
    expect(live, isNot(contains('30일')), reason: "글귀에 '30일'이 손으로 적혀 있다");
    expect(live, isNot(contains('inDays < 30')));
    expect(live, isNot(contains('30 - diff')));
  });

  // 서버가 보지 않는다는 전제. 서버가 쿨타임을 보게 되면 그 값과도 맞춰야
  // 하므로, 그때 이 테스트가 알려 준다.
  test('서버와 규칙은 이 쿨타임을 보지 않는다', () {
    final rules = File('firestore.rules').readAsStringSync();
    expect(rules, isNot(contains('lastNicknameChangedAt')),
        reason: '규칙이 쿨타임을 보기 시작했다. 날수를 맞춰야 한다');

    for (final path in Directory('functions/src')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ts'))) {
      expect(path.readAsStringSync(), isNot(contains('lastNicknameChangedAt')),
          reason: '${path.path}가 쿨타임을 보기 시작했다. 날수를 맞춰야 한다');
    }
  });
}
