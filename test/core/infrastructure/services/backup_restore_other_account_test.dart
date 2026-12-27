// 다른 계정으로 백업을 불러온 사람(손님 눈 목록 29 '루2', 12-26).
//
// 이 앱은 로그인해야 쓰므로, 같은 계정이면 문장도 기록도 서버에서 저절로 온다.
// 백업의 문장·단어·기록이 정말 필요한 때는 **계정이 바뀌었을 때**(탈퇴 뒤 새로
// 가입, 다른 로그인 방식)인데, 기록은 옛 계정 id로 적혀 하나도 안 보였다.
//
// 실행: flutter test test/core/infrastructure/services/backup_restore_other_account_test.dart
import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _old = 'uid-old';
const _new = 'uid-new';

String _activity(String account) => 'parrokit.sentence_activity.v1.$account';
String _reviews(String account) => 'parrokit.word_reviews.v1.$account';
String _log(String account) => 'parrokit.practice_log.v1.$account';
String _xp(String account) => 'parrokit.parrot.xp.v2.$account';
String _ledger(String account) => 'parrokit.practice_reward.ledger.v1.$account';

/// 백업 서비스가 하는 차례 그대로: 문장·단어를 넣고, id를 잇고, 기록을 넣는다.
Future<void> _restore(String account, String study, String progress) async {
  await importStudyData(account, study);
  await importProgress(
    progress,
    accountId: account,
    idMap: await studyIdMap(account, study),
  );
}

