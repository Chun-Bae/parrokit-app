// 익힌 기록을 서버에도 둔다(사용자 요청 2026-12-02).
//
// 전에는 기기에만 있어서 앱을 지우거나 폰을 바꾸면 레벨과 기록이 처음부터였다.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/app.dart' show refreshStudyAfterAway;
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 첫 올리기만 실패하는 서버.
class _FailOnce extends Fake implements FirebaseFirestore {
  _FailOnce(this.inner);
  final FirebaseFirestore inner;
  bool failed = false;

  Never _fail() {
    failed = true;
    throw StateError('망이 끊겼다');
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      inner.collection(path);
  @override
  WriteBatch batch() => failed ? inner.batch() : _FailingBatch(_fail);
  @override
  Future<T> runTransaction<T>(TransactionHandler<T> handler,
          {Duration timeout = const Duration(seconds: 30),
          int maxAttempts = 5}) async =>
      failed ? inner.runTransaction(handler) : _fail();
}

class _FailingBatch extends Fake implements WriteBatch {
  _FailingBatch(this.fail);
  final Never Function() fail;
  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {}
  @override
  Future<void> commit() async => fail();
}

/// 올리는 동안 이 기기에서 [meanwhile]이 일어난다.
class _WhilePushing extends Fake implements FirebaseFirestore {
  _WhilePushing(this.inner, this.meanwhile);
  final FirebaseFirestore inner;
  final Future<void> Function() meanwhile;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      inner.collection(path);
  @override
  WriteBatch batch() => inner.batch();
  @override
  Future<T> runTransaction<T>(TransactionHandler<T> handler,
      {Duration timeout = const Duration(seconds: 30),
      int maxAttempts = 5}) async {
    final result = await inner.runTransaction(handler);
    await meanwhile();
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'u1';
  const xpKey = 'parrokit.parrot.xp.v2.$uid';
  const historyKey = 'parrokit.practice.history.v1.$uid';
  const reviewsKey = 'parrokit.word_reviews.v1.$uid';
  const logKey = 'parrokit.practice_log.v1.$uid';
  const goalKey = 'parrokit.practice.daily_goal.v1.$uid';

  late FakeFirebaseFirestore firestore;

  ProgressCloudSync sync() => ProgressCloudSync(
        firestore: firestore,
        prefs: SharedPreferences.getInstance,
      );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    SharedPreferences.setMockInitialValues({});
  });

