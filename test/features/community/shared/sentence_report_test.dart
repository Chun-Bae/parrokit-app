// 둘러보기 공유 문장 신고(2026-12-15, 애플 1.2).
//
// 글·댓글과 같은 사유 창으로 reports에 남는다. 모양은 firestore.rules가 받는
// 그대로여야 한다 - sentenceId만 있고 postId·commentId는 없다. 어긋나면 규칙에
// 막혀 '신고하지 못했어요'만 뜬다(규칙 쪽은 test_rules/firestore.test.mjs).
//
// 실행: flutter test test/features/community/shared/sentence_report_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/shared/data/community_report_repository.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_report_actions.dart';
import 'package:provider/provider.dart';

class _MockUserProvider extends Mock implements UserProvider {}

void main() {
  late FakeFirebaseFirestore firestore;
  late _MockUserProvider user;
  late List<String> said;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    user = _MockUserProvider();
    said = [];
  });

  Future<void> report(WidgetTester tester, {String? pick}) async {
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => buildSharedSentenceReportAction(
              context: context,
              sentenceId: 's1',
              targetAuthorId: 'bob',
              notify: said.add,
              repository: CommunityReportRepository(firestore: firestore),
            ).onTap(),
            child: const Text('신고 누르기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('신고 누르기'));
    await tester.pumpAndSettle();
    if (pick == null) {
      await tester.tap(find.text('취소'));
    } else {
      await tester.tap(find.byKey(ValueKey('report-reason-$pick')));
    }
    await tester.pumpAndSettle();
  }

  Future<List<Map<String, dynamic>>> reports() async =>
      (await firestore.collection('reports').get())
          .docs
          .map((d) => d.data())
          .toList();

  testWidgets('사유를 고르면 문장 신고가 규칙이 받는 모양으로 남는다', (tester) async {
    when(user.currentUser).thenReturn(const AppUser(id: 'alice'));
    await report(tester, pick: 'abuse');
    final saved = (await reports()).single;
    expect(saved.keys.toSet(), {
      'reporterId',
      'targetType',
      'sentenceId',
      'targetAuthorId',
      'reason',
      'createdAt',
    });
    expect(saved['reporterId'], 'alice');
    expect(saved['targetType'], 'sentence');
    expect(saved['sentenceId'], 's1');
    expect(saved['targetAuthorId'], 'bob');
    expect(saved['reason'], 'abuse');
    // 시트 안에서 부르므로 알림은 넘겨준 자리로 간다.
    expect(said, [reportReceivedMessage]);
  });

  testWidgets('취소하면 남지 않는다', (tester) async {
    when(user.currentUser).thenReturn(const AppUser(id: 'alice'));
    await report(tester);
    expect(await reports(), isEmpty);
    expect(said, isEmpty);
  });

  testWidgets('로그인하지 않았으면 남기지 않고 알린다', (tester) async {
    when(user.currentUser).thenReturn(null);
    await report(tester, pick: 'spam');
    expect(await reports(), isEmpty);
    expect(said, hasLength(1));
  });
}
