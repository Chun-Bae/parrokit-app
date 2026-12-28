// 댓글을 고칠 수 있다(6차 반복 75, 사용자 요청).
//
// 글에는 '수정'이 있는데 댓글 옵션에는 지우기·차단·신고뿐이었다. 오타를
// 바로잡으려면 지우고 다시 써야 했는데, **댓글 지우기는 흔적을 남긴다**
// (status만 'deleted'로 바꾸고 '이 댓글은 삭제된 댓글입니다.'를 넣는다.
// 규칙도 delete를 막는다). 그래서 오타 하나에 그 자리가 영구히 남고
// 좋아요 수도 잃었다.
//
// 규칙(firestore.rules)은 처음부터 글쓴이에게
// ['status', 'content', 'updatedAt']을 열어 주고 있었다. 앱만 안 쓰고 있었다.
//
// 실행: flutter test test/features/community/comment_edit_test.dart
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/comment_edit_dialog.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';

Future<String?> openDialog(
  WidgetTester tester, {
  required String content,
  bool reply = false,
}) async {
  String? result;
  var popped = false;
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await showCommentEditDialog(context,
                content: content, reply: reply);
            popped = true;
          },
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  return popped ? result : null;
}

void main() {
  group('고치는 창', () {
    testWidgets('글을 고치면 고친 글을 돌려준다', (tester) async {
      await openDialog(tester, content: '좋은 글이네오');
      await tester.enterText(
          find.byKey(const ValueKey('comment-edit-input')), '좋은 글이네요');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('comment-edit-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('comment-edit-dialog')), findsNothing);
    });

    testWidgets('바뀐 것이 없으면 막고 까닭을 적는다', (tester) async {
      await openDialog(tester, content: '그대로');
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('comment-edit-save')))
              .onPressed,
          isNull);
      expect(find.text('바뀐 것이 없어요.'), findsOneWidget);
    });

    // 앞뒤 빈칸(정리 잡 반복 890). 위 테스트는 돌려받은 값을 안 보고 옛 글에 빈칸이
    // 없어서, 옛 글 쪽과 돌려주는 쪽 `.trim()`을 빼도 통과했다 - 그러면 옛 댓글에
    // 빈칸이 붙어 있으면 손대지 않아도 저장되고, 고친 댓글에 빈칸이 붙은 채 올라간다.
    testWidgets('옛 글의 앞뒤 빈칸은 바뀐 것으로 보지 않는다', (tester) async {
      await openDialog(tester, content: '  그대로 ');
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('comment-edit-save')))
              .onPressed,
          isNull);
      expect(find.text('바뀐 것이 없어요.'), findsOneWidget);
    });

    testWidgets('저장하면 앞뒤 빈칸을 뗀 글을 돌려준다', (tester) async {
      String? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showCommentEditDialog(context, content: '옛 글');
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('comment-edit-input')), '  새 글  ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('comment-edit-save')));
      await tester.pumpAndSettle();
      expect(result, '새 글');
    });

    testWidgets('비우면 막고 까닭을 적는다', (tester) async {
      await openDialog(tester, content: '무언가');
      await tester.enterText(
          find.byKey(const ValueKey('comment-edit-input')), '   ');
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('comment-edit-save')))
              .onPressed,
          isNull);
      expect(find.text('댓글을 적어야 고칠 수 있어요.'), findsOneWidget);
    });

    testWidgets('답글이면 답글이라고 부른다', (tester) async {
      await openDialog(tester, content: '무언가', reply: true);
      expect(find.text('답글 고치기'), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('comment-edit-input')), '');
      await tester.pumpAndSettle();
      expect(find.text('답글을 적어야 고칠 수 있어요.'), findsOneWidget);
    });
  });

  group('서버에 쓰는 것', () {
    late FakeFirebaseFirestore firestore;
    late CommunityRepository repository;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      repository = CommunityRepository(firestore: firestore);
    });

    Future<void> seed() => firestore
            .collection('posts')
            .doc('post_1')
            .collection('comments')
            .doc('c1')
            .set({
          'authorId': 'user_1',
          'content': '좋은 글이네오',
          'status': 'active',
          'likeCount': 3,
          'createdAt': '2026-11-30T00:00:00.000',
          'updatedAt': '2026-11-30T00:00:00.000',
        });

    // 규칙이 열어 준 칸만 건드려야 한다. 다른 칸이 섞이면 서버가 거절한다.
    test('content와 updatedAt만 바꾼다', () async {
      await seed();

      await repository.updateComment('post_1', 'c1', '좋은 글이네요');

      final data = (await firestore
              .collection('posts')
              .doc('post_1')
              .collection('comments')
              .doc('c1')
              .get())
          .data()!;
      expect(data['content'], '좋은 글이네요');
      expect(data['updatedAt'], isNot('2026-11-30T00:00:00.000'));
      // 지우고 다시 쓰면 잃는 것들이다. 고치기는 건드리지 않는다.
      expect(data['likeCount'], 3);
      expect(data['status'], 'active');
      expect(data['createdAt'], '2026-11-30T00:00:00.000');
      expect(data['authorId'], 'user_1');
    });

    // 글에는 editHistory가 있지만 규칙이 댓글에는 그 칸을 열어 주지 않는다.
    // 몰래 끼워 넣으면 서버가 수정을 통째로 거절한다.
    test('editHistory를 쓰지 않는다', () async {
      await seed();
      await repository.updateComment('post_1', 'c1', '고침');
      final data = (await firestore
              .collection('posts')
              .doc('post_1')
              .collection('comments')
              .doc('c1')
              .get())
          .data()!;
      expect(data.containsKey('editHistory'), isFalse);
    });
  });

  group('규칙과 화면', () {
    String source(String path) =>
        File(path).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

    // 규칙이 허용하는 칸과 앱이 쓰는 칸이 같아야 한다. 규칙을 좁히면 수정이
    // 조용히 permission-denied가 된다.
    test('규칙이 글쓴이의 content 수정을 허용한다', () {
      final rules = source('firestore.rules');
      expect(
          rules,
          contains(
              "isCommentAuthor() && changesOnly(['status', 'content', 'updatedAt'])"));
      // 댓글은 지우지 않고 status만 바꾼다. 그래서 고치기가 필요했다.
      expect(rules, contains('allow delete: if false'));
    });

    // 셋 중 하나만 넣으면 또 갈라진다. 지우기 확인이 게시판에만 있던 것이
    // 5차 399·400이다.
    // 셋이 **같은 시트**를 쓴다(6차 반복 92). 전에는 셋이 같은 다섯 가지를
    // 저마다 적어 두어, 하나만 빠뜨리면 그 화면에서만 안 됐다.
    test('셋 다 같은 댓글 옵션 시트를 쓴다', () {
      for (final path in [
        'lib/features/community/board/presentation/board_view_screen.dart',
        'lib/features/community/vote/presentation/vote_view_screen.dart',
        'lib/features/community/question/presentation/question_view_screen.dart',
      ]) {
        final screen = source(path);
        // 화면 안에 다섯 가지를 다시 적어 두면 안 된다.
        expect(screen, isNot(contains('showCommentEditDialog(')), reason: path);
      }

      // 셋 다 공용 시트를 부른다(반복 93에서 게시판까지 옮겼다).
      for (final path in [
        'lib/features/community/board/presentation/board_view_screen.dart',
        'lib/features/community/vote/presentation/vote_view_screen.dart',
        'lib/features/community/question/presentation/question_view_screen.dart',
      ]) {
        expect(
            source(path), contains('showCommentOptionsSheet( context: context'),
            reason: path);
      }

      // 게시판 핸들러는 **지웠다**(반복 96, 사용자 승인). 댓글·글 옵션이
      // 공용 시트로 옮겨 가면서 빈 통만 남았고, 쓰는 곳도 없었다.
      // 되살아나면 비대칭이 다시 자랄 자리이므로 없는지 본다.
      expect(
          File('lib/features/community/board/presentation/handlers/board_options_handler.dart')
              .existsSync(),
          isFalse,
          reason: '빈 핸들러가 다시 생겼다');

      // 공용 시트가 다섯 가지를 다 갖는다.
      final sheet = source(
          'lib/features/community/shared/presentation/widgets/comment_options_sheet.dart');
      expect(sheet, contains("label: '고치기'"));
      expect(sheet, contains("label: '지우기'"));
      expect(sheet, contains('buildCommunityBlockAction('));
      expect(sheet, contains('buildCommunityReportAction('));
      expect(sheet, contains('showCommentEditDialog('));
      expect(sheet, contains('confirmDeleteComment('));
      // 수정이 지우기보다 앞이다(글 옵션과 같은 차례).
      expect(sheet.indexOf("label: '고치기'"),
          lessThan(sheet.indexOf("label: '지우기'")));
      // 내 댓글인지는 시트가 센다. 부르는 쪽이 세면 한 화면만 다를 수 있다.
      expect(sheet, contains('comment.authorId == currentUser.id'));
    });

    // 지운 댓글을 고치면 '삭제된 댓글입니다' 자리에 글이 되살아난다.
    // 화면 셋이 다 막지만, 한 곳만 잊어도 새므로 provider가 또 막는다.
    test('지운 댓글은 provider가 막는다', () {
      final provider = source(
          'lib/features/community/shell/presentation/providers/community_provider_comment.dart');
      final at = provider.indexOf('Future<bool> updateComment(');
      expect(at, greaterThan(0));
      final body = provider.substring(
          at, provider.indexOf('Future<bool> deleteComment(', at));
      expect(body, contains('isDeleted'));
      expect(body, contains('return false;'));
      // 열기 전에도 막는다. 반복 92에서 **공용 시트로 옮겼다** - 전에는
      // 화면 셋이 저마다 막았고, 그래서 한 곳만 잊으면 샜다.
      final sheet = source(
          'lib/features/community/shared/presentation/widgets/comment_options_sheet.dart');
      expect(sheet, contains('if (comment.isDeleted) return;'));
      // 그 가드가 시트를 띄우기 **전**이어야 한다.
      expect(sheet.indexOf('comment.isDeleted'),
          lessThan(sheet.indexOf('showCommunityOptionsSheet(')));
      // 셋 다 그 가드를 공용 시트에 맡긴다. 화면이 또 막을 필요는 없지만,
      // 목록에서 이름을 지우는 쪽은 그대로 `status`를 본다.
      expect(
          source(
              'lib/features/community/board/presentation/board_view_screen.dart'),
          isNot(contains('confirmDeleteComment(')));
    });
  });
}
