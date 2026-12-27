import 'dart:async';
import 'package:fake_async/fake_async.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';

/// 서버를 부르지 않고 응답을 정해 두는 가짜 함수.
class _FakeFunctions extends Fake implements FirebaseFunctions {
  _FakeFunctions(this.respond);

  final Object? Function(Map<String, Object?> data) respond;
  final calls = <Map<String, Object?>>[];
  final names = <String>[];

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    names.add(name);
    return _FakeCallable(this);
  }
}

class _FakeCallable extends Fake implements HttpsCallable {
  _FakeCallable(this.owner);

  final _FakeFunctions owner;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    final data = Map<String, Object?>.from(parameters as Map);
    owner.calls.add(data);
    return _FakeResult<T>(owner.respond(data) as T);
  }
}

/// 서버가 영영 대답하지 않는 상황(5차 446).
class _SilentFunctions extends Fake implements FirebaseFunctions {
  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _SilentCallable();
}

class _SilentCallable extends Fake implements HttpsCallable {
  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) =>
      Completer<HttpsCallableResult<T>>().future;
}

/// 첫 호출은 영영 대답하지 않고, 두 번째부터 답한다(5차 454).
class _SlowFirstFunctions extends Fake implements FirebaseFunctions {
  int calls = 0;

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _SlowFirstCallable(this);
}

class _SlowFirstCallable extends Fake implements HttpsCallable {
  _SlowFirstCallable(this.owner);

  final _SlowFirstFunctions owner;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) {
    owner.calls++;
    if (owner.calls == 1) return Completer<HttpsCallableResult<T>>().future;
    return Future.value(
        _FakeResult<T>({'remainingToday': 3, 'dailyLimit': 10} as T));
  }
}

class _FakeResult<T> extends Fake implements HttpsCallableResult<T> {
  _FakeResult(this.data);

  @override
  final T data;
}

FirebaseFunctionsException _error(String code) =>
    FirebaseFunctionsException(code: code, message: code);

