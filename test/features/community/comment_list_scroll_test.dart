// 댓글을 쓴 뒤 목록을 맨 아래로 내리는 몫이 **한 곳**에 있다(정리 잡 반복 111).
//
// 전에는 이 열다섯 줄이 게시판·질문·투표 셋에 **글자까지 같게** 있었다. 셋 중
// 하나만 고치면 **그 화면만 안 내려간다** — 방금 쓴 댓글이 접힌 채로 남아
// 사람은 글이 올라갔는지 알 수 없다.
//
// 실행: flutter test test/features/community/comment_list_scroll_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/comment_list_scroll.dart';

class _Host extends StatefulWidget {
  const _Host({this.attach = true});

  /// false면 스크롤을 어디에도 붙이지 않는다(목록이 아직 안 그려진 때).
  final bool attach;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with CommentListScroll<_Host> {
  @override
  void dispose() {
    disposeScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          height: 300,
          child: widget.attach
              ? ListView(
                  controller: scrollController,
                  children: List.generate(
                      30, (i) => SizedBox(height: 50, child: Text('댓글 $i'))),
                )
              : const SizedBox(),
        ),
      );
}

void main() {
  _HostState state(WidgetTester tester) =>
      tester.state<_HostState>(find.byType(_Host));

  testWidgets('맨 아래까지 움직여 내린다', (tester) async {
    await tester.pumpWidget(const _Host());
    expect(state(tester).scrollController.offset, 0);

    state(tester).scrollToBottom();
    // 다음 프레임에 시작한다.
    await tester.pump();
    await tester.pumpAndSettle();

    final controller = state(tester).scrollController;
    expect(controller.offset, controller.position.maxScrollExtent);
  });

  // 처음 열 때처럼 움직임이 거추장스러운 때는 바로 뛴다.
  testWidgets('animated가 false면 바로 뛴다', (tester) async {
    await tester.pumpWidget(const _Host());

    state(tester).scrollToBottom(animated: false);
    await tester.pump();

    final controller = state(tester).scrollController;
    expect(controller.offset, controller.position.maxScrollExtent);
  });

  // 움직이는 중에는 아직 끝이 아니다. 이 검사가 없으면 '바로 뛰기'와
  // '움직이기'가 같은 것으로 보인다.
  testWidgets('움직이는 동안에는 아직 끝이 아니다', (tester) async {
    await tester.pumpWidget(const _Host());

    state(tester).scrollToBottom();
    // 한 번은 다음 프레임 콜백을 돌리고(여기서 animateTo가 시작된다), 한
    // 번은 움직임을 틱 하나 돌린다.
    await tester.pump();
    await tester.pump();
    await tester.pump(CommentListScroll.scrollDuration ~/ 2);

    final controller = state(tester).scrollController;
    expect(controller.offset, greaterThan(0));
    expect(controller.offset, lessThan(controller.position.maxScrollExtent));

    await tester.pumpAndSettle();
  });

  // 다음 프레임 사이에 화면이 사라질 수 있다. 버린 ScrollController를
  // 건드리면 터진다.
  testWidgets('화면이 사라지면 아무것도 하지 않는다', (tester) async {
    await tester.pumpWidget(const _Host());
    state(tester).scrollToBottom();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    // 여기서 터지면 mounted 검사가 없는 것이다.
  });

  testWidgets('목록이 아직 없으면 아무것도 하지 않는다', (tester) async {
    await tester.pumpWidget(const _Host(attach: false));

    state(tester).scrollToBottom();
    await tester.pump();
    expect(state(tester).scrollController.hasClients, isFalse);
    // 그린 것이 바뀌지 않으면 다음 그림이 예약되지 않아 위 pump로는 예약한 일이
    // 돌지 않는다. 그림을 하나 더 그려 실제로 돌린다 - 전에는 이 검사가 빈
    // 것이라 `!mounted || !hasClients`를 `&&`로 바꿔도 통과했다(정리 잡 반복 677).
    tester.binding.scheduleFrame();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  group('손으로 적어 둔 곳이 없다', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    // 자리를 이름으로 적지 않고 **범위로** 본다(반복 101). 범위는 커뮤니티
    // 기능 전체다 - 자막 구간 목록(`segments_section.dart`)도 같은 두 표식을
    // 쓰지만 **하는 일이 다르다**(고른 구간을 눈에 보이게 맞춘다. 끝으로
    // 내리는 것이 아니다). 넓게 잡으면 엉뚱한 것을 집는다(반복 107).
    test('댓글 목록을 내리는 곳이 커뮤니티 안에 한 곳뿐이다', () {
      final owners = Directory('lib/features/community')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) {
            final source = code(file.path);
            return source.contains('addPostFrameCallback') &&
                source.contains('position.maxScrollExtent');
          })
          .map((file) => file.path)
          .toList();
      expect(owners, [
        'lib/features/community/shared/presentation/comment_list_scroll.dart',
      ]);
    });

    test('댓글을 보낸 뒤에 목록을 내린다', () {
      final submit = code(
          'lib/features/community/shared/presentation/comment_submit.dart');
      expect(submit, contains('on CommentListScroll<T>'));
      final sent = submit.indexOf('await provider.addComment(');
      final scrolled = submit.indexOf('scrollToBottom()');
      expect(sent, greaterThan(0));
      expect(scrolled, greaterThan(sent));
    });

    test('세 화면이 그 몫을 섞어 쓴다', () {
      for (final path in [
        'lib/features/community/board/presentation/board_view_screen.dart',
        'lib/features/community/question/presentation/question_view_screen.dart',
        'lib/features/community/vote/presentation/vote_view_screen.dart',
      ]) {
        final source = code(path);
        expect(source, contains(RegExp(r'with\s+CommentListScroll<')),
            reason: path);
        // 내리는 일은 댓글을 보낸 뒤에 한다. 보내는 길이 CommentSubmit 한
        // 곳으로 가면서 부르는 자리도 거기로 갔다(정리 잡 반복 363).
        expect(source, contains('CommentSubmit<'), reason: path);
        // 떠날 때 버리는 것은 부르는 쪽 몫이다(dispose를 가로채지 않는다).
        expect(source, contains('disposeScroll()'), reason: path);
        // 제 스크롤을 또 만들면 안 된다.
        expect(source, isNot(contains('ScrollController _scrollController')),
            reason: path);
      }
    });

    // `mounted` 검사는 **바깥에서 안 보인다**: 화면이 사라지면 ListView도
    // 사라져 `hasClients`가 이미 false다. 반복 103·105에서 만난 '겹치는
    // 보장'과 같은 꼴이라 **줄을 지우지 않고 소스로 못 박는다** — 버린
    // ScrollController를 다른 길로 건드리면 그때 터진다.
    test('사라진 화면인지도 본다', () {
      final source = code(
          'lib/features/community/shared/presentation/comment_list_scroll.dart');
      final at = source.indexOf('addPostFrameCallback');
      expect(at, greaterThan(0));
      final body = source.substring(at, source.indexOf('final target', at));
      expect(body, contains('!mounted'));
    });

    // 세 화면이 서로 다른 속도로 움직이면 눈에 띈다. 한 곳에서 꺼낸다.
    test('움직이는 길이를 한 곳에 둔다', () {
      expect(
          CommentListScroll.scrollDuration, const Duration(milliseconds: 240));
      final source = code(
          'lib/features/community/shared/presentation/comment_list_scroll.dart');
      expect(source, contains('duration: scrollDuration'));
    });
  });
}
