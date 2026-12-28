// 댓글을 지우기 전에 세 화면 모두 한 번 물어야 한다(5차 399).
//
// 게시판만 물었고 질문·투표는 '지우기'를 누르는 순간 바로 지웠다.
// 창에는 '되돌릴 수 없어요'라고 적어 두고 두 화면은 묻지도 않았다.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_confirm.dart';

String _code(String path) => File(path)
    .readAsStringSync()
    .split('\n')
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

Future<void> _open(
    WidgetTester tester, Future<bool> Function(BuildContext) ask) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => ask(context),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('취소하면 false, 지우기를 누르면 true', (tester) async {
    await _open(tester, confirmDeleteComment);
    expect(
        find.byKey(const ValueKey('delete-comment-confirm')), findsOneWidget);
    expect(find.text('이 댓글을 지울까요?\n지우면 되돌릴 수 없어요.'), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('delete-comment-confirm')), findsNothing);

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-comment-confirm-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('delete-comment-confirm')), findsNothing);
  });

  test('세 화면이 같은 확인 창을 쓰고, 지운 댓글은 옵션을 열지 않는다', () {
    // 6차 반복 92·93에서 **셋 다 공용 시트**로 옮겼다. 확인 창과 지운 댓글
    // 가드가 그 안에 한 번만 있다. 전에는 화면 셋이 저마다 들고 있어서,
    // 한 곳만 잊으면 샜다(5차 399·400이 그 결함이다).
    final sheet = _code(
        'lib/features/community/shared/presentation/widgets/comment_options_sheet.dart');
    expect(sheet, contains('confirmDeleteComment(context)'));
    expect(sheet, contains('if (comment.isDeleted) return;'));
    // 가드가 시트를 띄우기 **전**이어야 한다.
    expect(sheet.indexOf('comment.isDeleted'),
        lessThan(sheet.indexOf('showCommunityOptionsSheet(')));

    const screens = [
      'lib/features/community/board/presentation/board_view_screen.dart',
      'lib/features/community/question/presentation/question_view_screen.dart',
      'lib/features/community/vote/presentation/vote_view_screen.dart',
    ];
    for (final path in screens) {
      final code = _code(path);
      expect(code, contains('showCommentOptionsSheet('),
          reason: '$path가 공용 시트를 쓰지 않는다');
      // 확인 창도, 지우기 흐름도 화면에 다시 적지 않는다.
      expect(code, isNot(contains('confirmDeleteComment(context)')),
          reason: '$path가 확인 창을 또 부른다');
      expect(code, isNot(contains("const Text('댓글 지우기'")), reason: path);
    }
  });

  testWidgets('글·질문·투표는 그 이름으로 묻는다(5차 400)', (tester) async {
    for (final kind in ['글', '질문', '투표']) {
      await _open(tester, (c) => confirmDeletePost(c, kind: kind));
      expect(find.byKey(const ValueKey('delete-post-confirm')), findsOneWidget);
      expect(find.text('$kind 지우기'), findsOneWidget);
      // '이 질문을'·'이 투표를'처럼 조사도 맞춘다.
      expect(find.textContaining('지우면 되돌릴 수 없어요'), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
    }
  });
  // 6차 반복 94·95에서 **셋 다 공용 글 옵션 시트**로 옮겼다. 확인 창을
  // 그 안에서 한 번만 부르고, 부르는 이름('글'·'투표'·'질문')만 받아 쓴다.
  test('글 지우기도 세 화면이 같은 창을 쓴다(5차 400)', () {
    final sheet = _code(
        'lib/features/community/shared/presentation/widgets/post_options_sheet.dart');
    // 이름을 받아서 확인 창·제목·알림에 같이 쓴다.
    expect(sheet, contains('confirmDeletePost(context, kind: kind)'));
    expect(sheet, contains("title: '\$kind 옵션'"));
    expect(sheet, contains('postDeletedMessage(kind)'));

    // 부르는 쪽이 이름을 준다. 반복 95에서 게시판까지 옮겼다.
    const callers = [
      ('lib/features/community/board/presentation/board_view_screen.dart', '글'),
      (
        'lib/features/community/question/presentation/question_view_screen.dart',
        '질문'
      ),
      ('lib/features/community/vote/presentation/vote_view_screen.dart', '투표'),
    ];
    for (final (path, kind) in callers) {
      final code = _code(path);
      expect(code, contains("kind: '$kind'"), reason: path);
      // 화면에 확인 창을 다시 적지 않는다.
      expect(code, isNot(contains('confirmDeletePost(context')), reason: path);
    }

    for (final path in [
      'lib/features/community/board/presentation/board_view_screen.dart',
      'lib/features/community/question/presentation/question_view_screen.dart',
      'lib/features/community/vote/presentation/vote_view_screen.dart',
    ]) {
      expect(_code(path), isNot(contains("const Text('글 지우기'")), reason: path);
    }
  });

  // 셋이 같은 네 가지를 갖는지. 하나만 빠뜨리면 그 화면에서만 안 된다.
  test('공용 글 옵션 시트가 네 가지를 다 갖는다', () {
    final sheet = _code(
        'lib/features/community/shared/presentation/widgets/post_options_sheet.dart');
    expect(sheet, contains("label: '고치기'"));
    expect(sheet, contains("label: '지우기'"));
    expect(sheet, contains('buildCommunityBlockAction('));
    expect(sheet, contains('buildCommunityReportAction('));
    // 수정이 지우기보다 앞이다.
    expect(
        sheet.indexOf("label: '고치기'"), lessThan(sheet.indexOf("label: '지우기'")));
    // 내 글인지는 시트가 센다.
    expect(sheet, contains('post.authorId == currentUser.id'));
    // 지운 뒤에는 그 화면을 닫는다.
    expect(sheet, contains('navigator.maybePop()'));
  });
}
