// 내 문장 공유 창을 여는 길과 못 읽을 때(정리 잡 반복 547).
//
// 창 안의 올리기·내리기는 `share_my_sentence_sheet_test`가 본다(창을 바로
// 그려서). 남은 것:
// - 여는 함수는 로그인한 사람의 id와 이름을 창에 넘긴다. 로그인 정보가 없으면
//   게스트로 열어 로그인하라고 한다(공유 문장은 서버에 올라간다)
// - 내 문장을 못 읽으면 돌림 표시에 멈춰 있지 않고 다시 불러오게 한다
//
// 실행: flutter test test/features/collection/share_my_sentence_open_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/share_my_sentence_sheet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', displayName: '앵무');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 읽으면 터지는 서버 저장소.
class _BrokenCloud implements SentenceCloudStore {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Never>.error(StateError('서버가 막혔다'));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => MySentenceStore.cloud = null);

  Future<void> open(WidgetTester tester, {bool signedIn = true}) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showShareMySentenceSheet(context),
            child: const Text('문장 공유하기'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(signedIn
        ? ChangeNotifierProvider<UserProvider>.value(value: _User(), child: app)
        : app);
    await tester.tap(find.text('문장 공유하기'));
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }

  ShareMySentenceSheet sheet(WidgetTester tester) =>
      tester.widget<ShareMySentenceSheet>(find.byType(ShareMySentenceSheet));

  testWidgets('로그인한 사람의 id와 이름을 창에 넘긴다', (tester) async {
    await open(tester);
    expect(sheet(tester).accountId, 'me');
    expect(sheet(tester).authorName, '앵무');
    expect(find.text(sentenceShareNeedsLogin), findsNothing);
  });

  testWidgets('로그인 정보가 없으면 게스트로 열어 로그인하라고 한다', (tester) async {
    await open(tester, signedIn: false);
    expect(sheet(tester).accountId, guestAccountId);
    expect(sheet(tester).authorName, '');
    expect(find.text(sentenceShareNeedsLogin), findsOneWidget);
  });

  testWidgets('내 문장을 못 읽으면 돌림 표시에 멈추지 않고 못 불러왔다고 한다', (tester) async {
    MySentenceStore.cloud = _BrokenCloud();
    await open(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('아직 내 문장이 없어요'), findsNothing);
    expect(find.text('다시 불러오기'), findsOneWidget);
  });
}