void main() {
  test('번역 제안은 suggestSentenceInfo에 suggest로 묻고 남은 횟수를 기억한다', () async {
    final functions = _FakeFunctions((_) => {
          'translation': '안녕하세요',
          'pronunciation': '헬로',
          'remainingToday': 7,
          'dailyLimit': 10,
        });
    final assist = CloudSentenceAssist(functions: functions);
    expect(assist.remainingToday, isNull);

    final s = await assist.suggest(language: 'en', text: 'Hello');

    expect(functions.names.single, 'suggestSentenceInfo');
    expect(functions.calls.single,
        {'mode': 'suggest', 'language': 'en', 'text': 'Hello'});
    expect(s.translation, '안녕하세요');
    expect(s.pronunciation, '헬로');
    expect(assist.remainingToday, 7);
    expect(assist.dailyLimit, 10);
  });

  test('빈 칸 채우기는 complete로 묻고 셋을 돌려준다', () async {
    final functions = _FakeFunctions((_) => {
          'text': 'こんにちは',
          'translation': '안녕하세요',
          'pronunciation': '곤니치와',
          'remainingToday': 3,
        });
    final assist = CloudSentenceAssist(functions: functions);

    final filled = await assist.complete(language: 'ja', translation: '안녕하세요');

    expect(functions.calls.single, {
      'mode': 'complete',
      'language': 'ja',
      'text': '',
      'translation': '안녕하세요',
      'pronunciation': '',
      'word': false,
    });
    expect(filled.text, 'こんにちは');
    expect(filled.pronunciation, '곤니치와');
    expect(assist.remainingToday, 3);
  });

  // 어제 다 쓴 사람이 다음 날 열면 서버가 새 횟수를 알려 줄 때까지 '오늘 횟수를
  // 다 썼어요'로 막혀 있었다(손님 눈 목록 31 '르2', 12-26).
  test('받아 둔 횟수는 한국 자정이 지나면 모르는 것이 된다', () async {
    var now = DateTime.utc(2026, 12, 26, 14, 50); // 한국 23시 50분
    newDayClock = () => now;
    addTearDown(() => newDayClock = DateTime.now);
    var spent = true;
    final functions = _FakeFunctions((_) => spent
        ? {
            'remainingToday': 0,
            'examplesRemainingToday': 0,
            'dailyLimit': 3,
            'exampleDailyLimit': 10,
          }
        : throw _error('resource-exhausted'));
    final assist = CloudSentenceAssist(functions: functions);
    await assist.refreshUsage();
    expect(assist.remainingToday, 0);
    expect(assist.examplesRemainingToday, 0);

    now = now.add(const Duration(minutes: 11)); // 한국 0시 1분
    expect(assist.remainingToday, isNull);
    expect(assist.examplesRemainingToday, isNull);
    expect(assist.dailyLimit, 3, reason: '한도는 날마다 같다');

    // 새 날에 뜻·발음이 거절되면 그쪽만 0이다. 어제 다 쓴 예문은 여전히 모른다.
    spent = false;
    await expectLater(assist.suggest(language: 'en', text: 'Hello'),
        throwsA(isA<SentenceAssistQuotaExceeded>()));
    expect(assist.remainingToday, 0);
    expect(assist.examplesRemainingToday, isNull);
  });

  test('응답에 없는 값은 null로 둔다', () async {
    final assist = CloudSentenceAssist(functions: _FakeFunctions((_) => {}));
    final s = await assist.suggest(language: 'en', text: 'Hi');
    expect(s.translation, isNull);
    expect(s.pronunciation, isNull);
    expect(assist.remainingToday, isNull);
  });

  test('남은 횟수 조회는 status로 묻는다', () async {
    final functions =
        _FakeFunctions((_) => {'remainingToday': 5, 'dailyLimit': 10});
    final assist = CloudSentenceAssist(functions: functions);
    await assist.refreshUsage();
    expect(functions.calls.single, {'mode': 'status'});
    expect(assist.remainingToday, 5);
    expect(assist.dailyLimit, 10);
  });

  test('남은 횟수 조회가 실패해도 예외를 밖으로 내지 않는다', () async {
    final assist = CloudSentenceAssist(
        functions: _FakeFunctions((_) => throw _error('internal')));
    await assist.refreshUsage();
    expect(assist.remainingToday, isNull);
  });

  test('하루 한도를 넘으면 QuotaExceeded로 바꾸고 남은 횟수를 0으로', () async {
    final assist = CloudSentenceAssist(
        functions: _FakeFunctions((_) => throw _error('resource-exhausted')));
    await expectLater(assist.suggest(language: 'en', text: 'Hi'),
        throwsA(isA<SentenceAssistQuotaExceeded>()));
    expect(assist.remainingToday, 0);
  });

  test('로그인하지 않았으면 로그인 안내로 바꾼다', () async {
    final assist = CloudSentenceAssist(
        functions: _FakeFunctions((_) => throw _error('unauthenticated')));
    await expectLater(
        assist.complete(language: 'en', pronunciation: '헬로'),
        throwsA(isA<SentenceAssistUnavailable>()
            .having((e) => e.reason, 'reason', '로그인하면 쓸 수 있어요.')));
  });

  test('다른 서버 오류는 그대로 올린다', () async {
    final assist = CloudSentenceAssist(
        functions: _FakeFunctions((_) => throw _error('internal')));
    await expectLater(assist.suggest(language: 'en', text: 'Hi'),
        throwsA(isA<FirebaseFunctionsException>()));
  });

  test('응답이 맵이 아니면 실패로 본다', () async {
    final assist =
        CloudSentenceAssist(functions: _FakeFunctions((_) => 'oops'));
    await expectLater(
        assist.suggest(language: 'en', text: 'Hi'), throwsA(isA<StateError>()));
  });

  test('서버가 대답하지 않으면 횟수 조회를 접는다(5차 446)', () {
    // 전에는 기다림에 끝이 없어서 '횟수 확인 중…'이 영영 남았다.
    fakeAsync((async) {
      final assist = CloudSentenceAssist(functions: _SilentFunctions());
      var done = false;
      assist.refreshUsage().then((_) => done = true);

      async.elapse(const Duration(seconds: 7));
      expect(done, isFalse, reason: '아직 기다리는 중');

      // 한 번 접히면 조용히 한 번 더 묻는다(5차 454). 두 번째도 대답이
      // 없으면 그때 끝낸다.
      async.elapse(CloudSentenceAssist.usageTimeout);
      expect(done, isFalse, reason: '한 번 더 묻는 중');

      async.elapse(CloudSentenceAssist.usageTimeout);
      expect(done, isTrue, reason: '두 번 다 대답이 없으면 접는다');
      // 못 읽었으므로 숫자는 비어 있고, 화면은 '다시 확인'을 보여 준다.
      expect(assist.remainingToday, isNull);
    });
  });

  test('뜻 채우기도 끝없이 기다리지 않는다(5차 446)', () {
    fakeAsync((async) {
      final assist = CloudSentenceAssist(functions: _SilentFunctions());
      Object? thrown;
      assist
          .suggest(language: 'en', text: 'Hello')
          .catchError((Object e) => throw e)
          .onError((Object e, _) {
        thrown = e;
        return SentenceSuggestion();
      });

      async.elapse(
          CloudSentenceAssist.suggestTimeout + const Duration(seconds: 1));
      expect(thrown, isA<TimeoutException>());
    });
  });

  test('횟수 조회는 짧게, 글 만들기는 길게 기다린다', () {
    expect(CloudSentenceAssist.usageTimeout,
        lessThan(CloudSentenceAssist.suggestTimeout));
  });

  test('첫 조회가 접히면 조용히 한 번 더 묻는다(5차 454)', () {
    // 서버가 쉬다 깨는 첫 호출은 15초를 넘긴다. 전에는 사용자가
    // '탭해서 다시 확인'을 직접 눌러야 숫자가 떴다.
    fakeAsync((async) {
      final functions = _SlowFirstFunctions();
      final assist = CloudSentenceAssist(functions: functions);
      assist.refreshUsage();

      async.elapse(
          CloudSentenceAssist.usageTimeout + const Duration(seconds: 1));
      async.flushMicrotasks();

      expect(functions.calls, 2, reason: '한 번 더 물었다');
      expect(assist.remainingToday, 3);
    });
  });

  test('첫 조회가 오류로 끝나면 다시 묻지 않는다', () {
    // 시간이 모자라서가 아니라 서버가 거절한 것이면 또 물어도 같다.
    final functions = _FakeFunctions((_) => throw _error('internal'));
    final assist = CloudSentenceAssist(functions: functions);
    return assist.refreshUsage().then((_) {
      expect(functions.calls.length, 1);
    });
  });

  test('예문 한도를 다 쓰면 예문 쪽만 0으로 적는다(5차 517)', () async {
    // 서버는 두 한도 모두 resource-exhausted로 거절한다. 전에는 어느
    // 쪽이든 뜻·발음 횟수를 0으로 적어서, 예문을 다 쓴 사람의 '뜻·발음
    // 채우기'까지 꺼졌다.
    final functions = _FakeFunctions((_) => throw _error('resource-exhausted'));
    final assist = CloudSentenceAssist(functions: functions);

    await expectLater(
      assist.suggestWord(language: '영어', word: 'huge', count: 3),
      throwsA(isA<SentenceAssistQuotaExceeded>()
          .having((e) => e.examples, 'examples', isTrue)),
    );
    expect(assist.examplesRemainingToday, 0);
    expect(assist.remainingToday, isNull, reason: '뜻·발음 횟수는 건드리지 않는다');
  });

  test('뜻·발음 한도를 다 쓰면 그쪽만 0으로 적는다(5차 517)', () async {
    final functions = _FakeFunctions((_) => throw _error('resource-exhausted'));
    final assist = CloudSentenceAssist(functions: functions);

    await expectLater(
      assist.suggestWord(language: '영어', word: 'huge', count: 0),
      throwsA(isA<SentenceAssistQuotaExceeded>()
          .having((e) => e.examples, 'examples', isFalse)),
    );
    expect(assist.remainingToday, 0);
    expect(assist.examplesRemainingToday, isNull);
  });

  test('적어 둔 뜻이 있으면 다듬어 함께 보내고, 비었으면 안 보낸다(2026-12-02)', () async {
    final functions = _FakeFunctions((_) => {'examples': []});
    final assist = CloudSentenceAssist(functions: functions);

    await assist.suggestWord(
        language: '영어', word: 'run', meaning: '  달리다; 운영하다 ', count: 2);
    expect(functions.calls.last['meaning'], '달리다; 운영하다');
    expect(functions.calls.last['text'], 'run');

    await assist.suggestWord(language: '영어', word: 'run', meaning: '   ');
    expect(functions.calls.last.containsKey('meaning'), isFalse);
    await assist.suggestWord(language: '영어', word: 'run');
    expect(functions.calls.last.containsKey('meaning'), isFalse);
  });

  test('예문을 쓰는 부름인지 서버와 같은 규칙으로 가린다(5차 517)', () {
    expect(assistCallWantsExamples({'mode': 'word', 'count': 1}), isTrue);
    expect(assistCallWantsExamples({'mode': 'word'}), isTrue);
    expect(assistCallWantsExamples({'mode': 'word', 'count': 0}), isFalse);
    expect(assistCallWantsExamples({'mode': 'suggest'}), isFalse);
    expect(assistCallWantsExamples({'mode': 'transliterate'}), isFalse);
  });

  // 서버가 돌려준 예문 목록에서 쓸 수 없는 것은 건너뛴다(정리 잡 반복 799,
  // `&&`·`||` 바꾸기). 빈 예문·글이 아닌 예문을 넣어 보는 테스트가 없어서
  // `text is! String || text.trim().isEmpty`를 `&&`로 바꿔도 다 통과했다 -
  // 그러면 빈 예문이 단어장에 들어가고, 글이 아닌 값에서는 넘어진다.
  test('예문은 다듬어 받고, 빈 것·글이 아닌 것·모양이 다른 것은 건너뛴다', () async {
    final functions = _FakeFunctions((_) => {
          'examples': [
            {'text': '  I run daily. ', 'translation': ' 나는 매일 달린다. '},
            {'text': '   ', 'translation': '빈 예문'},
            {'text': 3, 'translation': '숫자'},
            {'translation': '글 없음'},
            '모양이 다름',
            {'text': 'Run!'},
          ],
        });
    final assist = CloudSentenceAssist(functions: functions);

    final got = await assist.suggestWord(language: '영어', word: 'run', count: 2);
    expect(got.examples.map((e) => (e.text, e.translation)).toList(), [
      ('I run daily.', '나는 매일 달린다.'),
      ('Run!', ''),
    ]);
  });

  // 예전 서버는 80자에서 말없이 잘라, 긴 문장의 뜻이 반만 왔다. 새 서버는 받는
  // 길이를 알려 준다(손님 눈 목록 31 '그2').
  group('긴 글', () {
    final long = 'a' * 100;
    _FakeFunctions server({int? maxTextLength}) => _FakeFunctions((data) => {
          'remainingToday': 3,
          'dailyLimit': 3,
          if (maxTextLength != null) 'maxTextLength': maxTextLength,
          if (data['mode'] == 'complete') 'translation': '뜻',
        });

    test('길이를 안 알려 주는 서버에는 80자가 넘으면 보내지 않는다', () async {
      final functions = server();
      final assist = CloudSentenceAssist(functions: functions);
      await expectLater(
          assist.complete(language: '영어', text: long),
          throwsA(isA<SentenceAssistTooLong>()
              .having((e) => e.maxLength, 'maxLength', 80)));
      expect(functions.calls.map((c) => c['mode']), ['status'],
          reason: '횟수를 쓰면 안 된다');
    });

    test('길이를 알려 주는 서버에는 그 길이까지 통째로 보낸다', () async {
      final functions = server(maxTextLength: 200);
      final assist = CloudSentenceAssist(functions: functions);
      final filled = await assist.complete(language: '영어', text: long);
      expect(filled.translation, '뜻');
      expect(functions.calls.last['text'], long);
      await expectLater(
          assist.complete(language: '영어', text: 'a' * 201),
          throwsA(isA<SentenceAssistTooLong>()
              .having((e) => e.maxLength, 'maxLength', 200)));
    });

    test('짧은 원문에 붙은 긴 뜻은 막지 않는다', () async {
      final functions = server();
      final assist = CloudSentenceAssist(functions: functions);
      await assist.complete(language: '영어', text: 'run', translation: long);
      expect(functions.calls.single['mode'], 'complete');
    });

    test('서버에 못 물어봤으면 길다고 하지 않고 진짜 까닭을 던진다', () async {
      final functions = _FakeFunctions((_) => throw _error('unavailable'));
      final assist = CloudSentenceAssist(functions: functions);
      await expectLater(assist.complete(language: '영어', text: long),
          throwsA(isA<FirebaseFunctionsException>()));
    });
  });
}
