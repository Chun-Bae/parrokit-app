// 낱말 자체를 고친다(6차 반복 70, 사용자 요청).
//
// 전에는 고치기 창이 뜻·발음·유의어·예문만 받았고, 낱말에 쓰는 길은 앱 전체에
// 없었다. 오타를 고치려면 지우고 다시 넣어야 했는데, 그러면 새 id가 생겨
// WordReviewStore에 쌓인 복습 기록(간격·맞힌 횟수)이 함께 날아갔다.
//
// 문장 쪽은 처음부터 글을 고칠 수 있었다(MySentenceStore.update). 그쪽과 같은
// 결로 맞춘다: id는 그대로 두고, 같은 언어에 같은 글이 이미 있으면 막는다.
//
// 실행: flutter test test/core/content/word_rename_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<WordEditResult> rename(
  String id,
  String word, {
  String language = '영어',
}) =>
    MyWordStore.saveEdits(
      'guest',
      id,
      word: word,
      language: language,
      meaning: '',
      pronunciation: '',
      synonyms: const [],
      examples: const [],
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  group('낱말 고치기', () {
    test('낱말을 고치고 id는 그대로 둔다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');

      expect(await rename(id, 'apple'), WordEditResult.saved);
      final after = (await MyWordStore.load('guest')).single;
      expect(after.word, 'apple');
      // id가 바뀌면 복습 기록이 끊긴다. 낱말에서 뽑은 옛 id를 그대로 쓴다.
      expect(after.id, id);
    });

    test('낱말을 고쳐도 복습 기록이 살아남는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');
      await WordReviewStore.record('guest', id, rating: ReviewRating.known);
      final before = (await WordReviewStore.loadAll('guest'))[id];
      expect(before, isNotNull);

      await rename(id, 'apple');

      final after = (await WordReviewStore.loadAll('guest'))[id];
      expect(after, isNotNull, reason: '복습 기록이 사라졌다');
      expect(after!.step, before!.step);
      expect(after.dueAt, before.dueAt);
    });

    test('같은 언어에 이미 있는 낱말로는 못 고친다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');

      expect(await rename(id, 'apple'), WordEditResult.duplicate);
      // 막혔으면 아무것도 안 바뀐다.
      final words = await MyWordStore.load('guest');
      expect(words.map((w) => w.word), containsAll(['apple', 'aple']));
    });

    test('대소문자만 달라도 같은 낱말로 본다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');

      expect(await rename(id, 'APPLE'), WordEditResult.duplicate);
    });

    test('자기 자신의 대소문자는 고칠 수 있다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      final id = MyWordStore.idFor('영어', 'apple');

      expect(await rename(id, 'Apple'), WordEditResult.saved);
      expect((await MyWordStore.load('guest')).single.word, 'Apple');
    });

    test('다른 언어에 같은 낱말이 있어도 고칠 수 있다', () async {
      await MyWordStore.add('guest', language: '일본어', word: 'apple');
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');

      expect(await rename(id, 'apple'), WordEditResult.saved);
    });

    test('낱말은 비울 수 없다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      final id = MyWordStore.idFor('영어', 'apple');

      expect(await rename(id, '   '), WordEditResult.failed);
      expect((await MyWordStore.load('guest')).single.word, 'apple');
    });

    test('규칙 길이를 넘는 낱말은 줄여서 저장한다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      final id = MyWordStore.idFor('영어', 'apple');

      await rename(id, 'a' * (wordMaxLength + 30));
      expect(
          (await MyWordStore.load('guest')).single.word.length, wordMaxLength);
    });

    test('낱말과 나머지를 한 번에 저장한다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');

      final result = await MyWordStore.saveEdits(
        'guest',
        id,
        word: ' apple ',
        language: '영어',
        meaning: ' 사과 ',
        pronunciation: ' 애플 ',
        synonyms: const ['fruit'],
        examples: const [
          WordExample(text: 'An apple a day', translation: '하루 사과 하나')
        ],
      );
      expect(result, WordEditResult.saved);

      final after = (await MyWordStore.load('guest')).single;
      expect(after.word, 'apple');
      expect(after.meaning, '사과');
      expect(after.pronunciation, '애플');
      expect(after.synonyms, ['fruit']);
      expect(after.examples.single.text, 'An apple a day');
    });

    // 고친 낱말이 옛 id를 그대로 들고 있으므로, 옛 낱말을 다시 넣으면
    // 같은 id가 나온다. 그대로 쓰면 한 id에 두 낱말이 되고 복습 기록을
    // 둘이 나눠 쓴다.
    test('고친 뒤 옛 낱말을 다시 넣어도 id가 겹치지 않는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');
      await rename(id, 'apple');

      expect(await MyWordStore.add('guest', language: '영어', word: 'aple'),
          WordAddResult.added);

      final words = await MyWordStore.load('guest');
      expect(words.length, 2);
      expect(words.map((w) => w.id).toSet().length, 2, reason: 'id가 겹쳤다');
      // 새 id는 정해진 꼴(옛 id-2)이다. 겹침 찾기의 `w.id == next`를 `!=`로
      // 바꿔도 통과했다(정리 잡 반복 685) - 그러면 -2를 건너뛰고 시각 꼬리가 붙는다.
      expect(words.map((w) => w.id), contains('$id-2'));
    });
  });

  group('언어 고치기', () {
    // 반복 71이 언어를 고칠 수 있게 만든 뒤로, **id가 품은 언어와 실제
    // language가 어긋날 수 있다.** 반복 70의 id 겹침 가드는 '그 언어의
    // 낱말'만 보고 있어서 어긋난 낱말을 그냥 지나갔다(반복 92에서 찾았다).
    test('언어를 옮긴 뒤 옛 언어에 그 낱말을 다시 넣어도 id가 겹치지 않는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final id = MyWordStore.idFor('영어', 'aple');

      // 낱말은 그대로 두고 언어만 옮긴다. id는 word-영어-… 그대로 남는다.
      expect(await rename(id, 'aple', language: '일본어'), WordEditResult.saved);
      expect((await MyWordStore.loadFor('guest', '일본어')).single.id, id);

      // 이제 영어 탭에서 같은 낱말을 다시 넣는다. 같은 id가 나오면 안 된다.
      expect(await MyWordStore.add('guest', language: '영어', word: 'aple'),
          WordAddResult.added);

      final words = await MyWordStore.load('guest');
      expect(words.length, 2);
      expect(words.map((w) => w.id).toSet().length, 2, reason: 'id가 겹쳤다');
    });

    // 복습 기록은 id로 묶인다. id가 겹치면 둘이 나눠 쓴다.
    test('id가 겹치지 않으므로 복습 기록도 섞이지 않는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final moved = MyWordStore.idFor('영어', 'aple');
      await rename(moved, 'aple', language: '일본어');
      await WordReviewStore.record('guest', moved, rating: ReviewRating.known);

      await MyWordStore.add('guest', language: '영어', word: 'aple');
      final fresh = (await MyWordStore.loadFor('guest', '영어')).single;
      expect(fresh.id, isNot(moved));

      final reviews = await WordReviewStore.loadAll('guest');
      expect(reviews[moved], isNotNull, reason: '옮긴 낱말의 기록이 사라졌다');
      expect(reviews[fresh.id], isNull, reason: '새 낱말이 남의 기록을 물려받았다');
    });

    test('언어를 고치면 그 언어 목록으로 옮겨 간다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'りんご');
      final id = MyWordStore.idFor('영어', 'りんご');

      expect(await rename(id, 'りんご', language: '일본어'), WordEditResult.saved);
      expect(await MyWordStore.loadFor('guest', '영어'), isEmpty);
      expect((await MyWordStore.loadFor('guest', '일본어')).single.word, 'りんご');
    });

    test('언어를 옮겨도 복습 기록이 살아남는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'りんご');
      final id = MyWordStore.idFor('영어', 'りんご');
      await WordReviewStore.record('guest', id, rating: ReviewRating.known);
      final before = (await WordReviewStore.loadAll('guest'))[id];

      await rename(id, 'りんご', language: '일본어');

      final after = (await WordReviewStore.loadAll('guest'))[id];
      expect(after, isNotNull, reason: '복습 기록이 사라졌다');
      expect(after!.dueAt, before!.dueAt);
    });

    test('옮기려는 언어에 같은 낱말이 있으면 막는다', () async {
      await MyWordStore.add('guest', language: '일본어', word: 'apple');
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      final id = MyWordStore.idFor('영어', 'apple');

      expect(
          await rename(id, 'apple', language: '일본어'), WordEditResult.duplicate);
      // 막혔으면 그대로 영어에 남는다.
      expect((await MyWordStore.loadFor('guest', '영어')).single.word, 'apple');
    });

    // 아는 언어가 아니면 옮기지 않는다. learningLanguageFor는 모르는 이름을
    // 첫 언어로 되돌리므로, 그 되돌림을 저장에 쓰면 고르지도 않은 언어로
    // 옮겨 간다. 낱말이 어느 탭에도 안 보이는 것도 막는다.
    test('모르는 언어로는 옮기지 않는다', () async {
      await MyWordStore.add('guest', language: '일본어', word: 'りんご');
      final id = MyWordStore.idFor('일본어', 'りんご');

      expect(await rename(id, 'りんご', language: '클링온어'), WordEditResult.saved);
      expect((await MyWordStore.loadFor('guest', '일본어')).single.word, 'りんご');
      expect(await MyWordStore.loadFor('guest', '영어'), isEmpty);
    });

    test('아는 언어만 가린다', () {
      expect(knownLearningLanguage('영어'), isTrue);
      expect(knownLearningLanguage('일본어'), isTrue);
      expect(knownLearningLanguage('클링온어'), isFalse);
      expect(knownLearningLanguage(''), isFalse);
      // 되돌리는 쪽은 모르는 이름을 첫 언어로 바꿔 준다. 둘을 섞으면 안 된다.
      expect(learningLanguageFor('클링온어').label, '영어');
    });
  });

  group('서버에 올라가는 칸', () {
    // 로그인 계정은 발음이 올라가지도, 읽히지도 않았다(6차 반복 70).
    // 추가할 때 적은 발음이 다시 열면 늘 비어 보였다. 규칙(validWord)은
    // 처음부터 이 칸을 받고 있었다.
    test('발음을 쓰고 읽는다', () {
      final source = File('lib/core/content/word_cloud_store.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');
      expect(source, contains("'pronunciation': word.pronunciation"),
          reason: '추가할 때 발음을 올리지 않는다');
      expect(
          source,
          contains(
              "pronunciation: doc.data()['pronunciation'] as String? ?? ''"),
          reason: '읽을 때 발음을 읽지 않는다');
      expect(source, contains("_words.doc(id).update({'word': word})"),
          reason: '낱말을 고치는 길이 없다');
      expect(
          source, contains("_words.doc(id).update({languageField: language})"),
          reason: '언어를 고치는 길이 없다');
    });
  });

  group('고치기 창', () {
    test('낱말 칸이 있고 결과를 가른다', () {
      final sheet = File(
              'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');
      expect(sheet, contains("ValueKey('edit-word-word-input')"));
      expect(sheet, contains("ValueKey('edit-word-language')"));
      // 저장 호출 안을 본다. 창 밖 다른 자리에 같은 글이 있어서, 파일
      // 전체에서 찾으면 저장이 옛 낱말을 보내도 통과한다.
      final at = sheet.indexOf('MyWordStore.saveEdits(');
      expect(at, greaterThan(0));
      final call = sheet.substring(at, sheet.indexOf(');', at));
      expect(call, contains('word: _word.text'),
          reason: '저장이 적는 중인 낱말을 보내지 않는다');
      expect(call, contains('language: _language'),
          reason: '저장이 고른 언어를 보내지 않는다');
      expect(call, isNot(contains('widget.word.word')));
      expect(call, isNot(contains('widget.word.language')));
      // 이미 있는 낱말은 다시 눌러도 안 된다. 저장 실패와 같은 말을 쓰면
      // 사용자가 계속 누른다.
      expect(sheet, contains('wordEditFailedText(result)'));
      expect(wordEditFailedText(WordEditResult.duplicate),
          isNot(wordEditFailedText(WordEditResult.failed)));
    });

    // 영어 목소리로 일본어를 읽으면 엉뚱하게 들린다. 상세가 고친 언어를
    // 읽어 주기에 넘기는지 본다.
    test('읽어 주기가 고친 언어를 쓴다', () {
      final preview = File(
              'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');
      final at = preview.indexOf("ValueKey('speak-word')");
      expect(at, greaterThan(0));
      // 그 위젯을 만드는 자리까지 거꾸로 본다.
      final from = preview.lastIndexOf('SpeakControls(', at);
      final block = preview.substring(from, at);
      expect(block, contains('language: languageOf'),
          reason: '읽어 주기가 옛 언어로 읽는다');
    });
  });
}
