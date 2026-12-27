// 질문을 올릴 때 앱이 고르게 하는 범위가 서버가 받아 주는 범위 안인지
// (6차 반복 83).
//
// 서버(functions/src/questionInput.ts)는 보상을 MIN_REWARD..MAX_REWARD,
// % REWARD_STEP === 0으로 보고 마감을 MAX_DEADLINE_MS 안으로 본다. 벗어나면
// **다 적어 놓고 올리기를 누른 뒤에** invalid-argument로 거절된다.
//
// 전에는 화면이 `min: 100, max: 5000, divisions: 49`를 손으로 적었다. 49는
// (5000-100)/100을 사람이 계산한 값이다. 최대를 3000으로 바꾸고 49를 그대로
// 두면 눈금이 59.18씩 움직여 159·218 같은 값이 나오고, 서버의 % 100 검사에
// 걸려 질문이 안 올라간다.
//
// 실행: flutter test test/features/community/question_limits_parity_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/question/presentation/question_limits.dart';
import 'package:parrokit/features/community/shell/domain/validators/post_validator.dart';

void main() {
  late String ts;

  setUp(() {
    ts = File('functions/src/questionInput.ts').readAsStringSync();
  });

  int server(String name) {
    final m = RegExp('export const $name = ([^;]+);').firstMatch(ts);
    expect(m, isNotNull, reason: '서버 $name을 찾지 못했다');
    final raw = m!.group(1)!.trim();
    // `15 * 24 * 60 * 60 * 1000` 같은 곱셈도 읽는다.
    return raw
        .split('*')
        .map((part) => int.parse(part.trim()))
        .reduce((a, b) => a * b);
  }

  test('보상 범위와 단위가 서버와 같다', () {
    expect(questionMinReward, server('MIN_REWARD'));
    expect(questionMaxReward, server('MAX_REWARD'));
    expect(questionRewardStep, server('REWARD_STEP'));
  });

  // 눈금이 단위와 맞지 않으면 슬라이더가 % 100이 아닌 값을 낸다.
  test('슬라이더 눈금이 단위와 맞는다', () {
    expect(questionRewardDivisions, 49);
    final span = questionMaxReward - questionMinReward;
    expect(span % questionRewardStep, 0, reason: '단위로 딱 나뉘지 않는다');
    expect(questionRewardDivisions, span ~/ questionRewardStep);

    // 눈금마다 실제로 단위의 배수가 나오는지 하나씩 세 본다.
    for (var i = 0; i <= questionRewardDivisions; i++) {
      final value = questionMinReward + i * questionRewardStep;
      expect(value % questionRewardStep, 0);
      expect(value, lessThanOrEqualTo(questionMaxReward));
    }
  });

  // 제목이 길면 '올리지 못했어요'만 되풀이됐다(손님 눈 목록 30 '푸2').
  test('제목·내용 글자 수가 서버와 같고, 넘기면 까닭을 말한다', () {
    int limit(String field) => int.parse(
        RegExp('text\\(post\\.$field, "[^"]+", (\\d+)\\)').firstMatch(ts)![1]!);
    expect(questionMaxTitleLength, limit('title'));
    expect(questionMaxContentLength, limit('content'));

    String? reason(int title, int content) =>
        questionLengthReason(title: 'a' * title, content: 'a' * content);
    expect(reason(questionMaxTitleLength, questionMaxContentLength), isNull);
    expect(reason(questionMaxTitleLength + 1, 1), '제목은 200글자까지 쓸 수 있어요.');
    expect(reason(1, questionMaxContentLength + 1), '내용은 20000글자까지 쓸 수 있어요.');
  });

  // 앱이 더 좁은 것은 괜찮다. 넓어지면 거절된다.
  test('마감 날수가 서버 한도 안이다', () {
    const dayMs = 24 * 60 * 60 * 1000;
    expect(questionMaxDeadlineDays * dayMs,
        lessThanOrEqualTo(server('MAX_DEADLINE_MS')),
        reason: '앱이 서버보다 먼 마감을 고르게 한다');
    expect(questionMinDeadlineDays, greaterThan(0),
        reason: '서버는 오늘이거나 지난 마감을 거절한다');
    expect(questionDeadlineDivisions,
        questionMaxDeadlineDays - questionMinDeadlineDays);
  });

  // 화면이 그 상수를 쓰는지. 손으로 적은 숫자가 다시 들어오면 묶이지 않는다.
  test('화면이 손으로 적은 숫자를 쓰지 않는다', () {
    final source = File(
            'lib/features/community/question/presentation/question_write_screen.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    for (final used in [
      'min: questionMinReward.toDouble()',
      'max: questionMaxReward.toDouble()',
      'divisions: questionRewardDivisions',
      'min: questionMinDeadlineDays.toDouble()',
      'max: questionMaxDeadlineDays.toDouble()',
      'divisions: questionDeadlineDivisions',
    ]) {
      expect(source, contains(used), reason: used);
    }
    expect(source, isNot(contains('divisions: 49')));
    expect(source, isNot(contains('divisions: 13')));
  });

  // 태그 한도(정리 잡 반복 418). 앱은 `PostValidator`로 막고 서버는 질문을
  // 받을 때 `MAX_TAGS`·`MAX_TAG_LENGTH`로 본다. 앱이 더 너그러우면 **다 적고
  // 올린 뒤에** 거절되고, 더 빡빡하면 서버가 받을 태그를 앱이 막는다.
  test('태그 수와 길이 한도가 서버와 같다', () {
    expect(PostValidator.maxTags, server('MAX_TAGS'));
    expect(PostValidator.maxTagLength, server('MAX_TAG_LENGTH'));
    // 서버가 그 둘로 태그를 본다.
    expect(
        ts, contains('stringList(post.tags, "태그", MAX_TAGS, MAX_TAG_LENGTH)'));
  });
}
