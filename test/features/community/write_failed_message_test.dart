// 글을 올리지 못했을 때는 사라지는 토스트 대신 창으로 말한다(5차 308).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/write_failed_message.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.user);

  final AppUser? user;

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const writeScreens = [
  'lib/features/community/board/presentation/board_write_screen.dart',
  'lib/features/community/question/presentation/question_write_screen.dart',
  'lib/features/community/vote/presentation/vote_write_screen.dart',
];

String _flat(String code) => code.replaceAll(RegExp(r'\s+'), ' ');

void main() {
  test('올리지 못한 것과 로그인 안내는 창으로 띄운다', () {
    // 2.5초 토스트를 놓치면 글이 올라간 줄 알고 화면을 닫는다.
    for (final path in writeScreens) {
      final code = _flat(File(path).readAsStringSync());
      // 말은 communityLoginRequiredText 한 곳에서 정한다(5차 312). 그 창을
      // 띄우는 줄도 writerOrExplain 한 곳이다(정리 잡 반복 359).
      expect('writerOrExplain(context)'.allMatches(code).length, 1,
          reason: path);
      expect(code, isNot(contains('communityLoginRequiredText')), reason: path);
      expect(
          code,
          matches(RegExp(r'showWriteFailedMessage\( ?context, '
              r'[a-zA-Z]*[Pp]rovider\.errorMessage')),
          reason: path);
    }
  });

  test('로그인 안내 창을 띄우는 곳은 한 곳이다', () {
    final helper = _flat(File(
            'lib/features/community/shared/presentation/write_failed_message.dart')
        .readAsStringSync());
    expect(
        'showWriteFailedMessage(context, communityLoginRequiredText)'
            .allMatches(helper)
            .length,
        1);
  });

  group('writerOrExplain', () {
    Future<AppUser?> ask(WidgetTester tester, AppUser? signedIn) async {
      AppUser? got;
      await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
        value: _User(signedIn),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => got = writerOrExplain(context),
                child: const Text('올리기'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('올리기'));
      await tester.pumpAndSettle();
      return got;
    }

    testWidgets('로그인한 사람이면 그 사람을 주고 아무것도 띄우지 않는다', (tester) async {
      const me = AppUser(id: 'me', displayName: '앵무');
      expect(await ask(tester, me), same(me));
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsNothing);
    });

    testWidgets('로그인하지 않았으면 null을 주고 창으로 알린다', (tester) async {
      expect(await ask(tester, null), isNull);
      // 토스트가 아니라 창이다.
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(find.byKey(const ValueKey('write-failed-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsNothing);
    });
  });

  test('가벼운 안내는 토스트 그대로 쓴다', () {
    // 창을 띄우면 태그 하나 넣을 때마다 확인을 눌러야 한다.
    final board = _flat(File(writeScreens[0]).readAsStringSync());
    // 반복 419부터 한도는 PostValidator.maxBoardImages에서 꺼낸다.
    expect(board, contains('const max = PostValidator.maxBoardImages;'));
    expect(board, contains(r"showToast('사진은 $max장까지 넣을 수 있어요.')"));
    // 반복 420부터 태그 수도 PostValidator.maxTags에서 꺼낸다.
    // 줄바꿈은 포매터가 정하므로 괄호 안 빈칸은 보지 않는다.
    expect(
        board,
        contains(RegExp(r'showToast\(\s*writeTooManyTagsMessage\(\s*'
            r'PostValidator\.maxTags\)\)')));
    // 한도 숫자를 글에 손으로 적지 않는다(판단과 글이 따로 바뀌지 않게).
    expect(board, isNot(contains('태그는 20개')));
  });

  testWidgets('창에 말이 적히고 확인을 누르면 닫힌다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showWriteFailedMessage(context, '올리지 못했어요.'),
            child: const Text('열기'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
    expect(find.text('올리지 못했어요.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('write-failed-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('write-failed-dialog')), findsNothing);
  });
}
