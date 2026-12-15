// 커뮤니티에 올리기 전에 거치는 문(2026-12-15, 애플 1.2).
//
// - 동의는 계정마다 한 번: 기기에 있으면 묻지 않고, 없으면 내 사람 문서를 본다
// - 처음이면 약속 창을 띄우고, 동의하면 기기와 사람 문서에 남긴다
// - 거를 말이 있으면 창도 띄우지 않고 막는다
// - 글·투표·질문·댓글·댓글 고치기·문장 공유 셋이 모두 이 문을 지난다
//
// 다른 테스트는 test/flutter_test_config.dart가 '이미 동의함'으로 두고 돈다.
// 여기서는 실제 저장소를 끼웠다가 돌려 둔다.
//
// 실행: flutter test test/features/community/shared/community_write_gate_test.dart
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/domain/objectionable_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late CommunityTermsStore store;
  CommunityTermsStore? before;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    await firestore.collection('users').doc('me').set({'displayName': '나'});
    store = CommunityTermsStore(firestore: firestore);
    before = CommunityTermsStore.debugOverride;
    CommunityTermsStore.debugOverride = store;
  });

  tearDown(() => CommunityTermsStore.debugOverride = before);

  Future<Object?> serverStamp() async =>
      (await firestore.collection('users').doc('me').get())
          .data()?[communityTermsAcceptedField];

  group('기억', () {
    test('처음에는 동의하지 않은 것', () async {
      expect(await store.hasAccepted('me'), isFalse);
    });

    test('동의하면 사람 문서와 기기에 남고, 다른 칸은 그대로다', () async {
      await store.accept('me');
      expect(await serverStamp(), isNotNull);
      final user =
          (await firestore.collection('users').doc('me').get()).data()!;
      expect(user['displayName'], '나');
      expect(await store.hasAccepted('me'), isTrue);
    });

    test('다른 기기에서 동의했으면(사람 문서에 있으면) 묻지 않고 기기에도 적는다', () async {
      await firestore
          .collection('users')
          .doc('me')
          .update({communityTermsAcceptedField: DateTime(2026, 12, 1)});
      expect(await store.hasAccepted('me'), isTrue);
      // 서버에서 지워도 기기에 적어 둔 것으로 안다.
      await firestore
          .collection('users')
          .doc('me')
          .update({communityTermsAcceptedField: null});
      expect(await store.hasAccepted('me'), isTrue);
    });

    test('계정마다 따로다', () async {
      await store.accept('me');
      expect(await store.hasAccepted('other'), isFalse);
    });

    test('빈 uid는 동의한 적 없는 것으로 보고 아무것도 쓰지 않는다', () async {
      await store.accept('');
      expect(await store.hasAccepted(''), isFalse);
    });
  });

  group('문', () {
    Future<bool?> pass(WidgetTester tester, List<String> texts,
        {List<String>? blocked}) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await passCommunityWriteGate(context,
                  uid: 'me', texts: texts, onBlocked: blocked?.add);
            },
            child: const Text('올리기'),
          ),
        ),
      ));
      await tester.tap(find.text('올리기'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('처음이면 약속 창을 띄우고, 동의하면 지나고 남긴다', (tester) async {
      final result = await pass(tester, ['안녕하세요']);
      expect(result, isNull, reason: '창이 떠 있는 동안은 기다린다');
      expect(
          find.byKey(const ValueKey('community-terms-dialog')), findsOneWidget);
      expect(find.text('이용 약관 보기'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('community-terms-agree')));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('community-terms-dialog')), findsNothing);
      await tester.runAsync(() async {
        expect(await store.hasAccepted('me'), isTrue);
      });
    });

    testWidgets('취소하면 지나지 못하고 다음에 또 묻는다', (tester) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await passCommunityWriteGate(context,
                  uid: 'me', texts: ['안녕하세요']);
            },
            child: const Text('올리기'),
          ),
        ),
      ));
      await tester.tap(find.text('올리기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('community-terms-cancel')));
      await tester.pumpAndSettle();
      expect(result, isFalse);

      await tester.tap(find.text('올리기'));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('community-terms-dialog')), findsOneWidget);
    });

    testWidgets('동의한 계정은 창 없이 지난다', (tester) async {
      await tester.runAsync(() => store.accept('me'));
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await passCommunityWriteGate(context,
                  uid: 'me', texts: ['안녕하세요']);
            },
            child: const Text('올리기'),
          ),
        ),
      ));
      await tester.tap(find.text('올리기'));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('community-terms-dialog')), findsNothing);
      expect(result, isTrue);
    });

    testWidgets('거를 말이 있으면 창도 띄우지 않고 막고 알린다', (tester) async {
      final said = <String>[];
      await pass(tester, ['제목', '이 병신아'], blocked: said);
      expect(
          find.byKey(const ValueKey('community-terms-dialog')), findsNothing);
      expect(said, [objectionableTextMessage]);
    });
  });

  // 문을 빠뜨린 글쓰기 자리가 있으면 그 길로만 거르지 않고 동의 없이 올라간다.
  group('모든 글쓰기 자리가 문을 지난다', () {
    String live(String path) => File(path)
        .readAsStringSync()
        .split('\n')
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    for (final path in [
      'lib/features/community/board/presentation/board_write_screen.dart',
      'lib/features/community/vote/presentation/vote_write_screen.dart',
      'lib/features/community/question/presentation/question_write_screen.dart',
      'lib/features/community/shared/presentation/comment_submit.dart',
      'lib/features/community/shared/presentation/widgets/comment_options_sheet.dart',
      'lib/features/collection/shell/presentation/widgets/share_my_sentence_sheet.dart',
    ]) {
      test(path.split('/').last, () {
        expect(live(path), contains('passCommunityWriteGate('));
      });
    }

    test('문장 상세와 내 문장 목록의 공유도 지난다', () {
      final source = live(
          'lib/features/collection/shell/presentation/widgets/sentence_collection_preview.dart');
      expect('passCommunityWriteGate('.allMatches(source).length, 2);
    });
  });
}
