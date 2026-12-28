// 패롯이 모자랄 때의 글귀가 **자기 묶음 값으로** 세는지(6차 반복 78).
//
// `assistCreditBlocked`는 막는 기준을 `assistCreditCost`로 잡는데, 글은
// `exampleCreditShortMessage`로 적고 있었다. 그 글은 `exampleCreditCost`로
// 모자란 수를 센다.
//
// 지금은 두 묶음이 **같은 3패롯**이라 숫자가 안 틀린다. 그래서 값으로만
// 재는 시험으로는 잡히지 않는다 - 그래서 원본을 읽어 **어느 값을 쓰는지**
// 본다. 두 상수는 서버의 다른 값(EXAMPLE_CREDIT_PACK, ASSIST_CREDIT_PACK)과
// 맞춰야 하므로 갈라질 수 있다.
//
// 실행: flutter test test/core/content/credit_short_message_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/example_credits.dart';

void main() {
  String squished() => File('lib/core/content/example_credits.dart')
      .readAsStringSync()
      .replaceAll(RegExp(r'\s+'), ' ');

  /// `name` 함수의 몸통만 집는다.
  ///
  /// 끝은 **다음 주석(`///`)까지**다. `;`로 끊으면 블록 몸통이 첫 줄에서
  /// 잘리고(`return null;`), 괄호로 끊으면 화살표 몸통이 안 끝난다.
  /// 처음에 `(int `로 찾았더니 이름 있는 매개변수를 못 집었다.
  String body(String name) {
    final s = squished();
    final at = s.indexOf('$name(');
    expect(at, greaterThan(0), reason: '$name이 없다');
    final next = s.indexOf('///', at);
    return s.substring(at, next > at ? next : s.length);
  }

  test('모자란 수를 저마다 자기 값으로 센다', () {
    expect(body('String exampleCreditShortMessage'),
        contains('exampleCreditCost(packs)'));
    expect(body('String assistCreditShortMessage'),
        contains('assistCreditCost(packs)'));
    // 서로의 값을 보면 안 된다.
    expect(body('String exampleCreditShortMessage'),
        isNot(contains('assistCreditCost')));
    expect(body('String assistCreditShortMessage'),
        isNot(contains('exampleCreditCost')));
  });

  test('막는 쪽이 저마다 자기 글귀를 쓴다', () {
    expect(body('String? exampleCreditBlocked'),
        contains('exampleCreditShortMessage(parrots, packs)'));
    expect(body('String? assistCreditBlocked'),
        contains('assistCreditShortMessage(parrots, packs)'));
  });

  test('문장은 한 곳에만 적는다', () {
    final s = squished();
    // '패롯이 …개 모자라요'를 손으로 두 번 적으면 한쪽만 다듬게 된다(5차 444).
    expect(RegExp('개 모자라요').allMatches(s).length, 1);
  });

  test('값으로도 맞다', () {
    // 한 묶음 3패롯. 2개면 1개 모자라다.
    expect(assistCreditBlocked(parrots: 3), isNull);
    expect(assistCreditBlocked(parrots: 2), contains('1개 모자라요'));
    expect(exampleCreditBlocked(parrots: 2), contains('1개 모자라요'));
    // 두 묶음이면 6패롯이 든다.
    expect(assistCreditBlocked(parrots: 4, packs: 2), contains('2개 모자라요'));
    expect(exampleCreditBlocked(parrots: 4, packs: 2), contains('2개 모자라요'));
  });

  // 지금 두 묶음 값이 같아서 화면은 막힌 까닭을 **한 번만** 적는다
  // (`assist-usage-buy-blocked` 한 줄). 값은 단추마다 제 것을 적는다.
  // 값이 갈라지면 그 한 줄이 한쪽 단추에 거짓이 된다 - 그때 알도록 둔다.
  test('두 묶음 값이 갈라지면 화면도 갈라야 한다', () {
    expect(
      assistCreditPackParrots,
      exampleCreditPackParrots,
      reason: '두 묶음 값이 갈라졌다. assist_usage_section의 막힌 까닭'
          '(assist-usage-buy-blocked)을 '
          '단추마다 따로 적어야 한다. 지금은 예문 값만 적는다',
    );
  });
}
