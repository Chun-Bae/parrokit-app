// 단어 게임이 복습 기록을 적다가 실패해도 게임은 이어지고, 오류가 밖으로 새어
// 나가지 않는다(2026-12-11).
//
// 게임은 답할 때마다 기록을 적지만 끝나기를 기다리지 않는다. 적다가 터지면 그
// 오류를 받을 곳이 없어 앱의 충돌 보고로 올라갔다(앱이 멈추지는 않는다). 조건
// 저장·최고 기록 저장은 전부터 실패를 삼켰는데 여기만 달랐다.
//
// 실행: flutter test test/core/content/word_game_record_failure_test.dart
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/content/word_match_record.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
// 저장이 실패하는 상황을 만들려고 저장소 자리를 바꿔 끼운다.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

/// 읽기는 되고 쓰기만 터지는 저장소(기기 저장 공간이 찼을 때처럼).
class _WritesFail extends SharedPreferencesStorePlatform {
  _WritesFail(this.inner);
  final SharedPreferencesStorePlatform inner;

  @override
  Future<bool> clear() => inner.clear();

  @override
  Future<Map<String, Object>> getAll() => inner.getAll();

  @override
  Future<Map<String, Object>> getAllWithParameters(
          GetAllParameters parameters) =>
      inner.getAllWithParameters(parameters);

  @override
  Future<bool> remove(String key) => inner.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      throw PlatformException(code: 'disk-full');
}

/// 읽기부터 터지는 저장소(저장소를 아예 열 수 없을 때).
class _ReadsFail extends _WritesFail {
  _ReadsFail(super.inner);

  @override
  Future<Map<String, Object>> getAll() async =>
      throw PlatformException(code: 'unavailable');

  @override
  Future<Map<String, Object>> getAllWithParameters(
          GetAllParameters parameters) async =>
      throw PlatformException(code: 'unavailable');
}

void main() {
  final now = DateTime(2026, 12, 11, 21);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      WordReviewStore.book.keyFor('me'): jsonEncode({
        'w1': {
          'step': 2,
          'dueAt': now.add(const Duration(days: 9)).millisecondsSinceEpoch,
        },
      }),
    });
    SharedPreferencesStorePlatform.instance =
        _WritesFail(SharedPreferencesStorePlatform.instance);
  });

  test('틀린 단어의 기한을 당기다 실패하면 당기지 못한 것으로 치고 끝난다', () async {
    expect(await WordReviewStore.bringForward('me', 'w1', now: now), isFalse);
  });

  test('푼 횟수를 세다 실패해도 그냥 끝나고, 적지 못한 것으로 친다', () async {
    // 적지 못했으면 false다 - 게임은 적은 것이 있을 때만 '바뀌었다'고 알린다.
    expect(
        await WordReviewStore.countGamePlay('me', 'w1', game: 'meaningChoice'),
        isFalse);
  });

  test('복습에서 답한 것을 적다 실패하면 전처럼 알린다(복습 창이 받는다)', () async {
    await expectLater(
        WordReviewStore.record('me', 'w1',
            rating: ReviewRating.known, now: now),
        throwsA(isA<PlatformException>()));
  });

  // 게임 목록의 조건과 짝 맞추기의 최고 기록도 기기에 적어 둔다. 읽지 못하면
  // 없는 것으로 치고, 적지 못해도 게임은 그대로 된다.
  group('조건과 최고 기록', () {
    const filter = WordGameFilter(dueOnly: true, levels: {2}, count: 5);

    test('적다 실패해도 그냥 끝난다', () async {
      await expectLater(WordGameFilterStore.save(filter), completes);
      await expectLater(
          WordMatchRecordStore.save(
              accountId: 'me', language: '영어', pairs: 6, seconds: 14),
          completes);
    });

    test('저장소를 열지 못하면 조건은 없는 것으로, 최고 기록은 없는 것으로 읽는다', () async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: filter.encode(),
        WordMatchRecordStore.keyOf(accountId: 'me', language: '영어', pairs: 6):
            14,
      });
      SharedPreferencesStorePlatform.instance =
          _ReadsFail(SharedPreferencesStorePlatform.instance);

      expect(await WordGameFilterStore.load(), WordGameFilter.none);
      expect(
          await WordMatchRecordStore.load(
              accountId: 'me', language: '영어', pairs: 6),
          isNull);
      // 열지 못하는 저장소에 적으려 해도 그냥 끝난다.
      await expectLater(WordGameFilterStore.save(filter), completes);
      await expectLater(
          WordMatchRecordStore.save(
              accountId: 'me', language: '영어', pairs: 6, seconds: 9),
          completes);
    });

    test('멀쩡한 저장소에서는 적어 둔 것을 그대로 읽는다(위의 둘이 헛돌지 않는지)', () async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: filter.encode(),
        WordMatchRecordStore.keyOf(accountId: 'me', language: '영어', pairs: 6):
            14,
      });
      expect(await WordGameFilterStore.load(), filter);
      expect(
          await WordMatchRecordStore.load(
              accountId: 'me', language: '영어', pairs: 6),
          14);
    });
  });
}
