// 단어 복습 일정(5차 358). 간격·쉬움 계수는 눈으로 보기 어려운 규칙이라
// 여기에 묶어 둔다. 전에는 다른 테스트들이 일부만 스쳐 지나갔다.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('다음 간격', () {
    test("'다시'는 오늘 다시 본다", () {
      expect(
          WordReviewStore.nextInterval(
              interval: 30, step: 4, ease: 2.5, rating: ReviewRating.again),
          0);
    });

    test('처음 두 번은 1일, 3일', () {
      expect(
          WordReviewStore.nextInterval(
              interval: 0, step: 0, ease: 2.5, rating: ReviewRating.known),
          WordReviewStore.firstInterval);
      expect(
          WordReviewStore.nextInterval(
              interval: 1, step: 1, ease: 2.5, rating: ReviewRating.known),
          WordReviewStore.secondInterval);
    });

    test('그 뒤로는 간격에 쉬움 계수를 곱한다', () {
      expect(
          WordReviewStore.nextInterval(
              interval: 10, step: 2, ease: 2.5, rating: ReviewRating.known),
          25);
    });

    test("'쉬움'은 처음엔 4일, 그다음부터는 1.3배를 더 민다", () {
      expect(
          WordReviewStore.nextInterval(
              interval: 0, step: 0, ease: 2.65, rating: ReviewRating.easy),
          WordReviewStore.easyFirstInterval);
      expect(
        WordReviewStore.nextInterval(
            interval: 10, step: 2, ease: 2.0, rating: ReviewRating.easy),
        26, // (10 * 2.0) * 1.3
      );
    });

    test('아무리 밀어도 1년을 넘기지 않는다', () {
      expect(
          WordReviewStore.nextInterval(
              interval: 400, step: 9, ease: 3.5, rating: ReviewRating.easy),
          WordReviewStore.maxInterval);
    });
  });

  group('쉬움 계수', () {
    test("'다시'면 내려가고 '쉬움'이면 올라간다", () {
      expect(WordReviewStore.nextEase(2.5, ReviewRating.again),
          closeTo(2.3, 0.0001));
      expect(WordReviewStore.nextEase(2.5, ReviewRating.known), 2.5);
      expect(WordReviewStore.nextEase(2.5, ReviewRating.easy),
          closeTo(2.65, 0.0001));
    });

    test('너무 낮거나 높아지지 않는다', () {
      expect(WordReviewStore.nextEase(1.3, ReviewRating.again),
          WordReviewStore.minEase);
      expect(WordReviewStore.nextEase(3.5, ReviewRating.easy), 3.5);
    });
  });

  group('기록하기', () {
    test("'알아요'면 단계가 오르고 기한이 미뤄진다", () async {
      final at = DateTime(2026, 11, 17, 9);

      final first = await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.known, now: at);
      expect(first.step, 1);
      expect(first.intervalDays, 1);
      expect(WordReviewStore.dueLabel(first.dueAt, at), '내일');

      final second = await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.known, now: at);
      expect(second.step, 2);
      expect(second.intervalDays, 3);
    });

    test("'다시'면 단계가 처음으로 돌아가고 오늘 다시 본다", () async {
      final at = DateTime(2026, 11, 17, 9);
      await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.known, now: at);
      await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.known, now: at);

      final again = await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.again, now: at);

      expect(again.step, 0);
      expect(again.intervalDays, 0);
      expect(WordReviewStore.dueLabel(again.dueAt, at), '오늘');
    });

    test('기록은 저장되고 다시 읽힌다. 계정마다 따로다', () async {
      final at = DateTime(2026, 11, 17, 9);
      await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.known, now: at);

      final mine = await WordReviewStore.loadAll('me');
      expect(mine['w1']?.step, 1);
      expect(await WordReviewStore.loadAll('other'), isEmpty);
    });

    // 깨진 줄 하나 때문에 나머지를 잃지 않는다(정리 잡 반복 942). 읽을 때
    // `entry.key is String && entry.value is Map`으로 거르는데, 테스트는 다 멀쩡한
    // 기록만 넣어서 `&&`를 `||`로 바꿔도 통과했다 - 바뀌면 깨진 줄에서 터져 **빈
    // 기록을 돌려주고, 그다음 복습 한 번이 그 빈 기록 위에 저장돼 복습 기록이 통째로
    // 사라진다.**
    test('값이 맵이 아닌 줄은 건너뛰고 나머지 기록은 그대로 읽는다', () async {
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('me'): jsonEncode({
          'broken': '깨진 값',
          'w1': {'step': 2, 'intervalDays': 3},
        }),
      });

      final all = await WordReviewStore.loadAll('me');
      expect(all.keys, ['w1']);
      expect(all['w1']?.step, 2);

      // 그 뒤에 복습해도 w1은 남는다.
      await WordReviewStore.record('me', 'w2',
          rating: ReviewRating.known, now: DateTime(2026, 12, 10));
      expect((await WordReviewStore.loadAll('me')).keys, {'w1', 'w2'});
    });

    // 숫자여야 할 칸에 글이 든 기록을 읽다 터지면 기록 전체가 빈 것으로 읽혔다.
    // 그 뒤의 저장 한 번이 그 빈 기록 위에 쓰여 나머지가 모두 지워졌다. 단어
    // 게임은 한 문제만 풀어도 저장하므로 더 쉽게 일어난다(2026-12-11).
    test('칸 하나의 꼴이 틀린 기록이 있어도 그 기록과 다른 기록을 잃지 않는다', () async {
      for (final (field, bad) in [
        ('ease', {'step': 2, 'ease': '쉬움'}),
        ('intervalDays', {'step': 2, 'intervalDays': '사흘'}),
      ]) {
        SharedPreferences.setMockInitialValues({
          WordReviewStore.book.keyFor('me'): jsonEncode({
            'w1': bad,
            'w2': {'step': 3, 'intervalDays': 7, 'knownCount': 4},
          }),
        });

        final all = await WordReviewStore.loadAll('me');
        expect(all.keys, {'w1', 'w2'}, reason: field);
        expect(all['w1']?.step, 2, reason: '꼴이 맞는 칸은 그대로 읽는다');
        expect(all['w1']?.ease, isNull, reason: '틀린 칸은 없는 것으로 친다');
        expect(all['w1']?.intervalDays, isNull);
        expect(all['w2']?.knownCount, 4);

        // 게임에서 다른 단어를 한 번 풀어도 앞의 기록이 남는다.
        await WordReviewStore.countGamePlay('me', 'w3', game: 'meaningChoice');
        final after = await WordReviewStore.loadAll('me');
        expect(after.keys, {'w1', 'w2', 'w3'}, reason: field);
        expect(after['w2']?.intervalDays, 7);
      }
    });
  });

  // 단어 게임에서 틀린 단어를 오늘 복습에 올린다(2026-12-10, 사용자 결정).
  // 기한만 당기고 등급(단계)·간격·쉬움 계수·답 횟수는 그대로 둔다.
  group('오늘 복습으로 당기기', () {
    final now = DateTime(2026, 12, 10, 21);

    Future<void> seed(Map<String, Map<String, Object>> reviews,
        {String account = 'me'}) async {
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor(account): jsonEncode(reviews),
      });
    }

    test('기한이 남은 단어는 기한만 지금으로 당기고 나머지는 그대로 둔다', () async {
      final lastReviewed = DateTime(2026, 12, 1, 9);
      await seed({
        'w1': {
          'step': 4,
          'ease': 2.6,
          'intervalDays': 20,
          'dueAt': DateTime(2026, 12, 21).millisecondsSinceEpoch,
          'lastReviewedAt': lastReviewed.millisecondsSinceEpoch,
          'againCount': 1,
          'knownCount': 3,
          'easyCount': 2,
        },
      });
      final before = WordReviewStore.book.revision.value;

      expect(await WordReviewStore.bringForward('me', 'w1', now: now), isTrue);

      final after = (await WordReviewStore.loadAll('me'))['w1']!;
      expect(after.dueAt, now);
      expect(after.step, 4, reason: "'다시'와 달리 등급이 내려가지 않는다");
      expect(after.ease, 2.6);
      expect(after.intervalDays, 20);
      expect(after.lastReviewedAt, lastReviewed);
      expect([after.againCount, after.knownCount, after.easyCount], [1, 3, 2]);
      expect(WordReviewStore.book.revision.value, before + 1,
          reason: '목록·카드가 다시 세게 알린다');
    });

    test('이미 기한이 됐거나 복습한 적 없는 단어는 건드리지 않는다', () async {
      final overdue = DateTime(2026, 12, 9);
      await seed({
        'due': {'step': 1, 'dueAt': overdue.millisecondsSinceEpoch},
        'today': {'step': 1, 'dueAt': now.millisecondsSinceEpoch},
      });
      final before = WordReviewStore.book.revision.value;

      expect(
          await WordReviewStore.bringForward('me', 'due', now: now), isFalse);
      expect(
          await WordReviewStore.bringForward('me', 'today', now: now), isFalse);
      expect(
          await WordReviewStore.bringForward('me', 'never', now: now), isFalse);

      final all = await WordReviewStore.loadAll('me');
      expect(all['due']?.dueAt, overdue, reason: '지난 기한을 늦추지 않는다');
      expect(all.containsKey('never'), isFalse, reason: '없는 기록을 만들지 않는다');
      expect(WordReviewStore.book.revision.value, before);
    });

    test('다른 단어와 다른 계정의 기록은 그대로다', () async {
      final later = DateTime(2026, 12, 30);
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('me'): jsonEncode({
          'w1': {'step': 2, 'dueAt': later.millisecondsSinceEpoch},
          'w2': {'step': 3, 'dueAt': later.millisecondsSinceEpoch},
        }),
        WordReviewStore.book.keyFor('other'): jsonEncode({
          'w1': {'step': 2, 'dueAt': later.millisecondsSinceEpoch},
        }),
      });

      await WordReviewStore.bringForward('me', 'w1', now: now);

      final mine = await WordReviewStore.loadAll('me');
      expect(mine['w1']?.dueAt, now);
      expect(mine['w2']?.dueAt, later);
      expect((await WordReviewStore.loadAll('other'))['w1']?.dueAt, later);
    });
  });

  // 게임별로 단어를 몇 번 풀었는지(2026-12-10, 사용자 요청). 단어 상세가 보여
  // 준다. 복습 기한·등급은 건드리지 않고, 복습에서 답해도 지워지지 않는다.
  group('게임에서 푼 횟수', () {
    final now = DateTime(2026, 12, 10, 21);

    test('게임마다 따로 세고, 다시 읽어도 남는다', () async {
      for (final game in ['meaningChoice', 'meaningChoice', 'matchCards']) {
        await WordReviewStore.countGamePlay('me', 'w1', game: game);
      }
      final review = (await WordReviewStore.loadAll('me'))['w1']!;
      expect(review.gamePlays, {'meaningChoice': 2, 'matchCards': 1});
      expect(review.gamePlayCount('meaningChoice'), 2);
      expect(review.gamePlayCount('typeSpelling'), 0, reason: '안 푼 게임은 0');
    });

    test('복습한 적 없는 단어는 횟수만 생기고 여전히 처음 보는 단어다', () async {
      await WordReviewStore.countGamePlay('me', 'w1', game: 'matchCards');
      final review = (await WordReviewStore.loadAll('me'))['w1']!;
      expect(review.dueAt, isNull);
      expect(review.lastReviewedAt, isNull);
      expect(review.step, 0);
    });

    test('기한·등급·답 횟수는 그대로 둔다', () async {
      final due = DateTime(2026, 12, 30);
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('me'): jsonEncode({
          'w1': {
            'step': 4,
            'ease': 2.6,
            'intervalDays': 20,
            'dueAt': due.millisecondsSinceEpoch,
            'againCount': 1,
            'knownCount': 3,
          },
        }),
      });
      final before = WordReviewStore.book.revision.value;

      await WordReviewStore.countGamePlay('me', 'w1', game: 'clozeExample');

      final after = (await WordReviewStore.loadAll('me'))['w1']!;
      expect(after.gamePlays, {'clozeExample': 1});
      expect(after.dueAt, due);
      expect([after.step, after.ease, after.intervalDays], [4, 2.6, 20]);
      expect([after.againCount, after.knownCount], [1, 3]);
      expect(WordReviewStore.book.revision.value, before + 1);
    });

    test('복습에서 답하거나 오늘로 당겨도 게임 횟수는 지워지지 않는다', () async {
      await WordReviewStore.countGamePlay('me', 'w1', game: 'listenChoice');
      await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.easy, now: DateTime(2026, 12, 1));
      await WordReviewStore.bringForward('me', 'w1', now: now);
      await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.again, now: now);

      final review = (await WordReviewStore.loadAll('me'))['w1']!;
      expect(review.gamePlays, {'listenChoice': 1});
      expect([review.easyCount, review.againCount], [1, 1]);
    });

    test('칸이 생기기 전 기록은 0부터 세고, 이상한 값은 버린다', () async {
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('me'): jsonEncode({
          'old': {'step': 2},
          'odd': {
            'step': 1,
            'games': {'matchCards': 3, 'bad': -2, 'text': 'x', 'zero': 0},
          },
          'broken': {'step': 1, 'games': 'oops'},
        }),
      });
      final all = await WordReviewStore.loadAll('me');
      expect(all['old']!.gamePlays, isEmpty);
      expect(all['odd']!.gamePlays, {'matchCards': 3});
      expect(all['broken']!.gamePlays, isEmpty);
    });

    // 한꺼번에 부른 쓰기가 서로를 덮지 않는다. 짝 맞추기는 잘못 지은 두 단어를
    // 한꺼번에 당기고, 문제를 틀리면 '횟수 세기'와 '오늘로 당기기'가 같이 불린다.
    // 전에는 읽은 뒤 쓰기까지 기다림이 있어 먼저 쓴 것이 덮여 사라졌다.
    test('한꺼번에 부른 쓰기가 모두 남는다', () async {
      final later = DateTime(2026, 12, 30);
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('me'): jsonEncode({
          'a': {'step': 2, 'dueAt': later.millisecondsSinceEpoch},
          'b': {'step': 3, 'dueAt': later.millisecondsSinceEpoch},
        }),
      });

      await Future.wait([
        WordReviewStore.countGamePlay('me', 'a', game: 'matchCards'),
        WordReviewStore.bringForward('me', 'a', now: now),
        WordReviewStore.bringForward('me', 'b', now: now),
        WordReviewStore.countGamePlay('me', 'b', game: 'matchCards'),
        WordReviewStore.countGamePlay('me', 'b', game: 'matchCards'),
      ]);

      final all = await WordReviewStore.loadAll('me');
      expect(all['a']!.dueAt, now);
      expect(all['b']!.dueAt, now);
      expect(all['a']!.gamePlays, {'matchCards': 1});
      expect(all['b']!.gamePlays, {'matchCards': 2});
      expect([all['a']!.step, all['b']!.step], [2, 3]);
    });
  });

  group('적는 말', () {
    final now = DateTime(2026, 11, 17, 9);

    test('오늘·내일·n일 뒤', () {
      expect(WordReviewStore.intervalLabel(0), '오늘');
      expect(WordReviewStore.intervalLabel(1), '내일');
      expect(WordReviewStore.intervalLabel(8), '8일 뒤');
    });

    test('기한이 지났으면 오늘로 본다', () {
      expect(WordReviewStore.dueLabel(DateTime(2026, 11, 10), now), '오늘');
      expect(WordReviewStore.nextSeenLabel(DateTime(2026, 11, 25), now),
          '8일 뒤 다시');
    });
  });

  group('알림 없이 적기(단어 게임이 쓴다)', () {
    final now = DateTime(2026, 12, 12, 10);

    test('notify: false면 적기만 하고 알리지 않는다', () async {
      await WordReviewStore.record('me', 'w1',
          rating: ReviewRating.easy, now: now);
      final before = WordReviewStore.book.revision.value;

      expect(
          await WordReviewStore.bringForward('me', 'w1',
              now: now.add(const Duration(hours: 1)), notify: false),
          isTrue);
      expect(
          await WordReviewStore.countGamePlay('me', 'w1',
              game: 'meaningChoice', notify: false),
          isTrue);
      expect(WordReviewStore.book.revision.value, before,
          reason: '둘 다 알리지 않았다');

      final saved = (await WordReviewStore.loadAll('me'))['w1']!;
      expect(saved.dueAt, now.add(const Duration(hours: 1)));
      expect(saved.gamePlayCount('meaningChoice'), 1);
    });

    test('notifyChanged는 한 번 알린다', () {
      final before = WordReviewStore.book.revision.value;
      WordReviewStore.notifyChanged();
      expect(WordReviewStore.book.revision.value, before + 1);
    });

    test('돌려주는 값: 푼 횟수는 썼으면 true, 기한은 당긴 것이 있을 때만 true', () async {
      expect(
          await WordReviewStore.countGamePlay('me', 'new',
              game: 'matchCards', notify: false),
          isTrue,
          reason: '복습한 적 없는 단어에도 횟수는 적힌다');
      expect(
          await WordReviewStore.bringForward('me', 'new',
              now: now, notify: false),
          isFalse,
          reason: '기한이 없는 단어는 당길 것이 없다');
    });
  });
}
