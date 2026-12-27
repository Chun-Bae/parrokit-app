// 문장을 고치면 그 문장에서 담은 단어의 예문도 따라 바뀌는지.
//
// 단어는 문장을 베껴 예문으로 둔다. 문장의 오타를 고쳐도 예문은 옛 글 그대로라
// 복습과 빈칸 채우기에 오타가 계속 나왔다(손님 눈 목록 48 '드3', 12-27 에뮬레이터).
//
// 실행: flutter test test/core/content/sentence_edit_word_example_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_import_plan.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (name, account) in [('이 기기에만', 'guest'), ('서버에', 'u1')]) {
    group('$name 둔 문장과 단어', () {
      setUp(() {
        if (account == 'guest') return;
        final firestore = FakeFirebaseFirestore();
        MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
        MyWordStore.cloud = FirestoreWordCloud(firestore: firestore);
      });
      tearDown(() {
        MySentenceStore.cloud = null;
        MyWordStore.cloud = null;
      });

      /// 'I has a dog'에서 dog를 담고 그 문장의 id를 준다.
      Future<String> start({String meaning = ''}) async {
        await MySentenceStore.add(account,
            language: '영어', text: 'I has a dog', translation: meaning);
        final id = (await MySentenceStore.load(account)).single.id;
        await MyWordStore.add(account,
            language: '영어',
            word: 'dog',
            meaning: '개',
            example: 'I has a dog',
            exampleTranslation: meaning,
            sourceSentenceId: id);
        return id;
      }

      Future<MyWord> word() async => (await MyWordStore.load(account)).single;

      Future<bool> edit(String id, String text, {String meaning = ''}) =>
          MySentenceStore.update(account, id,
              text: text, language: '영어', translation: meaning);

      test('오타를 고치고 뜻을 적으면 예문도 바뀐다', () async {
        final id = await start();
        final revision = MyWordStore.revision.value;
        expect(await edit(id, 'I have a dog', meaning: '개가 있어요'), isTrue);

        final example = (await word()).examples.single;
        expect(example.text, 'I have a dog');
        expect(example.translation, '개가 있어요');
        expect(example.sourceSentenceId, id);
        expect(MyWordStore.revision.value, greaterThan(revision));
      });

      test('예문을 따로 고쳐 두었으면 건드리지 않는다', () async {
        final id = await start();
        await MyWordStore.saveEdits(account, (await word()).id,
            word: 'dog',
            language: '영어',
            meaning: '개',
            pronunciation: '',
            synonyms: const [],
            examples: [
              WordExample(text: 'My dog barks', sourceSentenceId: id)
            ]);
        await edit(id, 'I have a dog');
        expect((await word()).examples.single.text, 'My dog barks');
      });

      test('따로 적은 예문 뜻은 남는다', () async {
        final id = await start(meaning: '개');
        await MyWordStore.saveEdits(account, (await word()).id,
            word: 'dog',
            language: '영어',
            meaning: '개',
            pronunciation: '',
            synonyms: const [],
            examples: [
              WordExample(
                  text: 'I has a dog',
                  translation: '내가 적은 뜻',
                  sourceSentenceId: id)
            ]);
        await edit(id, 'I have a dog', meaning: '개가 있어요');
        final example = (await word()).examples.single;
        expect(example.text, 'I have a dog');
        expect(example.translation, '내가 적은 뜻');
      });

      test('고친 문장에 그 단어가 없으면 옛 예문을 둔다', () async {
        final id = await start();
        await edit(id, 'I have a cat');
        expect((await word()).examples.single.text, 'I has a dog');
      });

      test('파일로 여럿을 고쳐도 따라 바뀌고, 주제만 바꾸면 그대로다', () async {
        final id = await start();
        await MySentenceStore.setTopics(account, {id: '일상'});
        expect((await word()).examples.single.text, 'I has a dog');

        await MySentenceStore.updateMany(
            account, {id: const SentenceChange(translation: '개가 있어요')});
        final example = (await word()).examples.single;
        expect(example.text, 'I has a dog');
        expect(example.translation, '개가 있어요');
      });
    });
  }
}