void main() {
  late SharedPreferences prefs;

  /// 옛 계정에 고친 문장·단어 하나씩과 그 기록을 두고 백업을 만든 뒤, 빈 폰으로.
  /// 고친 것은 id가 처음 글에서 나온 채라, 새로 넣으면 id가 달라진다.
  Future<({String study, String progress, String sentenceId, String wordId})>
      backup() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await MySentenceStore.addMany(_old, const [
      DefaultConversationSentence(
          id: '',
          language: '영어',
          text: 'Hello ther',
          translation: '',
          pronunciation: '',
          topic: '내 문장'),
    ]);
    final sentence = (await MySentenceStore.load(_old)).single;
    await MySentenceStore.update(_old, sentence.id,
        text: 'Hello there', language: '영어');
    await MyWordStore.addMany(
        _old, [MyWord(id: '', language: '영어', word: 'aple')]);
    final word = (await MyWordStore.load(_old)).single;
    final words = prefs.getString('parrokit.my_words.v1.$_old')!;
    await prefs.setString(
        'parrokit.my_words.v1.$_old', words.replaceAll('"aple"', '"apple"'));

    await prefs.setString(
        _activity(_old),
        jsonEncode({
          sentence.id: {
            'successCount': 7,
            'lastPracticedAt': 100,
            'memo': '인사'
          },
        }));
    await prefs.setString(
        _reviews(_old),
        jsonEncode({
          word.id: {'step': 3, 'lastReviewedAt': 100},
        }));
    await prefs.setString(
        _log(_old),
        jsonEncode([
          {
            'at': 100,
            'sentenceId': sentence.id,
            'success': true,
            'durationMs': 9
          },
        ]));
    await prefs.setString(
        PracticeCalendar.historyKey(_old), '{"2026-12-01":4}');
    await prefs.setInt(_xp(_old), 500);
    await prefs.setString(_ledger(_old), '{"day":"2026-12-01"}');
    // 이 폰을 함께 쓴 다른 사람 것.
    await prefs.setInt(_xp('uid-other'), 900);
    await prefs.setString(_log('uid-other'), '[]');

    final study = await exportStudyData(_old, ids: true);
    final progress = (await exportProgress(accountId: _old))!;
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    return (
      study: study,
      progress: progress,
      sentenceId: sentence.id,
      wordId: word.id
    );
  }

  test('백업에는 내 계정 것만 담는다', () async {
    final file = await backup();
    expect(file.progress, contains('.$_old'));
    expect(file.progress, isNot(contains('uid-other')));
  });

  test('새 계정에서도 문장의 친밀도·메모·연습 기록이 이어진다', () async {
    final file = await backup();
    await _restore(_new, file.study, file.progress);

    final sentence = (await MySentenceStore.load(_new)).single;
    expect(sentence.text, 'Hello there');
    expect(sentence.id, isNot(file.sentenceId), reason: 'id가 바뀐 경우를 본다');
    final activity = await SentenceActivityStore.loadAll(_new);
    expect(activity.keys, [sentence.id]);
    expect(activity[sentence.id]!.memo, '인사');

    final word = (await MyWordStore.load(_new)).single;
    expect(word.id, isNot(file.wordId));
    expect(
        (jsonDecode(prefs.getString(_reviews(_new))!) as Map).keys, [word.id]);

    final log = jsonDecode(prefs.getString(_log(_new))!) as List;
    expect((log.single as Map)['sentenceId'], sentence.id);
    expect(
        prefs.getString(PracticeCalendar.historyKey(_new)), '{"2026-12-01":4}');
  });

  test('레벨과 크래커 장부는 새 계정으로 옮기지 않고, 그렇다고 알린다', () async {
    final file = await backup();
    await _restore(_new, file.study, file.progress);
    expect(prefs.containsKey(_xp(_new)), isFalse);
    expect(prefs.containsKey(_ledger(_new)), isFalse);

    expect(progressLeavesLevel(file.progress, _new), isTrue);
    expect(progressLeavesLevel(file.progress, _old), isFalse);
    expect(progressLeavesLevel('{', _new), isFalse);
    expect(studyRestoreSummary((sentences: 1, words: 0), levelLeft: true),
        '문장 1개를 불러왔어요. 레벨은 계정마다 따로예요.');
  });

  test('같은 계정이면 레벨도 오고, 지웠던 문장을 다시 넣어도 기록이 이어진다', () async {
    final file = await backup();
    // 서버에서 받은 이 계정의 더 새로운 기록. 문장은 지워져 옛 id만 남았다.
    await prefs.setInt(_xp(_old), 620);
    await prefs.setString(
        _activity(_old),
        jsonEncode({
          file.sentenceId: {'successCount': 9, 'lastPracticedAt': 200},
        }));
    await prefs.setString(
        _log(_old),
        jsonEncode([
          {
            'at': 100,
            'sentenceId': file.sentenceId,
            'success': true,
            'durationMs': 9
          },
          {
            'at': 200,
            'sentenceId': file.sentenceId,
            'success': true,
            'durationMs': 9
          },
        ]));
    await _restore(_old, file.study, file.progress);

    expect(prefs.getInt(_xp(_old)), 620, reason: '백업 때로 되돌아가지 않는다');
    final sentence = (await MySentenceStore.load(_old)).single;
    final activity = await SentenceActivityStore.loadAll(_old);
    expect(activity.keys, [sentence.id]);
    expect(activity[sentence.id]!.lastPracticedAt,
        DateTime.fromMillisecondsSinceEpoch(200));
    final log = jsonDecode(prefs.getString(_log(_old))!) as List;
    expect([for (final one in log) (one as Map)['at']], [100, 200],
        reason: '같은 연습이 두 번 세지지 않는다');
  });

  group('누구 것인지 적히지 않은 예전 백업', () {
    String file(List<String> accounts) => jsonEncode({
          'version': 1,
          'values': {
            for (final a in accounts)
              PracticeCalendar.historyKey(a): {
                't': 'string',
                'v': jsonEncode({'2026-12-01': 4, a: 1}),
              },
          },
        });

    Future<String?> restored(List<String> accounts) async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      await importProgress(file(accounts), accountId: _new);
      return prefs.getString(PracticeCalendar.historyKey(_new));
    }

    test('로그인 계정이 하나뿐이면 그 사람 것', () async {
      expect(await restored([_old]), contains(_old));
      expect(await restored(['guest', _old]), contains(_old));
    });

    test('지금 계정 것이 있으면 그것', () async {
      expect(await restored([_old, _new]), isNot(contains(_old)));
      expect(await restored([_old, _new]), contains(_new));
    });

    test('여럿이라 못 가리면 남의 것을 내 것으로 넣지 않는다', () async {
      expect(await restored([_old, 'uid-other']), isNull);
    });
  });

  test('남의 문장을 저장한 것은 불러와도 원작자가 남고, 내 것은 새 계정 것이 된다', () async {
    final db = FakeFirebaseFirestore();
    MySentenceStore.cloud = SentenceCloudStore(firestore: db);
    addTearDown(() => MySentenceStore.cloud = null);
    await MySentenceStore.addMany(_old, const [
      DefaultConversationSentence(
          id: '',
          language: '영어',
          text: 'Mine',
          translation: '',
          pronunciation: '',
          topic: '내 문장'),
      DefaultConversationSentence(
          id: '',
          language: '영어',
          text: 'Theirs',
          translation: '',
          pronunciation: '',
          topic: '내 문장',
          author: '원작자',
          authorId: 'uid-author',
          sourceSharedId: 'shared-1'),
    ]);
    final study = await exportStudyData(_old);
    expect(study, isNot(contains(_old)), reason: '내 계정 id는 파일에 안 적는다');

    await importStudyData(_new, study);
    final all = {
      for (final s in await MySentenceStore.load(_new)) s.text: s,
    };
    expect(all['Mine']!.authorId, _new);
    expect(all['Theirs']!.authorId, 'uid-author');
    expect(all['Theirs']!.sourceSharedId, 'shared-1');
  });
}
