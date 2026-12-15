// 카드 짝 맞추기의 가장 빠른 기록을 기기에 적어 둔다(2026-12-11).
//
// 계정·언어·짝 수마다 따로다. 읽지 못하면 기록이 없는 것으로 친다.
//
// 실행: flutter test test/core/content/word_match_record_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_match_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<int?> load(
          {String account = 'me', String language = '영어', int pairs = 6}) =>
      WordMatchRecordStore.load(
          accountId: account, language: language, pairs: pairs);

  test('적어 둔 것을 다시 읽는다. 없으면 null이다', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await load(), isNull);
    await WordMatchRecordStore.save(
        accountId: 'me', language: '영어', pairs: 6, seconds: 14);
    expect(await load(), 14);
    await WordMatchRecordStore.save(
        accountId: 'me', language: '영어', pairs: 6, seconds: 0);
    expect(await load(), 0, reason: '0초도 기록이다');
  });

  test('계정·언어·짝 수가 다르면 따로 적는다', () async {
    SharedPreferences.setMockInitialValues({});
    await WordMatchRecordStore.save(
        accountId: 'me', language: '영어', pairs: 6, seconds: 14);
    expect(await load(account: 'you'), isNull);
    expect(await load(language: '일본어'), isNull);
    expect(await load(pairs: 5), isNull);
    expect(await load(), 14);
    final keys = {
      WordMatchRecordStore.keyOf(accountId: 'me', language: '영어', pairs: 6),
      WordMatchRecordStore.keyOf(accountId: 'you', language: '영어', pairs: 6),
      WordMatchRecordStore.keyOf(accountId: 'me', language: '일본어', pairs: 6),
      WordMatchRecordStore.keyOf(accountId: 'me', language: '영어', pairs: 5),
    };
    expect(keys, hasLength(4));
  });

  test('깨진 값은 기록이 없는 것으로 친다', () async {
    final key =
        WordMatchRecordStore.keyOf(accountId: 'me', language: '영어', pairs: 6);
    SharedPreferences.setMockInitialValues({key: '열네 초'});
    expect(await load(), isNull, reason: '숫자가 아니다');
    SharedPreferences.setMockInitialValues({key: -3});
    expect(await load(), isNull, reason: '걸린 시간이 0보다 작을 수 없다');
  });

  // 저장 이름이 바뀌면 이미 세운 최고 기록이 말없이 사라진다(2026-12-13 - 이름을
  // 만드는 함수로 테스트하면 이름이 바뀌어도 통과한다).
  test('이미 저장해 둔 이름으로 읽는다', () async {
    SharedPreferences.setMockInitialValues({'word_match_best:me:영어:6': 37});
    expect(
        await WordMatchRecordStore.load(
            accountId: 'me', language: '영어', pairs: 6),
        37);
  });
}
