// 탈퇴한 계정이 이 폰에 적어 둔 것 지우기(손님 눈 목록 34 '비2', 12-26).
//
// 탈퇴 창은 '지워지고 되돌릴 수 없다'고 하는데 폰에는 문장과 기록이 남았다.
// 다른 계정·로그인 안 한 사람·기기 설정은 하나도 건드리면 안 된다.
//
// 실행: flutter test test/core/content/forget_account_prefs_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/forget_account_prefs.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/word_match_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _draftOf(String uid) => jsonEncode({
      'accountId': uid,
      'draft': {'title': '쓰던 글'}
    });

void main() {
  test('그 계정의 것만 모두 지운다', () async {
    SharedPreferences.setMockInitialValues({
      for (final who in ['u1', 'u12', 'guest']) ...{
        for (final prefix in progressKeyPrefixes) '$prefix$who': '기록',
        'parrokit.my_sentences.v1.$who': '[]',
        'parrokit.my_words.v1.$who': '[]',
        'parrokit.speaking.phrases.v1.$who.en': '옛 문장',
        'viewed_${who}_post9': true,
        'community.termsAcceptedAt.$who': '2026-12-26',
      },
      'word_match_best:u1:en:6': 31,
      'word_match_best:u12:en:6': 40,
      'write_draft.post': _draftOf('u1'),
      'write_draft.question': _draftOf('u12'),
      'homeLanguage': 'en',
      'parrokit.practice_reminder.enabled.v1': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getKeys().toSet();

    final removed = await forgetAccountPrefs('u1');

    final gone = before.difference(prefs.getKeys());
    expect(gone, hasLength(removed));
    expect(gone, {
      for (final prefix in progressKeyPrefixes) '${prefix}u1',
      'parrokit.my_sentences.v1.u1',
      'parrokit.my_words.v1.u1',
      'parrokit.speaking.phrases.v1.u1.en',
      'viewed_u1_post9',
      'community.termsAcceptedAt.u1',
      'word_match_best:u1:en:6',
      'write_draft.post',
    });
  });

  test('로그인 안 한 사람의 것은 지우지 않는다', () async {
    SharedPreferences.setMockInitialValues(
        {'parrokit.my_words.v1.guest': '[]', 'parrokit.my_words.v1.': '[]'});
    expect(await forgetAccountPrefs('guest'), 0);
    expect(await forgetAccountPrefs(''), 0);
    expect((await SharedPreferences.getInstance()).getKeys(), hasLength(2));
  });

  test('못 읽는 쓰던 글이 있어도 멈추지 않는다', () async {
    SharedPreferences.setMockInitialValues(
        {'write_draft.post': '깨진 글', 'parrokit.my_words.v1.u1': '[]'});
    expect(await forgetAccountPrefs('u1'), 1);
  });

  test('앱이 실제로 쓰는 키를 알아본다', () {
    final keys = [
      WordMatchRecordStore.keyOf(accountId: 'u1', language: 'en', pairs: 6),
      for (final prefix in progressKeyPrefixes) '${prefix}u1',
    ];
    for (final key in keys) {
      expect(isAccountKey(key, 'u1'), isTrue, reason: key);
      expect(isAccountKey(key, 'u'), isFalse, reason: key);
    }
  });
}
