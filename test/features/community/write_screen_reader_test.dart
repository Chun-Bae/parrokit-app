// 화면 읽기(TalkBack·VoiceOver)로 커뮤니티 글을 쓰는 사람
// (손님 눈 목록 31 '므2', 2026-12-26).
//
// 에뮬레이터에서 화면 읽기가 받는 목록을 뽑아 보니
// - 질문 쓰기의 보상·마감 슬라이더가 '0%', '15%'로만 읽혔다
// - 고른 주제가 '꿀팁'으로만, 마감이 '3일 뒤'로만 읽혀 무엇인지 몰랐다
// - 사진을 빼는 X와 답글을 그만두는 X에는 이름이 없었다
// - 글을 적은 칸은 적은 글만 읽혀 제목인지 본문인지 몰랐다
//
// 실행: flutter test test/features/community/write_screen_reader_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/board/presentation/board_write_screen.dart';
import 'package:parrokit/features/community/question/presentation/question_write_screen.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/reply_cancel_button.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shell/presentation/sections/community_shell_write_sheet.dart';
import 'package:parrokit/features/community/vote/presentation/vote_write_screen.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser =>
      const AppUser(id: 'me', displayName: '앵무', crackers: 5000);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _photo = 'assets/characters/nest_parrot/blink-v3-sheet.png';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>(create: (_) => _User()),
        ChangeNotifierProvider<CommunityProvider>(
          create: (_) => CommunityProvider(
            repository: CommunityRepository(firestore: FakeFirebaseFirestore()),
            imageService: CommunityImageService(),
            userService:
                FirebaseUserService(firestore: FakeFirebaseFirestore()),
          ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light, home: screen),
    ));
    await tester.pumpAndSettle();
  }

  SemanticsNode node(String label) =>
      find.semantics.byLabel(label).evaluate().single;
  SemanticsNode value(String value) =>
      find.semantics.byValue(value).evaluate().single;

  group('질문 쓰기', () {
    testWidgets('슬라이더는 퍼센트가 아니라 값을 읽는다', (tester) async {
      await open(tester, const QuestionWriteScreen());
      expect(value('보상 크래커 100개').increasedValue, '보상 크래커 200개');
      expect(value('마감 기한 3일 뒤').increasedValue, '마감 기한 4일 뒤');

      tester.semantics.increase(find.semantics.byValue('마감 기한 3일 뒤'));
      await tester.pumpAndSettle();
      expect(find.text('4일 뒤'), findsOneWidget);
      expect(find.semantics.byValue('마감 기한 4일 뒤'), findsOne);
    });

    testWidgets('적은 칸은 이름과 함께 읽는다', (tester) async {
      await open(tester, const QuestionWriteScreen());
      // 빈 칸은 안내 글이 이름이다. 둘 다 읽으면 같은 말을 두 번 듣는다.
      expect(find.semantics.byLabel('제목'), findsNothing);
      await tester.enterText(find.byType(TextField).at(0), '이 표현 맞나요');
      await tester.enterText(find.byType(TextField).at(1), '궁금해요');
      await tester.pumpAndSettle();
      expect(
          node('제목'), containsSemantics(isTextField: true, value: '이 표현 맞나요'));
      expect(node('내용'), containsSemantics(isTextField: true, value: '궁금해요'));
    });
  });

  group('게시판 글쓰기', () {
    testWidgets('주제·사진·태그가 단추로 읽히고 태그 칸이 열렸는지 알린다', (tester) async {
      await open(tester, const BoardWriteScreen());
      expect(node('게시판 주제\n주제를 골라 주세요'),
          containsSemantics(isButton: true, hasTapAction: true));
      expect(node('사진 (0/5)'),
          containsSemantics(isButton: true, hasTapAction: true));
      expect(
          node('태그'),
          containsSemantics(
              isButton: true, hasExpandedState: true, isExpanded: false));

      tester.semantics.tap(find.semantics.byLabel('태그'));
      await tester.pumpAndSettle();
      expect(node('태그'), containsSemantics(isExpanded: true));
    });

    testWidgets('넣은 태그와 사진은 무엇을 빼는지 읽힌다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'write_draft.board': jsonEncode({
          'accountId': 'me',
          'draft': {
            'title': '제목이에요',
            'content': '',
            'topic': '꿀팁',
            'tags': ['쉐도잉', '미드'],
            'images': [_photo, _photo],
          },
        }),
      });
      await open(tester, const BoardWriteScreen());

      expect(node('게시판 주제\n꿀팁'), containsSemantics(isButton: true));
      expect(find.byTooltip('미드 태그 빼기'), findsOneWidget);
      // 태그 자체는 누를 수 없다. 전에는 '사용할 수 없는 단추'로 읽혔다.
      expect(node('#쉐도잉'), isNot(containsSemantics(isButton: true)));

      expect(find.semantics.byLabel('넣은 사진 1'), findsOne);
      expect(node('사진 2 빼기'),
          containsSemantics(isButton: true, hasTapAction: true));
      tester.semantics.tap(find.semantics.byLabel('사진 2 빼기'));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('사진 2 빼기'), findsNothing);
      expect(find.text('사진 (1/5)'), findsOneWidget);
    });

    // X가 사진 밖으로 삐져나와, 그려진 동그라미의 바깥쪽을 누르면 안 눌렸다.
    testWidgets('사진의 X는 어디를 눌러도 눌린다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'write_draft.board': jsonEncode({
          'accountId': 'me',
          'draft': {
            'title': '제목이에요',
            'content': '',
            'tags': <String>[],
            'images': [_photo, _photo],
          },
        }),
      });
      await open(tester, const BoardWriteScreen());
      final closes = find.descendant(
          of: find.byType(ReorderableListView),
          matching: find.byIcon(Icons.close));
      expect(closes, findsNWidgets(2));
      await tester.tapAt(tester.getTopRight(closes.first) + const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.text('사진 (1/5)'), findsOneWidget);
    });
  });

  group('투표 만들기', () {
    testWidgets('마감과 항목이 이름과 함께 읽힌다', (tester) async {
      await open(tester, const VoteWriteScreen());
      expect(node('마감 기한\n3일 뒤'),
          containsSemantics(isButton: true, hasTapAction: true));
      expect(node('항목 추가하기'),
          containsSemantics(isButton: true, hasTapAction: true));

      await tester.tap(find.text('항목 추가하기'));
      await tester.enterText(find.byType(TextField).at(3), '사과');
      await tester.pumpAndSettle();
      expect(node('항목 2'), containsSemantics(isTextField: true, value: '사과'));
      expect(find.byTooltip('항목 3 빼기'), findsOneWidget);
    });
  });

  testWidgets('무엇을 올릴지 고르는 줄은 단추다', (tester) async {
    await open(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () => showCommunityWriteBottomSheet(context),
                child: const Text('열기'))));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    for (final line in ['글쓰기', '문장 공유하기', '질문하기', '투표 만들기']) {
      expect(find.semantics.byLabel(RegExp('^$line\n')).evaluate().single,
          containsSemantics(isButton: true, hasTapAction: true),
          reason: line);
    }
  });

  testWidgets('답글 그만 쓰기 단추는 이름이 있고 눌린다', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: Center(child: ReplyCancelButton(onTap: () => taps++))));
    tester.semantics.tap(find.semantics.byLabel('답글 그만 쓰기'));
    await tester.tapAt(
        tester.getTopLeft(find.byType(ReplyCancelButton)) + const Offset(3, 3));
    expect(taps, 2);
  });

  // 화면을 이름으로 적어 두면 새 화면을 놓친다. lib 전체에서 그림만 있는 누를
  // 곳을 훑어, 가까이에 화면 읽기가 읽을 이름이 있는지 본다.
  test('그림만 있는 단추는 모두 이름이 있다', () {
    final tap = RegExp(r'\b(GestureDetector|InkWell|InkResponse)\(');
    final named = RegExp(r'Text\(|semanticLabel|[tT]ooltip|Semantics\(|label');
    final nameless = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final match in tap.allMatches(source)) {
        var end = match.end;
        for (var depth = 1; depth > 0 && end < source.length; end++) {
          if (source[end] == '(') depth++;
          if (source[end] == ')') depth--;
        }
        final body = source.substring(match.start, end);
        if (!body.contains('onTap:') || !body.contains('Icon(')) continue;
        final before = source.substring(
            match.start < 900 ? 0 : match.start - 900, match.start);
        if (named.hasMatch(body) || before.contains('Semantics(')) continue;
        final line = '\n'.allMatches(source.substring(0, match.start)).length;
        nameless.add('${file.path}:${line + 1}');
      }
    }
    expect(nameless, [
      // 이름은 부르는 쪽이 tooltip으로 준다. 셋 다 준다.
      startsWith(
          'lib/features/collection/clip/player/presentation/widgets/circle_icon_button.dart'),
    ]);
  });
}
