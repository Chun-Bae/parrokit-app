// 둘러보기 문장의 신고·차단(2026-12-15, 애플 1.2).
//
// 글·댓글에는 신고·차단이 있었는데 둘러보기 문장 상세에는 없었다. 남이 올린
// 문장을 열면 올린 사람 줄 끝에 '신고·차단' 단추가 있고, 글·댓글과 같은 옵션
// 창(차단·신고)이 열린다.
//
// 실행: flutter test test/features/collection/shared_sentence_report_block_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FirestoreSharedSentenceRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    repo = FirestoreSharedSentenceRepository(firestore: firestore);
    MySentenceStore.cloud = null;
  });

  Future<void> openShared(WidgetTester tester) async {
    await seedSentence(
      firestore,
      'shared-1',
      ownerId: 'mina',
      authorName: 'Mina',
      text: 'Could I get this to go?',
      translation: '이거 포장해 주실 수 있나요?',
      visibility: 'public',
    );
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
                repository: repo, exploreOnly: true))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Could I get this to go?'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Could I get this to go?'));
    await tester.pumpAndSettle();
  }

  testWidgets('남이 올린 문장에는 신고·차단 단추가 있고 같은 옵션 창이 열린다', (tester) async {
    await openShared(tester);
    final options = find.byKey(const ValueKey('shared-sentence-options'));
    expect(options, findsOneWidget);

    await tester.tap(options);
    await tester.pumpAndSettle();
    expect(find.text('차단'), findsOneWidget);
    expect(find.text('신고'), findsOneWidget);
  });

  testWidgets('로그인하지 않고 신고하면 시트 안에 까닭을 띄우고 남기지 않는다', (tester) async {
    await openShared(tester);
    await tester.tap(find.byKey(const ValueKey('shared-sentence-options')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('신고'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-reason-spam')));
    await tester.pumpAndSettle();

    // 토스트는 시트 뒤에 가리므로 시트 안 알림으로 띄운다.
    expect(find.text(communityLoginRequiredText), findsOneWidget);
    expect((await firestore.collection('reports').get()).docs, isEmpty);
  });
}