  group('합치기', () {
    test('한쪽에만 있으면 그대로', () {
      expect(mergeProgressValue(xpKey, null, 30), 30);
      expect(mergeProgressValue(xpKey, 30, null), 30);
    });

    test('쌓이는 수(XP)는 큰 쪽', () {
      expect(mergeProgressValue(xpKey, 30, 52), 52);
      expect(mergeProgressValue(xpKey, 60, 52), 60);
    });

    test('설정 같은 수(하루 목표)는 이 기기 것', () {
      // 목표는 줄일 수도 있다 - 큰 쪽을 고르면 줄인 목표가 되돌아간다.
      expect(mergeProgressValue(goalKey, 3, 10), 3);
    });

    test('날짜별 수는 날짜마다 큰 쪽, 한쪽에만 있는 날도 남는다', () {
      final merged = mergeProgressValue(
        historyKey,
        jsonEncode({'2026-12-01': 3, '2026-12-02': 1}),
        jsonEncode({'2026-12-01': 5, '2026-11-30': 2}),
      )! as String;
      expect(jsonDecode(merged),
          {'2026-12-01': 5, '2026-12-02': 1, '2026-11-30': 2});
    });

    test('단어 복습은 단어마다 더 최근에 한 쪽', () {
      final merged = mergeProgressValue(
        reviewsKey,
        jsonEncode({
          'w1': {'step': 1, 'lastReviewedAt': 100},
          'w2': {'step': 3, 'lastReviewedAt': 500},
        }),
        jsonEncode({
          'w1': {'step': 2, 'lastReviewedAt': 200},
          'w2': {'step': 1, 'lastReviewedAt': 300},
          'w3': {'step': 1, 'lastReviewedAt': 50},
        }),
      )! as String;
      final words = jsonDecode(merged) as Map;
      expect(words['w1']['step'], 2, reason: '서버 쪽이 더 최근');
      expect(words['w2']['step'], 3, reason: '이 기기 쪽이 더 최근');
      expect(words.containsKey('w3'), isTrue, reason: '서버에만 있던 단어');
    });

    // 단어 게임은 단어마다 '이 게임을 몇 번 풀었는지'를 복습 기록 안에 적는다
    // (`games`). 게임은 `lastReviewedAt`을 바꾸지 않아서, 더 최근에 복습한 쪽만
    // 남기면 다른 쪽에서 한 게임이 통째로 사라졌다(2026-12-12).
    group('게임별 푼 횟수', () {
      Map mergedWord(Map<String, Object?> local, Map<String, Object?> server) =>
          (jsonDecode(mergeProgressValue(
            reviewsKey,
            jsonEncode({'w': local}),
            jsonEncode({'w': server}),
          )! as String) as Map)['w'] as Map;

      test('다른 기기가 더 나중에 복습했어도 이 기기에서 한 게임이 남는다', () {
        expect(
          mergedWord(
            {
              'step': 1,
              'dueAt': 5000,
              'lastReviewedAt': 100,
              'games': {'meaningChoice': 3},
            },
            {'step': 2, 'dueAt': 9000, 'lastReviewedAt': 200},
          ),
          {
            'step': 2,
            'dueAt': 9000,
            'lastReviewedAt': 200,
            'games': {'meaningChoice': 3},
          },
          reason: '복습 기록은 서버 것, 푼 횟수는 이 기기 것',
        );
      });

      test('이 기기가 더 나중에 복습했어도 다른 기기에서 한 게임이 남는다', () {
        expect(
          mergedWord(
            {'step': 2, 'dueAt': 9000, 'lastReviewedAt': 200},
            {
              'step': 1,
              'dueAt': 5000,
              'lastReviewedAt': 100,
              'games': {'matchCards': 2},
            },
          ),
          {
            'step': 2,
            'dueAt': 9000,
            'lastReviewedAt': 200,
            'games': {'matchCards': 2},
          },
        );
      });

      // 복습에서 빼고 넣는 것도 `lastReviewedAt`을 안 바꾼다(손님 눈 목록 46
      // '무3', 12-27).
      test('복습에서 뺐는지는 나중에 바꾼 쪽을 따른다', () {
        const out = {'step': 1, 'lastReviewedAt': 100, 'resting': true};
        const back = {'step': 1, 'lastReviewedAt': 100};
        for (final (local, server) in [
          ({...out, 'restChangedAt': 5}, back),
          (back, {...out, 'restChangedAt': 5}),
          ({...back, 'restChangedAt': 3}, {...out, 'restChangedAt': 5}),
          // 복습은 이쪽이 나중이어도 뺀 것은 저쪽 것이다.
          ({...back, 'lastReviewedAt': 900}, {...out, 'restChangedAt': 5}),
        ]) {
          expect(mergedWord(local, server)['resting'], isTrue,
              reason: '$local / $server');
        }
        final put = mergedWord(
            {...out, 'restChangedAt': 5}, {...back, 'restChangedAt': 9});
        expect(put, {...back, 'restChangedAt': 9});
      });

      test('다른 기기의 게임에서 틀린 단어는 이쪽이 나중에 복습했어도 틀린 단어다', () {
        final merged = mergedWord(
          {'step': 5, 'dueAt': 9000, 'lastReviewedAt': 200},
          {
            'step': 4,
            'dueAt': 5000,
            'lastReviewedAt': 100,
            'games': {'typeSpelling': 1, 'missed': 1},
            'rightsSinceMiss': 0,
          },
        );
        expect(merged['step'], 5);
        expect(merged['games'], {'typeSpelling': 1, 'missed': 1});
        expect(merged['rightsSinceMiss'], 0);
      });

      test('두 쪽 다 했으면 게임마다 큰 쪽, 한쪽에만 있는 게임도 남는다', () {
        final merged = mergedWord(
          {
            'step': 1,
            'lastReviewedAt': 100,
            'games': {'meaningChoice': 1, 'typeSpelling': 5},
          },
          {
            'step': 1,
            'lastReviewedAt': 100,
            'games': {'meaningChoice': 4, 'matchCards': 2},
          },
        );
        expect(merged['games'],
            {'meaningChoice': 4, 'typeSpelling': 5, 'matchCards': 2});
        // 순서를 바꿔 합쳐도 같다 - 두 기기가 번갈아 합쳐도 한 값으로 모인다.
        final other = mergedWord(
          {
            'step': 1,
            'lastReviewedAt': 100,
            'games': {'meaningChoice': 4, 'matchCards': 2},
          },
          {
            'step': 1,
            'lastReviewedAt': 100,
            'games': {'meaningChoice': 1, 'typeSpelling': 5},
          },
        );
        expect(other['games'], merged['games']);
      });

      test('복습한 적 없이 게임만 한 단어도 모은다', () {
        expect(
          mergedWord(
            {
              'step': 0,
              'games': {'meaningChoice': 1},
            },
            {
              'step': 0,
              'games': {'meaningChoice': 4, 'matchCards': 2},
            },
          )['games'],
          {'meaningChoice': 4, 'matchCards': 2},
        );
        // 이 기기는 게임만 했고 다른 기기는 복습했다.
        expect(
          mergedWord(
            {
              'step': 0,
              'games': {'meaningChoice': 5},
            },
            {'step': 1, 'dueAt': 5000, 'lastReviewedAt': 100},
          ),
          {
            'step': 1,
            'dueAt': 5000,
            'lastReviewedAt': 100,
            'games': {'meaningChoice': 5},
          },
        );
      });

      test('게임에서 틀려 당긴 기한은 합쳐도 이 기기에 남는다(복습 시각이 같으면 이 기기 것)', () {
        // 게임은 기한만 당기고 복습 시각은 그대로 둔다. 같은 때에 복습한 서버
        // 기록이 이기면, 로그인해서 합치는 순간 당긴 기한이 되돌아간다.
        expect(
          mergedWord(
            {'step': 1, 'dueAt': 1500, 'lastReviewedAt': 100},
            {'step': 1, 'dueAt': 5000, 'lastReviewedAt': 100},
          ),
          {'step': 1, 'dueAt': 1500, 'lastReviewedAt': 100},
        );
      });

      test('두 쪽 다 게임을 한 적이 없으면 그 칸을 만들지 않는다', () {
        final merged = mergedWord(
          {'step': 1, 'lastReviewedAt': 100},
          {'step': 2, 'lastReviewedAt': 200},
        );
        expect(merged, {'step': 2, 'lastReviewedAt': 200});
        expect(merged.containsKey('games'), isFalse);
      });

      test('이상한 값은 버린다', () {
        expect(
          mergedWord(
            {
              'step': 1,
              'lastReviewedAt': 100,
              'games': {'meaningChoice': '세 번', 'matchCards': 2},
            },
            {'step': 1, 'lastReviewedAt': 100, 'games': '없음'},
          )['games'],
          {'matchCards': 2},
        );
      });

      test('기록을 적는 쪽과 칸 이름이 같다: 적은 것을 합쳐서 다시 읽으면 횟수가 남는다', () async {
        // 이 기기: 복습 한 번, 뜻 고르기 두 번.
        SharedPreferences.setMockInitialValues({});
        await WordReviewStore.record(uid, 'w',
            rating: ReviewRating.known, now: DateTime(2026, 12, 1));
        await WordReviewStore.countGamePlay(uid, 'w', game: 'meaningChoice');
        await WordReviewStore.countGamePlay(uid, 'w', game: 'meaningChoice');
        final local =
            (await SharedPreferences.getInstance()).getString(reviewsKey)!;

        // 다른 기기: 더 나중에 복습했고, 짝 맞추기를 한 번 했다.
        SharedPreferences.setMockInitialValues({});
        await WordReviewStore.record(uid, 'w',
            rating: ReviewRating.easy, now: DateTime(2026, 12, 5));
        await WordReviewStore.countGamePlay(uid, 'w', game: 'matchCards');
        final server =
            (await SharedPreferences.getInstance()).getString(reviewsKey)!;

        SharedPreferences.setMockInitialValues({
          reviewsKey: mergeProgressValue(reviewsKey, local, server)! as String,
        });
        final review = (await WordReviewStore.loadAll(uid))['w']!;
        expect(review.lastReviewedAt, DateTime(2026, 12, 5),
            reason: '복습 기록은 더 나중 것');
        expect(review.easyCount, 1);
        expect(review.gamePlayCount('meaningChoice'), 2);
        expect(review.gamePlayCount('matchCards'), 1);
      });
    });

    test('연습 로그는 이 기기 것에 서버에만 있는 것을 덧붙인다', () {
      final merged = mergeProgressValue(
        logKey,
        jsonEncode([
          {'id': 'a'},
          {'id': 'b'},
        ]),
        jsonEncode([
          {'id': 'b'},
          {'id': 'c'},
        ]),
      )! as String;
      expect(jsonDecode(merged), [
        {'id': 'a'},
        {'id': 'b'},
        {'id': 'c'},
      ]);
    });
  });

