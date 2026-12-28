// 커뮤니티 문장 탭의 '내 문장 공유하기' 시트(정리 잡 반복 399).
//
// 내 문장을 둘러보기(남이 보는 곳)에 올리고 내린다. 화면 테스트가 없었다.
// 틀리면: 묻지 않고 올라가거나, 취소했는데 올라가거나, 다른 문장이 올라간다.
// 하루 한도·닉네임·로그인 같은 막는 까닭을 시트 안에 적는지도 본다.
//
// 서버(SharedSentenceRepository)만 흉내 내고 내 문장은 기기 저장소로 둔다.
//
// 실행: flutter test test/features/collection/share_my_sentence_sheet_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/share_my_sentence_sheet.dart';

import '../../support/sentence_seed.dart';

class _Repo implements SharedSentenceRepository {
  final calls = <String>[];
  Object? failWith;

  @override
  Future<void> publish(
      {required String sentenceId, required String authorName}) async {
    calls.add('publish $sentenceId $authorName');
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> unpublish({required String sentenceId}) async {
    calls.add('unpublish $sentenceId');
    if (failWith != null) throw failWith!;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

class _DeadCloud implements SentenceCloudStore {
  @override
  dynamic noSuchMethod(Invocation i) => throw StateError('dead');
}

void main() {
  late _Repo repo;
  const me = 'u1';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    repo = _Repo();
  });

  Future<void> seed(String account) async {
    await MySentenceStore.add(account,
        language: '영어', text: 'First one.', translation: '첫째');
    await MySentenceStore.add(account,
        language: '일본어', text: 'Second one.', translation: '둘째');
  }

  String idOf(String text, {String language = '영어'}) =>
      MySentenceStore.idFor(language, text);

  Future<void> open(WidgetTester tester,
      {String account = me,
      String author = '앵무',
      SharedSentenceRepository? repository,
      bool useRepo = true}) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ShareMySentenceSheet(
          accountId: account,
          authorName: author,
          repository: useRepo ? (repository ?? repo) : null,
        ),
      ),
    ));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
  }

  String note(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('share-sheet-note'))).data!;

  Finder button(String text, String label) => find.descendant(
      of: find.byKey(ValueKey(
          'share-pick-${idOf(text, language: text == 'Second one.' ? '일본어' : '영어')}')),
      matching: find.text(label));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('내 문장이 새것부터, 언어와 뜻을 함께 보인다', (tester) async {
    await seed(me);
    await open(tester);

    expect(find.text(shareMySentenceLabel), findsOneWidget);
    final first = tester.getTopLeft(find.text('Second one.')).dy;
    final second = tester.getTopLeft(find.text('First one.')).dy;
    expect(first, lessThan(second), reason: '나중에 넣은 것이 위');
    expect(find.text('일본어 · 둘째'), findsOneWidget);
    expect(find.text('영어 · 첫째'), findsOneWidget);
    expect(button('First one.', '공유'), findsOneWidget);
  });

  // 뜻을 안 적은 문장은 '영어 · '처럼 가운뎃점만 남았다(에뮬레이터, 12-28).
  testWidgets('뜻이 없는 문장은 언어만 적는다', (tester) async {
    await MySentenceStore.add(me,
        language: '영어', text: 'No meaning.', translation: '');
    await open(tester);

    expect(find.text('영어'), findsOneWidget);
    expect(find.textContaining('·'), findsNothing);
  });

  // 전에는 늘 "고른 문장이 둘러보기에 올라가요. 언제든 다시 눌러 내릴 수 있어요."가
  // 적혀 있었다. '공유'를 누르면 뜨는 창이 같은 말을 더 자세히 한다(12-28).
  testWidgets('알릴 것이 없으면 제목 아래에 안내 줄이 없고, 누르면 뜨는 창이 알린다', (tester) async {
    await seed(me);
    await open(tester);
    expect(find.byKey(const ValueKey('share-sheet-note')), findsNothing);
    expect(find.textContaining('둘러보기에 올라가요'), findsNothing);

    await tap(tester, button('First one.', '공유'));
    expect(find.text(sentenceShareTitle(published: false)), findsOneWidget);
    expect(find.textContaining('언제든 공유를 취소할 수 있어요'), findsOneWidget);
  });

  testWidgets('내 문장이 없으면 먼저 추가하라고 적는다', (tester) async {
    await open(tester);

    expect(find.text('아직 내 문장이 없어요. 먼저 문장을 추가해 보세요.'), findsOneWidget);
  });

  testWidgets('로그인하지 않았으면 까닭을 적고 공유 단추를 꺼 둔다', (tester) async {
    await seed('guest');
    await open(tester, account: 'guest');

    expect(note(tester), sentenceShareNeedsLogin);
    final share = tester.widget<FilledButton>(find
        .ancestor(
            of: find.text('공유').first,
            matching: find.byWidgetPredicate((w) => w is FilledButton))
        .first);
    expect(share.onPressed, isNull);
  });

  testWidgets('공유는 먼저 묻고, 취소하면 올리지 않는다', (tester) async {
    await seed(me);
    await open(tester);
    await tap(tester, button('First one.', '공유'));

    expect(find.text(sentenceShareTitle(published: false)), findsOneWidget);
    expect(find.textContaining('작성자 "앵무"'), findsOneWidget);
    await tap(tester, find.text(sentenceShareCancelLabel(published: false)));

    expect(repo.calls, isEmpty);
    expect(button('First one.', '공유'), findsOneWidget);
  });

  testWidgets('확인하면 그 문장을 내 이름으로 올리고 공유 중으로 바뀐다', (tester) async {
    await seed(me);
    await open(tester);
    await tap(tester, button('First one.', '공유'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));

    expect(repo.calls, ['publish ${idOf('First one.')} 앵무']);
    expect(button('First one.', '공유 중'), findsOneWidget);
    expect(button('Second one.', '공유'), findsOneWidget);
    expect(note(tester), sentenceSharedMessage);
  });

  testWidgets('공유 중을 누르면 내릴지 묻고, 확인하면 내린다', (tester) async {
    await seed(me);
    await open(tester);
    await tap(tester, button('First one.', '공유'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));
    await tap(tester, button('First one.', '공유 중'));

    expect(find.text(sentenceShareTitle(published: true)), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));

    expect(repo.calls.last, 'unpublish ${idOf('First one.')}');
    expect(button('First one.', '공유'), findsOneWidget);
    expect(note(tester), sentenceShareCanceledMessage);
  });

  testWidgets('닉네임이 없으면 묻지 않고 까닭을 적는다', (tester) async {
    await seed(me);
    await open(tester, author: '  ');
    await tap(tester, button('First one.', '공유'));

    expect(find.byType(AlertDialog), findsNothing);
    expect(note(tester), sentenceShareNeedsNickname);
    expect(repo.calls, isEmpty);
  });

  testWidgets('하루 한도에 걸리면 한도를 적고 공유로 남는다', (tester) async {
    await seed(me);
    repo.failWith = const ShareLimitReachedException();
    await open(tester);
    await tap(tester, button('First one.', '공유'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));

    expect(note(tester),
        sentenceShareLimitMessage(SharedSentenceRepository.dailyShareLimit));
    expect(button('First one.', '공유'), findsOneWidget);
  });

  testWidgets('그 밖의 실패는 못 했다고 적고 공유로 남는다', (tester) async {
    await seed(me);
    repo.failWith = StateError('INTERNAL 넘어짐');
    await open(tester);
    await tap(tester, button('First one.', '공유'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));

    expect(note(tester), actionFailedMessage);
    expect(button('First one.', '공유'), findsOneWidget);
  });

  testWidgets('인터넷이 끊겨 못 내렸으면 연결을 보라고 하고 공유 중으로 남는다', (tester) async {
    await seed(me);
    await open(tester);
    await tap(tester, button('First one.', '공유'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));
    repo.failWith = TimeoutException('network');
    await tap(tester, button('First one.', '공유 중'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));

    expect(note(tester), offlineMessage);
    expect(button('First one.', '공유 중'), findsOneWidget);
  });

  // 손님 눈 목록 42 '저3'(12-27): 수백 개 가운데 무엇을 공유했는지 찾는 길.
  testWidgets("'공유 중'만 모아 보고, 거기서 내린 문장은 바로 다시 올릴 수 있다", (tester) async {
    for (var i = 1; i <= 20; i++) {
      await MySentenceStore.add(me,
          language: '영어', text: 'Line $i here.', translation: '뜻 $i');
    }
    await open(tester);
    const chip = ValueKey('share-only-shared');
    expect(find.byKey(chip), findsNothing, reason: '공유한 것이 없으면 안 보인다');

    await tester.enterText(
        find.byKey(const ValueKey('share-search')), 'line 7');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    await tap(tester, button('Line 7 here.', '공유'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));
    await tap(tester, find.byTooltip('지우기'));
    expect(find.byType(ListTile), findsWidgets);

    expect(find.text('공유 중 1개'), findsOneWidget);
    await tap(tester, find.byKey(chip));
    expect(find.byType(ListTile), findsOneWidget);
    await tap(tester, button('Line 7 here.', '공유 중'));
    await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));
    expect(find.text('공유 중 0개'), findsOneWidget);
    expect(button('Line 7 here.', '공유'), findsOneWidget);
  });

  testWidgets('저장한 남의 문장은 공유할 수 없으니 안 보인다', (tester) async {
    final db = FakeFirebaseFirestore();
    MySentenceStore.cloud = SentenceCloudStore(firestore: db);
    addTearDown(() => MySentenceStore.cloud = null);
    await seedSentence(db, 'my-1', ownerId: me, text: 'First one.');
    await seedSentence(db, 'my-2',
        ownerId: me, authorId: 'other', text: 'Where were we?');
    await open(tester);
    expect(find.text('First one.'), findsOneWidget);
    expect(find.text('Where were we?'), findsNothing);
  });

  testWidgets('문장을 못 읽었으면 없다고 하지 않고 다시 시도하게 한다', (tester) async {
    MySentenceStore.cloud = _DeadCloud();
    addTearDown(() => MySentenceStore.cloud = null);
    await open(tester);
    expect(find.textContaining('아직 내 문장이 없어요'), findsNothing);
    expect(find.text('다시 불러오기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('서버를 쓸 수 없으면 묻지 않고 지금은 안 된다고 적는다', (tester) async {
    await seed(me);
    // 테스트에는 Firebase가 없어 저장소를 못 만든다.
    await open(tester, useRepo: false);
    await tap(tester, button('First one.', '공유'));

    expect(find.byType(AlertDialog), findsNothing);
    expect(note(tester), '지금은 공유할 수 없어요. 잠시 뒤 다시 해 주세요.');
  });

  // 반복 715: 안내 줄 색(`note != null`이면 알림 색, 아니면 기본 안내 색)을
  // `==`로 바꿔도 통과했다. 그러면 기본 안내가 성공 색(primary)으로 뜬다.
  // 12-28부터 기본 안내는 로그인하지 않았을 때만 있다(경고 색).
  group('안내 줄 색', () {
    Color? noteColor(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('share-sheet-note')))
        .style
        ?.color;
    ColorScheme scheme(WidgetTester tester) =>
        Theme.of(tester.element(find.byType(ShareMySentenceSheet))).colorScheme;

    testWidgets('처음엔 안내 줄이 없고, 공유하면 성공 색', (tester) async {
      await seed(me);
      await open(tester);
      expect(find.byKey(const ValueKey('share-sheet-note')), findsNothing);

      await tap(tester, button('First one.', '공유'));
      await tap(tester, find.byKey(const ValueKey('share-sentence-confirm')));
      // 어두운 화면에서는 밝은 파랑이라 테마의 primary가 아니라 토큰을 쓴다.
      expect(noteColor(tester),
          tester.element(find.byType(ShareMySentenceSheet)).tokens.primary);
    });

    testWidgets('로그인하지 않았으면 경고 색', (tester) async {
      await seed('guest');
      await open(tester, account: 'guest');
      expect(noteColor(tester), scheme(tester).error);
    });
  });
}
