// 둘러보기에 공유한 문장을 고치고 내리는 길(손님 눈 목록 42 '저3', 12-27).
//
// 공유한 문장은 내 문장과 같은 문서라 고치는 대로 공개된다. 전에는 그 말이 없었고
// 거를 말도 안 봐서, 멀쩡한 문장을 올린 뒤 무엇으로든 바꿀 수 있었다.
//
// 실행: flutter test test/features/collection/shared_sentence_edit_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/community/shared/domain/objectionable_text.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

/// 닉네임을 비워 둔 사람.
class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'u1');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const id = 'my-1';
  const chip = ValueKey('shared-chip');
  late FakeFirebaseFirestore db;
  late FirestoreSharedSentenceRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    repo = FirestoreSharedSentenceRepository(firestore: db);
    MySentenceStore.cloud = SentenceCloudStore(firestore: db);
  });
  tearDown(() => MySentenceStore.cloud = null);

  Future<Map<String, dynamic>> saved() async =>
      (await db.collection('sentences').doc(id).get()).data()!;

  Future<void> open(WidgetTester tester, {bool withRepository = true}) async {
    tester.view.physicalSize = const Size(440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sentence = (await MySentenceStore.load('u1')).single;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSentenceDetails(context,
                sentence: sentence,
                accountId: 'u1',
                authorName: '앵무',
                repository: withRepository ? repo : null),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester, String text) async {
    await tester.tap(find.byTooltip('문장 고치기'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-text')), text);
    await tester.tap(find.byKey(const ValueKey('save-sentence-edit')));
    await tester.pumpAndSettle();
  }

  testWidgets('공유 중인 문장을 고치면 둘러보기에도 바뀌었다고 알린다', (tester) async {
    await seedSentence(db, id, visibility: 'public', likeCount: 3);
    await open(tester);
    await tester.tap(find.byTooltip('문장 고치기'));
    await tester.pumpAndSettle();
    expect(find.byKey(chip), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-text')), 'Hello again');
    await tester.tap(find.byKey(const ValueKey('save-sentence-edit')));
    await tester.pumpAndSettle();
    expect(find.text('문장을 고쳤어요. $sharedSentenceEditedNote'), findsOneWidget);
    expect((await saved())['text'], 'Hello again');
  });

  testWidgets('공유 중인 문장은 올릴 수 없는 말로 못 고친다', (tester) async {
    await seedSentence(db, id, visibility: 'public');
    await open(tester);
    await edit(tester, 'fuck you');
    expect(find.text(objectionableTextMessage), findsOneWidget);
    expect((await saved())['text'], 'Hello there');
  });

  // 홈 말풍선으로 연 상세는 저장소를 안 넘긴다. 그래도 공유 중인지는 안다.
  testWidgets('저장소를 안 넘긴 곳에서 고쳐도 같다', (tester) async {
    await seedSentence(db, id, visibility: 'public');
    await open(tester, withRepository: false);
    await edit(tester, 'fuck you');
    expect(find.text(objectionableTextMessage), findsOneWidget);
    expect((await saved())['text'], 'Hello there');
  });

  testWidgets('나만 보는 문장은 전과 같다', (tester) async {
    await seedSentence(db, id);
    await open(tester);
    await tester.tap(find.byTooltip('문장 고치기'));
    await tester.pumpAndSettle();
    expect(find.byKey(chip), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('edit-sentence-text')), 'what the fuck');
    await tester.tap(find.byKey(const ValueKey('save-sentence-edit')));
    await tester.pumpAndSettle();
    expect(find.text('문장을 고쳤어요.'), findsOneWidget);
    expect((await saved())['text'], 'what the fuck');
  });

  testWidgets('문장 추가에서 공유 중인 문장을 불러와 고쳐도 올릴 수 없는 말은 막는다', (tester) async {
    await seedSentence(db, id, visibility: 'public');
    AddedSentence? result;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showAppSheet<AddedSentence>(
              context: context,
              builder: (_) => const AddSentenceScreen(
                accountId: 'u1',
                language: '영어',
                initialText: 'Hello there',
                assist: UnavailableSentenceAssist(),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('saved-sentence-ok')));
    await tester.pumpAndSettle();
    final meaning = find.byKey(const ValueKey('sentence-translation'));
    await tester.enterText(meaning, 'fuck');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-sentence')));
    await tester.pumpAndSettle();
    expect(find.text(objectionableTextMessage), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    await tester.enterText(meaning, '안녕하세요');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-sentence')));
    await tester.pumpAndSettle();
    expect(result?.savedId, id);
  });

  testWidgets('목록에서 밀면 공유 취소가 있고, 닉네임이 없어도 내린다', (tester) async {
    await seedSentence(db, id, visibility: 'public');
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: ChangeNotifierProvider<UserProvider>(
        create: (_) => _User(),
        child: Scaffold(body: SentenceCollectionPreview(repository: repo)),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.fling(
        find.text('Hello there').last, const Offset(-200, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text('공유'), findsNothing);
    await tester.tap(find.text('공유 취소'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '공유 취소'));
    await tester.pumpAndSettle();
    expect((await saved())['visibility'], 'private');
  });

  test('내렸다가 다시 공유하면 좋아요 수가 이어진다', () async {
    await seedSentence(db, id, visibility: 'public', likeCount: 3);
    await repo.unpublish(sentenceId: id);
    expect(await repo.list(language: '영어', viewerId: 'u1'), isEmpty);
    await repo.publish(sentenceId: id, authorName: '앵무');
    expect(
        (await repo.list(language: '영어', viewerId: 'u1')).single.likeCount, 3);
    expect(sentenceShareBody(published: true, authorName: ''),
        isNot(contains('좋아요 수')));
  });
}