  group('올리기·받기', () {
    test('로그인한 계정의 기록만 올리고, 바뀐 것만 다시 올린다', () async {
      SharedPreferences.setMockInitialValues({
        xpKey: 40,
        historyKey: jsonEncode({'2026-12-02': 2}),
        // 다른 계정·손님 기록은 올리지 않는다.
        'parrokit.parrot.xp.v2.guest': 999,
        'parrokit.parrot.xp.v2.u2': 777,
      });
      final s = sync();

      expect(await s.push(uid), 2);
      final docs = await firestore
          .collection('users')
          .doc(uid)
          .collection(ProgressCloudSync.collection)
          .get();
      expect(docs.docs.map((d) => d.id).toSet(),
          {'parrot.xp.v2', 'practice.history.v1'});
      expect(
          decodeProgressValue(docs.docs
              .firstWhere((d) => d.id == 'parrot.xp.v2')
              .data()[ProgressCloudSync.valueField]),
          40);

      // 아무것도 안 바뀌면 쓰지 않는다.
      expect(await s.push(uid), 0);

      // 하나만 바뀌면 그 하나만.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(xpKey, 45);
      expect(await s.push(uid), 1);
    });

    test('앱을 다시 깐 기기(빈 기기)에서 받으면 기록이 돌아온다', () async {
      // 첫 기기가 올린다.
      SharedPreferences.setMockInitialValues({
        xpKey: 120,
        reviewsKey: jsonEncode({
          'w1': {'step': 4, 'lastReviewedAt': 900},
        }),
      });
      await sync().push(uid);

      // 앱을 지우고 다시 깐다.
      SharedPreferences.setMockInitialValues({});
      final written = await sync().pull(uid);

      final prefs = await SharedPreferences.getInstance();
      expect(written, 2);
      expect(prefs.getInt(xpKey), 120);
      expect(
          (jsonDecode(prefs.getString(reviewsKey)!) as Map)['w1']['step'], 4);
    });

    test('받을 때 이 기기 것과 합친다', () async {
      SharedPreferences.setMockInitialValues({xpKey: 80});
      await sync().push(uid);

      // 다른 기기: XP가 더 낮고 오늘 기록이 있다.
      SharedPreferences.setMockInitialValues({
        xpKey: 30,
        historyKey: jsonEncode({'2026-12-02': 1}),
      });
      await sync().pull(uid);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(xpKey), 80, reason: 'XP는 큰 쪽');
      expect(prefs.getString(historyKey), isNotNull, reason: '이 기기 기록은 남는다');
    });

    // 받아 합친 값이 서버와 다르면(이 기기가 더 많이 했으면) 그 값은 아직 서버에
    // 없다. 다음 올리기가 올려야 한다. 같을 때만 '올렸다'고 적어 둔다
    // (`mergedText == 서버`). `!=`로 바꿔도 통과했다(정리 잡 반복 686) - 그러면
    // 합친 값을 올린 것으로 적어 두어 서버가 옛 값에 머문다.
    test('받아 합친 값이 서버보다 크면 다음 올리기가 그 값을 올린다', () async {
      SharedPreferences.setMockInitialValues({xpKey: 80});
      await sync().push(uid);

      SharedPreferences.setMockInitialValues({xpKey: 100});
      final s = sync();
      await s.pull(uid);
      expect(await s.push(uid), 1);

      final doc = await firestore
          .collection('users')
          .doc(uid)
          .collection(ProgressCloudSync.collection)
          .doc('parrot.xp.v2')
          .get();
      expect(
          decodeProgressValue(doc.data()![ProgressCloudSync.valueField]), 100);
    });

    test('로그인 안 한 사람은 올리지도 받지도 않는다', () async {
      SharedPreferences.setMockInitialValues(
          {'parrokit.parrot.xp.v2.guest': 10});
      final s = sync();
      expect(await s.push('guest'), 0);
      expect(await s.pull('guest'), 0);
      expect(await s.push(''), 0);
    });
  });

  group('짝이 맞다', () {
    test('담는 키가 백업과 같다', () {
      expect(ProgressCloudSync.keysFor(uid),
          [for (final p in progressKeyPrefixes) '$p$uid']);
    });

    test('규칙이 주인에게만 그 자리를 열고 두 칸만 받는다', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules, contains('match /${ProgressCloudSync.collection}/{docId}'));
      final at =
          rules.indexOf('match /${ProgressCloudSync.collection}/{docId}');
      expect(at, greaterThan(-1));
      // `{docId}`의 괄호에서 끊기지 않게 덩어리를 닫는 줄로 자른다.
      final block = rules.substring(at, rules.indexOf('\n      }', at));
      expect(block, contains('isOwner(userId)'));
      expect(
          block,
          contains("hasOnly(['${ProgressCloudSync.valueField}', "
              "'${ProgressCloudSync.updatedAtField}'])"));
    });

    test('규칙이 받는 문서 id 길이 안에 모든 기록 이름이 든다', () {
      for (final prefix in progressKeyPrefixes) {
        expect(ProgressCloudSync.docIdFor(prefix).length, lessThanOrEqualTo(64),
            reason: prefix);
      }
    });

    test('앱이 로그인할 때 붙인다', () {
      final app = File('lib/core/app/app.dart')
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(app, contains('ProgressCloudSync.instance.attach(uid)'));
    });

    test('탈퇴하면 서버가 users 아래를 통째로 지운다', () {
      // 진도 문서가 탈퇴 뒤에 남지 않는 까닭. 이것이 바뀌면 진도도 따로 지워야 한다.
      final server = File('functions/src/accountDelete.ts').readAsStringSync();
      expect(server, contains('recursiveDelete'));
    });
  });

  // 반복 211: 붙기·자동 올리기·계정 바꾸기(커버리지 78 / 122줄 - 이 갈래가 안 돌았다).
  group('붙기와 자동 올리기', () {
    Future<Map<String, Object?>> serverDocs(String who) async => {
          for (final d in (await firestore
                  .collection('users')
                  .doc(who)
                  .collection(ProgressCloudSync.collection)
                  .get())
              .docs)
            d.id: decodeProgressValue(d.data()[ProgressCloudSync.valueField]),
        };

    test('로그인하면 받아서 합치고 다시 올린다', () async {
      // 서버에 다른 기기 기록이 있다.
      await firestore
          .collection('users')
          .doc(uid)
          .collection(ProgressCloudSync.collection)
          .doc('parrot.xp.v2')
          .set({ProgressCloudSync.valueField: encodeProgressValue(90)});
      SharedPreferences.setMockInitialValues({
        historyKey: jsonEncode({'2026-12-02': 1}),
      });
      final s = sync();
      await s.attach(uid);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(xpKey), 90, reason: '받아서 기기에');
      expect((await serverDocs(uid)).keys,
          containsAll(['parrot.xp.v2', 'practice.history.v1']),
          reason: '기기에만 있던 것도 올린다');
      await s.attach(null);
    });

    test('손님·빈 계정에는 붙지 않는다', () async {
      SharedPreferences.setMockInitialValues(
          {'parrokit.parrot.xp.v2.guest': 5});
      final s = sync();
      await s.attach('guest');
      await s.attach('');
      expect(
          (await firestore.collectionGroup(ProgressCloudSync.collection).get())
              .docs,
          isEmpty);
    });

    test('기록이 바뀌면 5초 모았다가 바뀐 것만 올린다', () {
      fakeAsync((async) {
        SharedPreferences.setMockInitialValues({xpKey: 10});
        final s = sync();
        s.attach(uid);
        async.flushMicrotasks();
        SharedPreferences.getInstance().then((p) => p.setInt(xpKey, 11));
        async.flushMicrotasks();
        parrotXpRevision.value++;
        async.elapse(const Duration(seconds: 4));
        Object? atFour;
        serverDocs(uid).then((d) => atFour = d['parrot.xp.v2']);
        async.flushMicrotasks();
        expect(atFour, 10, reason: '5초가 안 됐으면 아직 안 올린다');
        async.elapse(const Duration(seconds: 2));
        Object? atSix;
        serverDocs(uid).then((d) => atSix = d['parrot.xp.v2']);
        async.flushMicrotasks();
        expect(atSix, 11);
        s.attach(null);
        async.flushMicrotasks();
      });
    });

    test('앱이 뒤로 가면 기다리지 않고 바로 올린다', () async {
      SharedPreferences.setMockInitialValues({xpKey: 10});
      final s = sync();
      await s.attach(uid);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(xpKey, 12);
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();
      expect((await serverDocs(uid))['parrot.xp.v2'], 12);
      await s.attach(null);
    });

    test('떨어지면(로그아웃) 기록이 바뀌어도 안 올린다', () {
      fakeAsync((async) {
        SharedPreferences.setMockInitialValues({xpKey: 10});
        final s = sync();
        s.attach(uid);
        async.flushMicrotasks();
        s.attach(null);
        async.flushMicrotasks();
        SharedPreferences.getInstance().then((p) => p.setInt(xpKey, 99));
        async.flushMicrotasks();
        parrotXpRevision.value++;
        async.elapse(const Duration(seconds: 10));
        Object? after;
        serverDocs(uid).then((d) => after = d['parrot.xp.v2']);
        async.flushMicrotasks();
        expect(after, 10);
      });
    });

    test('계정을 바꾸면 앞 계정 것을 먼저 올리고, 새 계정은 처음부터 맞춘다', () async {
      SharedPreferences.setMockInitialValues({
        xpKey: 10,
        'parrokit.parrot.xp.v2.u2': 3,
      });
      final s = sync();
      await s.attach(uid);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(xpKey, 20);
      await s.attach('u2');
      expect((await serverDocs(uid))['parrot.xp.v2'], 20, reason: '떠나기 전에 올렸다');
      expect((await serverDocs('u2'))['parrot.xp.v2'], 3);
      await s.attach(null);
    });

    // 새 폰에서 로그인한 순간 망이 흔들려 서버 기록을 못 받으면, 그 뒤 연습 한
    // 번이 거의 빈 기록으로 서버의 옛 기록을 덮었다(안드로이드 점검 208번).
    group('서버 기록을 아직 못 받았으면', () {
      late bool offline;
      ProgressCloudSync newPhone() => ProgressCloudSync(
            firestore: firestore,
            prefs: () async {
              if (offline) throw StateError('못 받음');
              return SharedPreferences.getInstance();
            },
          );

      setUp(() async {
        offline = true;
        final docs = firestore
            .collection('users')
            .doc(uid)
            .collection(ProgressCloudSync.collection);
        await docs
            .doc('parrot.xp.v2')
            .set({ProgressCloudSync.valueField: encodeProgressValue(5000)});
        await docs.doc('practice.history.v1').set({
          ProgressCloudSync.valueField:
              encodeProgressValue(jsonEncode({'2026-12-01': 7})),
        });
      });

      Future<void> practiceOnce() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(xpKey, 15);
        await prefs.setString(historyKey, jsonEncode({'2026-12-23': 1}));
      }

      test('올리기 전에 먼저 받아 합친다', () async {
        final s = newPhone();
        await s.attach(uid);
        offline = false;
        await practiceOnce();
        await s.flush();

        final server = await serverDocs(uid);
        expect(server['parrot.xp.v2'], 5000);
        expect(jsonDecode(server['practice.history.v1']! as String),
            {'2026-12-01': 7, '2026-12-23': 1});
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(xpKey), 5000);
        await s.attach(null);
      });

      test('여전히 못 받으면 아무것도 올리지 않는다', () async {
        final s = newPhone();
        await s.attach(uid);
        await practiceOnce();
        await s.flush();
        expect((await serverDocs(uid))['parrot.xp.v2'], 5000);
        offline = false;
        await s.attach(null);
      });

      test('앱으로 돌아오면 다시 받는다', () async {
        final s = newPhone();
        await s.attach(uid);
        offline = false;
        s.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await pumpEventQueue();
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(xpKey), 5000);
        await s.attach(null);
      });
    });

    test('받은 문장 복습·연습 로그도 화면에 알린다', () async {
      await firestore
          .collection('users')
          .doc(uid)
          .collection(ProgressCloudSync.collection)
          .doc('parrot.xp.v2')
          .set({ProgressCloudSync.valueField: encodeProgressValue(90)});
      final before = (
        SentenceReviewStore.revision.value,
        PracticeLogStore.revision.value,
      );
      final s = sync();
      await s.attach(uid);
      expect(SentenceReviewStore.revision.value, greaterThan(before.$1));
      expect(PracticeLogStore.revision.value, greaterThan(before.$2));
      await s.attach(null);
    });

    test('문장 복습을 적어도 5초 뒤 올린다', () {
      fakeAsync((async) {
        SharedPreferences.setMockInitialValues({xpKey: 10});
        final s = sync();
        s.attach(uid);
        async.flushMicrotasks();
        SharedPreferences.getInstance().then((p) => p.setInt(xpKey, 11));
        async.flushMicrotasks();
        SentenceReviewStore.revision.value++;
        async.elapse(const Duration(seconds: 6));
        Object? after;
        serverDocs(uid).then((d) => after = d['parrot.xp.v2']);
        async.flushMicrotasks();
        expect(after, 11);
        s.attach(null);
        async.flushMicrotasks();
      });
    });

    test('같은 계정으로 다시 붙으면 아무 일도 안 한다', () async {
      SharedPreferences.setMockInitialValues({xpKey: 10});
      final s = sync();
      await s.attach(uid);
      await firestore
          .collection('users')
          .doc(uid)
          .collection(ProgressCloudSync.collection)
          .doc('parrot.xp.v2')
          .delete();
      await s.attach(uid);
      expect((await serverDocs(uid)).containsKey('parrot.xp.v2'), isFalse);
      await s.attach(null);
    });
  });

  // 같은 계정을 두 기기에서 켜 둔 채 쓰면, 뒤에 올린 쪽이 앞 기기가 올린 것을
  // 통째로 덮었다(안드로이드 점검 211번).
  group('두 기기를 함께 쓸 때', () {
    const activityKey = 'parrokit.sentence_activity.v1.$uid';
    const xpDayKey = 'parrokit.parrot.xp_day.v1.$uid';

    late SharedPreferences phonePrefs, tabletPrefs;
    late ProgressCloudSync phone, tablet;

    Future<SharedPreferences> device(Map<String, Object> values) async {
      SharedPreferences.resetStatic();
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    /// 둘 다 [values]를 갖고, 서버와 맞춘 채 켜져 있다.
    Future<void> bothOn(Map<String, Object> values) async {
      phonePrefs = await device(values);
      tabletPrefs = await device(values);
      phone = ProgressCloudSync(
          firestore: firestore, prefs: () async => phonePrefs);
      tablet = ProgressCloudSync(
          firestore: firestore, prefs: () async => tabletPrefs);
      await phone.pull(uid);
      await phone.push(uid);
      await tablet.pull(uid);
      expect(await tablet.push(uid), 0);
    }

    Future<Object?> onServer(String prefix) async =>
        decodeProgressValue((await firestore
                .collection('users')
                .doc(uid)
                .collection(ProgressCloudSync.collection)
                .doc(ProgressCloudSync.docIdFor(prefix))
                .get())
            .data()?[ProgressCloudSync.valueField]);

    Map decoded(Object? raw) => jsonDecode(raw! as String) as Map;

    test('뒤에 올린 기기가 앞 기기의 기록을 덮지 않고, 받아서 제 것도 고친다', () async {
      await bothOn({
        xpKey: 100,
        historyKey: jsonEncode({'2026-12-01': 3}),
      });
      await phonePrefs.setInt(xpKey, 160);
      await phonePrefs.setString(
          historyKey, jsonEncode({'2026-12-01': 3, '2026-12-22': 9}));
      await phone.push(uid);

      await tabletPrefs.setInt(xpKey, 102);
      await tabletPrefs.setString(
          historyKey, jsonEncode({'2026-12-01': 3, '2026-12-23': 1}));
      final heard = parrotXpRevision.value;
      await tablet.push(uid);

      const all = {'2026-12-01': 3, '2026-12-22': 9, '2026-12-23': 1};
      expect(await onServer('parrokit.parrot.xp.v2.'), 160);
      expect(decoded(await onServer('parrokit.practice.history.v1.')), all);
      expect(tabletPrefs.getInt(xpKey), 160);
      expect(decoded(tabletPrefs.getString(historyKey)), all);
      expect(parrotXpRevision.value, greaterThan(heard), reason: '화면에 알린다');
      expect(await tablet.push(uid), 0, reason: '맞춘 뒤에는 더 올릴 것이 없다');
    });

    test('다른 문장만 바뀌었으면 이 기기에서 끈 좋아요가 되살아나지 않는다', () async {
      final both = {
        's1': {'liked': true, 'lastPracticedAt': 100},
        's2': {'practiceCount': 1, 'lastPracticedAt': 100},
      };
      await bothOn({activityKey: jsonEncode(both)});
      await phonePrefs.setString(
          activityKey,
          jsonEncode({
            ...both,
            's2': {'practiceCount': 5, 'lastPracticedAt': 500},
          }));
      await phone.push(uid);
      await tabletPrefs.setString(
          activityKey,
          jsonEncode({
            ...both,
            's1': {'lastPracticedAt': 100},
          }));
      await tablet.push(uid);

      final server = decoded(await onServer('parrokit.sentence_activity.v1.'));
      expect(server['s1']['liked'], isNull);
      expect(server['s2']['practiceCount'], 5);
    });

    test('폰에서 적은 메모는 태블릿에서 그 문장을 연습해도 남는다', () async {
      const before = SentenceActivity(practiceCount: 10, practicePoints: 20);
      String one(SentenceActivity a) => jsonEncode({'s1': a.toJson()});
      await bothOn({activityKey: one(before)});
      await phonePrefs.setString(activityKey, one(before.copyWith(memo: '메모')));
      await phone.push(uid);
      await tabletPrefs.setString(
          activityKey,
          one(before.copyWith(
              practiceCount: 11,
              practicePoints: 23,
              lastPracticedAt: DateTime(2026, 12, 23))));
      await tablet.push(uid);

      final server = SentenceActivity.fromJson(
          decoded(await onServer('parrokit.sentence_activity.v1.'))['s1']);
      expect(server.memo, '메모');
      expect(server.practicePoints, 23);
    });

    // 폰을 켜 둔 채 태블릿에서 연습하면 폰의 홈은 앱을 끄고 켤 때까지 '0 / 5번'
    // 이었다(손님 눈 목록 39 '바3', 12-26).
    test('한참 떠났다 돌아온 폰은 태블릿에서 한 것을 받고, 바꾼 목표도 따른다', () async {
      await bothOn({
        xpKey: 100,
        goalKey: 5,
        historyKey: jsonEncode({'2026-12-25': 3}),
      });
      await phone.attach(uid);
      await tabletPrefs.setInt(xpKey, 130);
      await tabletPrefs.setInt(goalKey, 10);
      await tabletPrefs.setString(
          historyKey, jsonEncode({'2026-12-25': 3, '2026-12-26': 5}));
      await tablet.push(uid);
      expect(phonePrefs.getInt(xpKey), 100);

      final heard = parrotXpRevision.value;
      await refreshStudyAfterAway(phone);
      expect(phonePrefs.getInt(xpKey), 130);
      expect(phonePrefs.getInt(goalKey), 10);
      expect(decoded(phonePrefs.getString(historyKey)),
          {'2026-12-25': 3, '2026-12-26': 5});
      expect(parrotXpRevision.value, greaterThan(heard));
      await phone.attach(null);
    });

    test('돌아왔을 때 이 폰에서 끈 좋아요와 아직 못 올린 연습은 그대로다', () async {
      final both = {
        's1': {'liked': true, 'lastPracticedAt': 100},
        's2': {'practiceCount': 1, 'lastPracticedAt': 100},
      };
      await bothOn({activityKey: jsonEncode(both), xpKey: 100});
      await phone.attach(uid);
      await phonePrefs.setInt(xpKey, 140);
      await phonePrefs.setString(
          activityKey,
          jsonEncode({
            ...both,
            's1': {'lastPracticedAt': 100},
          }));
      await tabletPrefs.setString(
          activityKey,
          jsonEncode({
            ...both,
            's2': {'practiceCount': 5, 'lastPracticedAt': 500},
          }));
      await tablet.push(uid);

      await phone.refresh();
      final mine = decoded(phonePrefs.getString(activityKey));
      expect(mine['s1']['liked'], isNull);
      expect(mine['s2']['practiceCount'], 5);
      expect(await onServer('parrokit.parrot.xp.v2.'), 140);
      await phone.attach(null);
    });

    test('로그인 안 했으면 돌아와도 받지 않는다', () async {
      await sync().refresh();
    });

    test('돌아오면 보이는 문장·단어 목록도 다시 읽는다', () async {
      final sentences = SentenceActivityStore.revision.value;
      final words = MyWordStore.revision.value;
      await refreshStudyAfterAway(sync());
      expect(SentenceActivityStore.revision.value, sentences + 1);
      expect(MyWordStore.revision.value, words + 1);
    });

    test('하루 목표는 바꾼 기기 것을 따른다', () async {
      await bothOn({goalKey: 5, xpKey: 10});
      await phonePrefs.setInt(goalKey, 3);
      await phone.push(uid);
      await tabletPrefs.setInt(xpKey, 11);
      await tablet.push(uid);
      expect(await onServer('parrokit.practice.daily_goal.v1.'), 3);
    });

    test('올리지 못했으면 다음에 다시 올린다', () async {
      await bothOn({xpKey: 10});
      await tabletPrefs.setInt(xpKey, 12);
      final flaky = _FailOnce(firestore);
      final s =
          ProgressCloudSync(firestore: flaky, prefs: () async => tabletPrefs);
      await expectLater(s.push(uid), throwsStateError);
      expect(await s.push(uid), 1);
      expect(await onServer('parrokit.parrot.xp.v2.'), 12);
    });

    test('올리는 사이에 더 연습한 것도 잃지 않는다', () async {
      await bothOn({
        historyKey: jsonEncode({'2026-12-01': 1})
      });
      await phonePrefs.setString(
          historyKey, jsonEncode({'2026-12-01': 1, '2026-12-02': 1}));
      await phone.push(uid);
      await tabletPrefs.setString(
          historyKey, jsonEncode({'2026-12-01': 1, '2026-12-03': 1}));
      final busy = _WhilePushing(firestore, () async {
        await tabletPrefs.setString(
            historyKey, jsonEncode({'2026-12-01': 1, '2026-12-03': 2}));
      });
      await ProgressCloudSync(firestore: busy, prefs: () async => tabletPrefs)
          .push(uid);
      expect(decoded(tabletPrefs.getString(historyKey)),
          {'2026-12-01': 1, '2026-12-02': 1, '2026-12-03': 2});
    });

    group('합치는 규칙', () {
      Map merged(String key, Map local, Map server) => decoded(
          mergeProgressValue(key, jsonEncode(local), jsonEncode(server)));

      test('하루 성취는 날이 다르면 섞지 않고 더 늦은 날 것만 둔다', () {
        const today = {'day': '2026-12-23', 'firstPractice': true};
        const yesterday = {'day': '2026-12-22', 'goal': true, 'words': true};
        expect(merged(xpDayKey, today, yesterday), today);
        expect(merged(xpDayKey, yesterday, today), today);
        // 앞에 0이 없는 날짜라 글자로 견주면 9일이 10일을 이겼다(12-26).
        const ninth = {'day': '2026-12-9', 'goal': true};
        const tenth = {'day': '2026-12-10', 'firstPractice': true};
        expect(merged(xpDayKey, ninth, tenth), tenth);
        expect(merged(xpDayKey, tenth, ninth), tenth);
        expect(merged(xpDayKey, today, {'day': '2026-12-23', 'goal': true}),
            {...today, 'goal': true},
            reason: '같은 날이면 모은다');
      });

      test('문장 기록: 쌓인 수는 큰 쪽, 메모는 없는 쪽이 지우지 않는다', () {
        const old = SentenceActivity(
            practiceCount: 20, practicePoints: 40, topLevel: 3, memo: '메모');
        final recent = SentenceActivity(
            practiceCount: 1,
            practicePoints: 3,
            topLevel: 1,
            lastPracticedAt: DateTime(2026, 12, 23));
        for (final (l, s) in [(old, recent), (recent, old)]) {
          final a = SentenceActivity.fromJson(merged(
              activityKey, {'s1': l.toJson()}, {'s1': s.toJson()})['s1']);
          expect((a.practiceCount, a.practicePoints, a.topLevel, a.memo),
              (20, 40, 3, '메모'));
          expect(a.lastPracticedAt, DateTime(2026, 12, 23));
        }
      });

      // 옛 기록에는 점수가 없고 횟수 × 2로 읽는다.
      test('문장 기록: 점수가 없던 옛 기록의 몫도 지킨다', () {
        final a = SentenceActivity.fromJson(merged(activityKey, {
          's1': {'practiceCount': 30, 'lastPracticedAt': 1},
        }, {
          's1': {
            'practiceCount': 2,
            'practicePoints': 5,
            'lastPracticedAt': 2,
          },
        })['s1']);
        expect(a.practiceScore, 60);
      });

      test('연습 로그는 시각 차례로 둔다', () {
        final list = jsonDecode(mergeProgressValue(
          logKey,
          jsonEncode([
            {'at': 1},
            {'at': 5},
          ]),
          jsonEncode([
            {'at': 1},
            {'at': 3},
          ]),
        )! as String);
        expect(
            list,
            [
              {'at': 1},
              {'at': 3},
              {'at': 5},
            ],
            reason: '넘치면 앞에서부터 버린다. 뒤섞이면 새것이 버려진다');
      });
    });
  });

  // 남은 갈래(정리 잡 반복 550).
  group('남은 갈래', () {
    Future<Map<String, Object?>> docs(String who) async => {
          for (final d in (await firestore
                  .collection('users')
                  .doc(who)
                  .collection(ProgressCloudSync.collection)
                  .get())
              .docs)
            d.id: decodeProgressValue(d.data()[ProgressCloudSync.valueField]),
        };

    test('최근 칸이 글(시각 글)이어도 더 늦은 쪽, 한쪽에만 있으면 그쪽', () {
      final merged = mergeProgressValue(
        reviewsKey,
        jsonEncode({
          'w1': {'step': 1, 'lastReviewedAt': '2026-12-01T09:00:00Z'},
          'w2': {'step': 3, 'lastReviewedAt': '2026-12-03T09:00:00Z'},
          'w3': {'step': 4},
          'w4': {'step': 5, 'lastReviewedAt': '2026-12-01T00:00:00Z'},
        }),
        jsonEncode({
          'w1': {'step': 2, 'lastReviewedAt': '2026-12-02T09:00:00Z'},
          'w2': {'step': 1, 'lastReviewedAt': '2026-12-02T09:00:00Z'},
          'w3': {'step': 9, 'lastReviewedAt': '2026-11-01T00:00:00Z'},
          // 첫 칸(lastReviewedAt)이 이 기기에만 있으면 거기서 정한다. 뒤 칸만
          // 보면 서버 쪽 updatedAt 때문에 서버로 갈 수 있다.
          'w4': {'step': 8, 'updatedAt': '2026-12-09T00:00:00Z'},
        }),
      )! as String;
      final words = jsonDecode(merged) as Map;
      expect(words['w1']['step'], 2, reason: '서버 쪽 글이 더 늦다');
      expect(words['w2']['step'], 3, reason: '이 기기 쪽 글이 더 늦다');
      expect(words['w3']['step'], 9, reason: '시각이 서버에만 있다');
      expect(words['w4']['step'], 5, reason: '시각이 이 기기에만 있다');
    });

    // 칸을 고르는 조건의 `&&`(정리 잡 반복 626). 셋을 각각 `||`로 바꿔도 다
    // 통과했다 - 숫자 시각이 한쪽에만 있으면 없는 쪽과 견주다 터지고, 첫 칸이
    // 양쪽 다 비었을 때 다음 칸을 보지 않고 아무 쪽이나 고른다.
    test('숫자 시각이 한쪽에만 있거나 첫 칸이 둘 다 비면 다음 칸으로 정한다', () {
      final merged = mergeProgressValue(
        reviewsKey,
        jsonEncode({
          'n1': {'step': 1, 'lastReviewedAt': 100},
          'n2': {'step': 2, 'lastPracticedAt': 900},
          'n3': {'step': 3, 'lastPracticedAt': 100},
        }),
        jsonEncode({
          'n1': {'step': 7},
          'n2': {'step': 8, 'lastPracticedAt': 100},
          'n3': {'step': 9, 'lastPracticedAt': 900},
        }),
      )! as String;
      final words = jsonDecode(merged) as Map;
      expect(words['n1']['step'], 1, reason: '숫자 시각이 이 기기에만 있다');
      expect(words['n2']['step'], 2, reason: '첫 칸이 둘 다 비고 다음 칸은 이 기기 쪽이 늦다');
      expect(words['n3']['step'], 9, reason: '첫 칸이 둘 다 비고 다음 칸은 서버 쪽이 늦다');
    });

    test('앱이 끝나도(detached) 바로 올리고, 앞으로 와서는(resumed) 안 올린다', () async {
      SharedPreferences.setMockInitialValues({xpKey: 10});
      final s = sync();
      await s.attach(uid);
      final prefs = await SharedPreferences.getInstance();

      await prefs.setInt(xpKey, 11);
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect((await docs(uid))['parrot.xp.v2'], 10, reason: '앞으로 와서는 안 올린다');

      s.didChangeAppLifecycleState(AppLifecycleState.detached);
      await pumpEventQueue();
      expect((await docs(uid))['parrot.xp.v2'], 11);
      await s.attach(null);
    });

    test('너무 큰 기록은 올리지 않고 나머지는 올린다', () async {
      SharedPreferences.setMockInitialValues({
        xpKey: 10,
        logKey: 'x' * (ProgressCloudSync.maxEncodedBytes + 1),
      });
      final s = sync();
      final count = await s.push(uid);
      final server = await docs(uid);
      expect(server['parrot.xp.v2'], 10);
      expect(server.keys.where((k) => k.startsWith('practice_log')), isEmpty);
      expect(count, 1);
    });
  });
}
