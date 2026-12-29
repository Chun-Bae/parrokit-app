// 게시판 글쓰기·고치기 화면에서 '완료'·'수정'을 누르면(정리 잡 반복 357).
//
// 올리는 길(`_submitPost`)이 한 줄도 돌지 않았다. 틀리면
// - 고른 주제·태그와 다르게 올라간다
// - 고치기인데 새 글이 하나 더 올라간다
// - 못 올렸는데 '올리는 중' 창이 그대로 남아 화면이 잠긴다(밖을 눌러도 안 닫히는 창이다)
// - 못 올렸는데 화면이 닫혀 쓴 글이 사라진다
//
// 올리기·고치기는 `CommunityProvider`의 확장이라 진짜 Provider에 가짜 저장소를 끼운다.
// 사진 고르기는 가짜로 바꿔 장수·차례만 본다. 올린 사진 보기(Image.network)는
// 여기서 다루지 않는다.
//
// 실행: flutter test test/features/community/board_write_screen_test.dart
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/board/presentation/board_write_screen.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/write_blocked_reason.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/domain/validators/post_validator.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(
      id: 'me', displayName: '앵무', photoUrl: 'https://example.com/me.png');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 올리는 글과 고치는 글을 적어만 둔다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  /// 목록에 이미 있는 글(고칠 글).
  List<Post> posts = [];

  final added = <Post>[];
  final updated = <(String, Map<String, dynamic>)>[];

  /// 다음 쓰기가 던질 것. null이면 된다.
  Object? failure;

  /// 채워 두면 쓰기가 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  Future<void> _write() async {
    await gate?.future;
    final error = failure;
    if (error != null) throw error;
  }

  @override
  Future<Post> addPost(Post post) async {
    added.add(post);
    await _write();
    return post;
  }

  @override
  Future<void> updatePost(String postId, Map<String, dynamic> data) async {
    updated.add((postId, Map.of(data)));
    await _write();
  }

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      PostPage(posts: posts, lastDocument: null, hasMore: false);
}

class _Images extends CommunityImageService {
  final uploaded = <String>[];

  @override
  Future<String?> uploadImageToStorage(File imageFile,
      {required String userId,
      required String postId,
      void Function(double progress)? onProgress}) async {
    uploaded.add(imageFile.path);
    return 'https://cdn${imageFile.path}';
  }

  @override
  Future<void> deleteImagesQuietly(Iterable<String> imageUrls) async {}
}

/// 고르는 창. 진짜처럼 '한 장까지'는 여러 장 고르기로 못 받고, 안드로이드처럼
/// 장수를 막아 주지 않는다.
class _Picker extends ImagePicker {
  List<String> next = [];
  final asked = <({int? limit, double? maxWidth})>[];

  @override
  Future<List<XFile>> pickMultiImage(
      {double? maxWidth,
      double? maxHeight,
      int? imageQuality,
      int? limit,
      bool requestFullMetadata = true}) async {
    if (limit != null && limit < 2) throw ArgumentError.value(limit);
    asked.add((limit: limit, maxWidth: maxWidth));
    return [for (final path in next) XFile(path)];
  }

  @override
  Future<XFile?> pickImage(
      {required ImageSource source,
      double? maxWidth,
      double? maxHeight,
      int? imageQuality,
      CameraDevice preferredCameraDevice = CameraDevice.rear,
      bool requestFullMetadata = true}) async {
    asked.add((limit: 1, maxWidth: maxWidth));
    return next.isEmpty ? null : XFile(next.first);
  }
}

Post _mine() => Post(
      id: 'p1',
      postType: 'board',
      category: '꿀팁',
      title: '원래 제목',
      content: '원래 내용',
      snippet: '원래 내용',
      authorId: 'me',
      authorNickname: '앵무',
      tags: const ['쉐도잉'],
    );

/// 알림 허락을 물었는지만 센다(안드로이드 점검 197번).
class _Notifications extends ChangeNotifier
    implements CommunityNotificationProvider {
  int asked = 0;

  @override
  Future<void> askAfterWrite() async => asked++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;
  late _Notifications notifications;
  late _Images images;

  setUp(() {
    images = _Images();
    user = _User();
    notifications = _Notifications();
    repo = _Repo();
    community = CommunityProvider(
      repository: repo,
      imageService: images,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  /// 게시판 목록에서 글쓰기(또는 고치기)로 들어온 꼴. 닫히면 '게시판'이 보인다.
  Future<void> open(WidgetTester tester, {Post? edit}) async {
    tester.view.physicalSize = const Size(440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
        ChangeNotifierProvider<CommunityNotificationProvider>.value(
            value: notifications),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => BoardWriteScreen(editPost: edit))),
                child: const Text('게시판'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('게시판'));
    await tester.pumpAndSettle();
    expect(find.byType(BoardWriteScreen), findsOneWidget);
  }

  Future<void> pickTopic(WidgetTester tester, String topic) async {
    await tester.tap(find.text('주제를 골라 주세요'));
    await tester.pumpAndSettle();
    expect(find.text('게시판 주제 고르기'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, topic));
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester,
      {String title = '  쉐도잉 이렇게 해요  ', String content = ' 하루 십 분씩 '}) async {
    await tester.enterText(find.byType(TextField).at(0), title);
    await tester.enterText(find.byType(TextField).at(1), content);
    await tester.pump();
  }

  /// 오른쪽 위 단추('완료'·'수정'). 올리는 창은 도는 표시가 있어 settle을 못 쓴다.
  Finder submitButton() => find
      .descendant(
          of: find.byType(BoardWriteScreen), matching: find.byType(TextButton))
      .first;

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(submitButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  bool enabled(WidgetTester tester) =>
      tester.widget<TextButton>(submitButton()).onPressed != null;

  Future<void> addTag(WidgetTester tester, String tag) async {
    final field = find.byType(TextField).last;
    await tester.enterText(field, tag);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> openTagInput(WidgetTester tester) async {
    await tester.tap(find.text('태그'));
    await tester.pump();
    expect(find.byType(TextField), findsNWidgets(3));
  }

  String? blockedLine(WidgetTester tester) {
    final found = find.byKey(const ValueKey('board-blocked-reason'));
    return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
  }

  // 본문이 비었을 때 칸 아래에 TIP 상자가 있었다. 칸 안의 안내("쉐도잉에 도움이
  // 된 표현, 자막 활용 팁, 학습 루틴을…")와 같은 말을 세 번 했다. 지킬 것은 처음
  // 올릴 때 '커뮤니티 약속'이 알린다(12-28).
  testWidgets('본문 칸 아래에 같은 말을 되풀이하는 안내 상자가 없고, 칸은 처음부터 넓다', (tester) async {
    await open(tester);

    expect(find.text('TIP'), findsNothing);
    expect(find.textContaining('학습 루틴'), findsOneWidget);
    expect(find.textContaining('저작권'), findsNothing);

    // 전에는 글자를 쳐야 칸이 넓어졌다. 빈 칸의 아래쪽을 눌러도 본문에 들어간다.
    final body = find.byWidgetPredicate((w) =>
        w is TextField && (w.decoration?.hintText ?? '').contains('학습 루틴'));
    final before = tester.getSize(body).height;
    expect(before, greaterThan(400));
    await tester.enterText(body, '적은 글');
    await tester.pump();
    expect(tester.getSize(body).height, before);
  });

  /// 지금 자판이 가 있는 칸의 글 칸 차례. 없으면 -1.
  int focusedField(WidgetTester tester) => tester
      .stateList<EditableTextState>(find.byType(EditableText))
      .toList()
      .indexWhere((field) => field.widget.focusNode.hasFocus);

  // 본문 칸이 420으로 정해져 있어, 아이패드에서는 종이 아래 절반을 눌러도 아무
  // 일이 없었다(12-29 아이패드).
  testWidgets('넓은 화면에서도 종이 맨 아래를 누르면 본문에 적는다', (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(820, 1180);
    await tester.pumpAndSettle();
    final tool = tester.getRect(find.textContaining('사진 (')).top;
    await tester.tapAt(Offset(410, tool - 40));
    await tester.pump();
    expect(focusedField(tester), 1);
  });

  testWidgets('긴 글은 칸이 같이 늘어나 종이 전체로 읽는다', (tester) async {
    await open(tester);
    // 글이 길면 제목은 위로 밀려 안 보인다. 본문은 늘 마지막 칸이다.
    final body = find.byType(TextField).last;
    final before = tester.getSize(body).height;
    await tester.enterText(body, List.filled(60, '한 줄').join('\n'));
    await tester.pumpAndSettle();
    expect(tester.getSize(body).height, greaterThan(before * 2));
    final inner = find.descendant(of: body, matching: find.byType(Scrollable));
    expect(tester.state<ScrollableState>(inner).position.maxScrollExtent, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('종이를 끌면 손을 뗀 뒤에 자판이 내려간다', (tester) async {
    await open(tester);
    final body = find.byType(TextField).last;
    await tester.enterText(body, List.filled(60, '한 줄').join('\n'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    final finger = await tester
        .startGesture(tester.getCenter(find.byType(CustomScrollView)));
    for (var i = 0; i < 5; i++) {
      await finger.moveBy(const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // 끄는 도중에 내리면 아이패드에서 손을 뗀 신호를 잃고 화면이 굳는다.
    expect(tester.testTextInput.isVisible, isTrue);

    await finger.up();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    // 그냥 누르기만 하면 자판이 다시 올라온다.
    await tester.tap(body, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('제목에서 다음이나 Enter를 누르면 본문으로 간다', (tester) async {
    await open(tester);
    await tester.showKeyboard(find.byType(TextField).at(0));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(focusedField(tester), 1);

    await tester.showKeyboard(find.byType(TextField).at(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(focusedField(tester), 1);
  });

  group('올릴 수 없으면 올리지 않고 까닭을 말한다', () {
    // 작은 폰에서 글자를 키우면 단추 옆 좁은 자리에서 '주제를 / 골라 주 / 세요.'로
    // 접혔다(손님 눈 목록 28 '구2', 12-26).
    testWidgets('단추 옆에 다 안 들어가면 아래 줄에 한 줄로 적는다', (tester) async {
      await open(tester);
      final reason = find.byKey(const ValueKey('board-blocked-reason'));
      final photo = find.textContaining('사진 (');
      // 테스트 글꼴은 글자마다 네모라 진짜보다 넓다. 넉넉한 폭에서 먼저 본다.
      tester.view.physicalSize = const Size(700, 1000);
      await tester.pumpAndSettle();
      final oneLine = tester.getSize(reason).height;
      expect(tester.getCenter(reason).dy,
          moreOrLessEquals(tester.getCenter(photo).dy, epsilon: 1),
          reason: '들어가면 전처럼 같은 줄');
      expect(tester.getRect(reason).right, moreOrLessEquals(700 - 28));

      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      expect(tester.getSize(reason).height, oneLine);
      expect(tester.getRect(reason).top,
          greaterThanOrEqualTo(tester.getRect(photo).bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('주제를 안 골랐을 때', (tester) async {
      await open(tester);
      await write(tester);
      expect(blockedLine(tester), writeNeedsTopicMessage);

      await submit(tester);
      expect(repo.added, isEmpty);
      // 아래 줄과 알림, 두 곳에 보인다.
      expect(find.text(writeNeedsTopicMessage), findsNWidgets(2));
      expect(find.byType(BoardWriteScreen), findsOneWidget);
    });

    testWidgets('긴 제목은 접혀서 다 보인다', (tester) async {
      await open(tester);
      final field = find.byType(TextField).at(0);
      final oneLine = tester.getSize(field).height;
      await write(tester,
          title: '미드 한 편을 자막 없이 끝까지 보려면 하루에 얼마나 들어야 하는지 궁금해서 적어 보는 글이에요');
      expect(tester.getSize(field).height, greaterThan(oneLine));
    });

    testWidgets('제목·내용이 비었을 때', (tester) async {
      await open(tester);
      await pickTopic(tester, '꿀팁');
      expect(blockedLine(tester), writeNeedsTitleMessage);

      await write(tester, content: '  ');
      expect(blockedLine(tester), writeNeedsContentMessage);
      await submit(tester);
      expect(repo.added, isEmpty);
    });

    testWidgets('다 채우면 까닭이 걷힌다', (tester) async {
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      expect(blockedLine(tester), isNull);
    });

    testWidgets('로그인하지 않았을 때는 창으로 알리고 올리는 창은 띄우지 않는다', (tester) async {
      user.user = null;
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await submit(tester);

      expect(repo.added, isEmpty);
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(find.text('글을 올리는 중이에요…'), findsNothing);
    });
  });

  // 손님 눈 목록 43 '커3', 12-27 에뮬레이터.
  group('사진', () {
    late _Picker picker;
    setUp(() => BoardWriteScreen.picker = picker = _Picker());
    tearDown(() => BoardWriteScreen.picker = null);

    Future<void> pick(WidgetTester tester, List<String> paths) async {
      picker.next = paths;
      await tester.tap(find.textContaining('사진 ('));
      await tester.pumpAndSettle();
    }

    Future<List<String>> submitted(WidgetTester tester) async {
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await submit(tester);
      return images.uploaded;
    }

    testWidgets('여섯 장을 골라도 고른 차례로 다섯 장만 들어가고 알린다', (tester) async {
      await open(tester);
      await pick(tester, ['/1', '/2', '/3', '/4', '/5', '/6']);
      expect(find.text('사진 (5/5)'), findsOneWidget);
      expect(find.text('사진은 5장까지 넣을 수 있어요.'), findsOneWidget);
      expect(picker.asked.single.limit, 5);
      expect(picker.asked.single.maxWidth, 2048, reason: '원본 크기로 올리지 않는다');
      expect(await submitted(tester), ['/1', '/2', '/3', '/4', '/5']);
    });

    testWidgets('한 자리만 남아도 다섯째 사진을 넣을 수 있다', (tester) async {
      await open(tester);
      await pick(tester, ['/1', '/2', '/3', '/4']);
      expect(find.text('사진 (4/5)'), findsOneWidget);
      await pick(tester, ['/5']);
      expect(find.text('사진 (5/5)'), findsOneWidget);
      expect(find.textContaining('열 수 없는 사진'), findsNothing);

      await pick(tester, ['/6']);
      expect(picker.asked, hasLength(2), reason: '다 찼으면 고르는 창을 열지 않는다');
      expect(find.text('사진은 5장까지 넣을 수 있어요.'), findsOneWidget);
    });

    testWidgets('하나 빼면 그 사진만 빠지고, 길게 눌러 끌면 차례가 바뀐다', (tester) async {
      await open(tester);
      await pick(tester, ['/1', '/2', '/3', '/4']);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      // 이름 없는 단추와 사진으로 나뉘지 않고 하나로 읽힌다(아이폰).
      final photo = tester.getSemantics(find.bySemanticsLabel('넣은 사진 1'));
      expect(photo, containsSemantics(isButton: true, hasTapAction: true));
      expect(photo.getSemanticsData().customSemanticsActionIds, isNotEmpty,
          reason: '화면 읽기로도 차례를 바꿀 수 있다');
      await tester.tap(find.bySemanticsLabel('사진 2 빼기'));
      await tester.pumpAndSettle();
      expect(find.text('사진 (3/5)'), findsOneWidget);
      semantics.dispose();

      // 셋째(/4)를 맨 앞으로.
      final photos = find.descendant(
          of: find.byType(ReorderableListView), matching: find.byType(Image));
      final drag = await tester.startGesture(tester.getCenter(photos.at(2)));
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 6; i++) {
        await drag.moveBy(const Offset(-40, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(await submitted(tester), ['/4', '/1', '/3']);
    });

    testWidgets('고치는 글의 사진 차례만 바꿔도 고친 것으로 친다', (tester) async {
      await open(tester,
          edit: _mine().copyWith(
              hasImage: true, imageUrls: ['https://a/1', 'https://a/2']));
      final strip =
          tester.widget<ReorderableListView>(find.byType(ReorderableListView));
      strip.onReorder(0, 2);
      await tester.pump();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.text('버리기'), findsOneWidget);
    });
  });

  group('주제 고르기', () {
    testWidgets("'전체'를 뺀 주제가 뜨고, 고르면 시트가 닫히며 그 주제가 적힌다", (tester) async {
      await open(tester);
      await tester.tap(find.text('주제를 골라 주세요'));
      await tester.pumpAndSettle();

      for (final topic in ['자유', '추천해요', '꿀팁', '일상', '분석']) {
        expect(find.widgetWithText(ChoiceChip, topic), findsOneWidget);
      }
      expect(find.widgetWithText(ChoiceChip, '전체'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, '일상'));
      await tester.pumpAndSettle();
      expect(find.text('게시판 주제 고르기'), findsNothing);
      expect(find.text('일상'), findsOneWidget);
      expect(find.text('주제를 골라 주세요'), findsNothing);
      expect(find.byType(BoardWriteScreen), findsOneWidget);
    });
  });

  group('태그', () {
    testWidgets('엔터로 붙이고, 같은 것은 한 번만, 지울 수 있다', (tester) async {
      await open(tester);
      expect(find.byType(TextField), findsNWidgets(2));
      await openTagInput(tester);
      expect(find.text('0/${PostValidator.maxTags}'), findsOneWidget);

      await addTag(tester, '  쉐도잉 ');
      expect(find.text('#쉐도잉'), findsOneWidget);
      expect(find.text('1/${PostValidator.maxTags}'), findsOneWidget);
      // 붙이고 나면 칸을 비운다.
      expect(
          tester
              .widget<TextField>(find.byType(TextField).last)
              .controller!
              .text,
          isEmpty);

      await addTag(tester, '쉐도잉');
      expect(find.text('#쉐도잉'), findsOneWidget);
      expect(find.text('1/${PostValidator.maxTags}'), findsOneWidget);

      await addTag(tester, '미드추천');
      expect(find.text('#미드추천'), findsOneWidget);

      await tester.tap(find.descendant(
          of: find.widgetWithText(Chip, '#쉐도잉'), matching: find.byType(Icon)));
      await tester.pump();
      expect(find.text('#쉐도잉'), findsNothing);
      expect(find.text('#미드추천'), findsOneWidget);
    });

    testWidgets('#과 쉼표로 적은 태그는 나눠 붙인다', (tester) async {
      await open(tester);
      await openTagInput(tester);
      await addTag(tester, '#쉐도잉, 미드추천');
      expect(find.text('#쉐도잉'), findsOneWidget);
      expect(find.text('#미드추천'), findsOneWidget);
      expect(find.text('2/${PostValidator.maxTags}'), findsOneWidget);
    });

    testWidgets('너무 긴 태그는 붙이지 않고 알린다', (tester) async {
      await open(tester);
      await openTagInput(tester);
      final long = '가' * (PostValidator.maxTagLength + 1);
      await addTag(tester, long);

      expect(find.text('#$long'), findsNothing);
      expect(find.text('태그는 ${PostValidator.maxTagLength}글자까지 쓸 수 있어요.'),
          findsOneWidget);

      // 딱 맞는 길이는 붙는다.
      final fits = '나' * PostValidator.maxTagLength;
      await addTag(tester, fits);
      expect(find.text('#$fits'), findsOneWidget);
    });

    testWidgets('스무 개를 넘기면 붙이지 않고 알린다', (tester) async {
      await open(tester);
      await openTagInput(tester);
      for (var i = 1; i <= PostValidator.maxTags; i++) {
        await addTag(tester, '태그$i');
      }
      expect(find.text('${PostValidator.maxTags}/${PostValidator.maxTags}'),
          findsOneWidget);

      await addTag(tester, '하나더');
      expect(find.text('태그는 20개까지 붙일 수 있어요.'), findsOneWidget);
      expect(find.text('${PostValidator.maxTags}/${PostValidator.maxTags}'),
          findsOneWidget);
    });

    // 그림과 글자 사이를 누르면 아무 일이 없었다(손님 눈 목록 30 '푸2').
    testWidgets('태그 그림과 글자 사이를 눌러도 열리고, 누를 자리가 넉넉하다', (tester) async {
      await open(tester);
      final icon = tester.getRect(find.byIcon(Icons.tag_rounded));
      final label = tester.getRect(find.text('태그'));
      expect(label.left, greaterThan(icon.right));
      await tester
          .tapAt(Offset((icon.right + label.left) / 2, icon.center.dy - 20));
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(3));
    });

    testWidgets('태그 도구를 다시 누르면 입력 칸이 접힌다', (tester) async {
      await open(tester);
      await openTagInput(tester);
      await tester.tap(find.text('태그'));
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(2));
    });
  });

  group('새 글을 올리면', () {
    testWidgets('고른 주제·적은 글·태그가 그대로 가고 화면을 닫는다', (tester) async {
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await openTagInput(tester);
      await addTag(tester, '쉐도잉');
      await submit(tester);
      await tester.pumpAndSettle();

      expect(repo.added, hasLength(1));
      expect(repo.updated, isEmpty);
      final post = repo.added.single;
      expect(post.title, '쉐도잉 이렇게 해요');
      expect(post.content, '하루 십 분씩');
      expect(post.category, '꿀팁');
      expect(post.postType, 'board');
      expect(post.tags, ['쉐도잉']);
      expect(post.authorId, 'me');
      expect(post.authorNickname, '앵무');
      expect(post.authorAvatarUrl, 'https://example.com/me.png');
      expect(post.imageUrls, isEmpty);
      expect(post.id, isNotEmpty);

      // 올리는 창도, 글쓰기 화면도 닫혔다.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(BoardWriteScreen), findsNothing);
      expect(find.text('게시판'), findsOneWidget);
      expect(notifications.asked, 1);
    });

    // 엔터를 누르지 않은 태그를 말없이 버렸다(손님 눈 목록 30 '푸2').
    testWidgets('엔터를 안 누른 태그도 붙여 올린다', (tester) async {
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await openTagInput(tester);
      await addTag(tester, '쉐도잉');
      await tester.enterText(find.byType(TextField).last, ' 미드추천 ');
      await submit(tester);
      await tester.pumpAndSettle();
      expect(repo.added.single.tags, ['쉐도잉', '미드추천']);
    });

    testWidgets('적어 둔 태그가 너무 길면 올리지 않고 알린다', (tester) async {
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await openTagInput(tester);
      await tester.enterText(
          find.byType(TextField).last, '가' * (PostValidator.maxTagLength + 1));
      await submit(tester);
      expect(repo.added, isEmpty);
      expect(find.text('태그는 ${PostValidator.maxTagLength}글자까지 쓸 수 있어요.'),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('이름이 없는 사람은 알 수 없음으로 올라간다', (tester) async {
      user.user = const AppUser(id: 'me');
      await open(tester);
      await pickTopic(tester, '자유');
      await write(tester);
      await submit(tester);

      expect(repo.added.single.authorNickname, '알 수 없음');
      expect(repo.added.single.authorAvatarUrl, isNull);
    });

    testWidgets('올리는 동안 닫을 수 없는 창이 뜨고, 단추는 꺼져 한 번만 나간다', (tester) async {
      repo.gate = Completer<void>();
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('글을 올리는 중이에요…'), findsOneWidget);
      expect(enabled(tester), isFalse);
      // 뒤로가기로도, 창 밖을 눌러도 안 닫힌다.
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('글을 올리는 중이에요…'), findsOneWidget);
      expect(repo.added, hasLength(1));

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(BoardWriteScreen), findsNothing);
      expect(repo.added, hasLength(1));
    });
  });

  group('못 올렸을 때', () {
    testWidgets('올리는 창을 걷고 까닭을 창으로 알리며(원문 감춤) 화면과 글을 둔다', (tester) async {
      repo.failure = Exception('PERMISSION_DENIED posts/p1');
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await write(tester);
      await submit(tester);

      expect(find.text('글을 올리는 중이에요…'), findsNothing);
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.text(communityErrorText(CommunityJob.write, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('PERMISSION'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('write-failed-ok')));
      await tester.pumpAndSettle();
      expect(find.byType(BoardWriteScreen), findsOneWidget);
      expect(find.text('  쉐도잉 이렇게 해요  '), findsOneWidget);
      expect(find.text('꿀팁'), findsOneWidget);
      // 다시 누를 수 있다.
      expect(enabled(tester), isTrue);
      repo.failure = null;
      await submit(tester);
      await tester.pumpAndSettle();
      expect(repo.added, hasLength(2));
      // 첫 번째가 실은 올라갔더라도 같은 글이 둘이 되지 않는다.
      expect(repo.added.first.id, isNotEmpty);
      expect(repo.added.last.id, repo.added.first.id);
      expect(find.byType(BoardWriteScreen), findsNothing);
    });
  });

  group('고치기', () {
    Future<void> openEdit(WidgetTester tester) async {
      repo.posts = [_mine()];
      await community.fetchPosts(refresh: true);
      await open(tester, edit: _mine());
    }

    testWidgets('원래 글·주제·태그가 채워져 있고 말이 고치기로 바뀐다', (tester) async {
      await openEdit(tester);

      // '고치기'를 눌러 들어온다. 제목도 같은 말을 쓰고, 맨 위 단추는 보관함의
      // 고치기 창처럼 '저장'이다(12-28).
      expect(find.text('글 고치기'), findsOneWidget);
      expect(find.text('글 수정'), findsNothing);
      expect(find.text('글쓰기'), findsNothing);
      expect(find.widgetWithText(TextButton, '저장'), findsOneWidget);
      expect(find.text('원래 제목'), findsOneWidget);
      expect(find.text('원래 내용'), findsOneWidget);
      expect(find.text('꿀팁'), findsOneWidget);
      expect(find.text('#쉐도잉'), findsOneWidget);
    });

    // 전에는 손대지 않고 '저장'을 눌러도 그대로 저장돼 글에 '(고침)'이 붙었다.
    // 댓글·문장·프로필 고치기는 이미 막고 있었다(12-28).
    testWidgets('바꾼 것이 없으면 저장하지 않고 알린다', (tester) async {
      await openEdit(tester);
      expect(blockedLine(tester), noChangesMessage);

      await submit(tester);
      expect(repo.updated, isEmpty);
      expect(find.byType(BoardWriteScreen), findsOneWidget);

      // 앞뒤 빈칸은 저장할 때 떼니 바뀐 것이 아니다.
      await write(tester, title: '원래 제목 ', content: '원래 내용');
      expect(blockedLine(tester), noChangesMessage);

      await write(tester, title: '원래 제목!', content: '원래 내용');
      expect(blockedLine(tester), isNull);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(repo.updated.single.$2['title'], '원래 제목!');
    });

    testWidgets('저장을 누르면 새 글이 아니라 그 글을 고친다', (tester) async {
      await openEdit(tester);
      await write(tester, title: ' 고친 제목 ', content: ' 고친 내용 ');
      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(repo.added, isEmpty);
      expect(repo.updated, hasLength(1));
      final (id, data) = repo.updated.single;
      expect(id, 'p1');
      expect(data['title'], '고친 제목');
      expect(data['content'], '고친 내용');
      expect(data['category'], '꿀팁');
      expect(data['tags'], ['쉐도잉']);
      expect(data['imageUrls'], isEmpty);
      expect(find.byType(BoardWriteScreen), findsNothing);
      // 고친 것은 새로 답을 기다리는 때가 아니다.
      expect(notifications.asked, 0);
    });

    // 질문·투표도 이 화면에서 고친다. 거기에는 주제도 태그도 사진도 없는데 칸이
    // 떠서, 달아도 글에 안 나왔다(손님 눈 목록 32 '브2').
    for (final (type, category, word, busy) in [
      ('question', 'Q&A', '질문', '질문을 고치는 중이에요…'),
      ('vote', '투표', '투표', '투표를 고치는 중이에요…'),
    ]) {
      testWidgets('$word을 고칠 때는 제목과 내용만 있고 나머지는 그대로 남는다', (tester) async {
        final post = _mine().copyWith(postType: type, category: category);
        repo
          ..posts = [post]
          ..gate = Completer<void>();
        await community.fetchPosts(refresh: true);
        await open(tester, edit: post);

        expect(find.text('$word 고치기'), findsOneWidget);
        expect(find.text(category), findsNothing);
        expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
        expect(find.text('태그'), findsNothing);
        expect(find.textContaining('사진 ('), findsNothing);
        expect(find.text('#쉐도잉'), findsNothing);

        await write(tester, title: '고친 제목', content: '');
        expect(blockedLine(tester), writeNeedsContentMessage);
        expect(find.text('TIP'), findsNothing);

        await write(tester, title: '고친 제목', content: '고친 내용');
        await tester.tap(submitButton());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(busy), findsOneWidget);
        repo.gate!.complete();
        await tester.pumpAndSettle();

        final (_, data) = repo.updated.single;
        expect(data['title'], '고친 제목');
        expect(data['category'], category);
        expect(data['tags'], ['쉐도잉']);
        expect(community.posts.single.title, '고친 제목');
        expect(find.byType(BoardWriteScreen), findsNothing);
      });
    }

    testWidgets('엔터를 안 누른 태그만 있어도 버릴지 묻는다', (tester) async {
      await openEdit(tester);
      await openTagInput(tester);
      await tester.enterText(find.byType(TextField).last, '미드');
      await tester.pump();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
    });

    testWidgets('고치는 동안에는 고치는 중이라고 한다', (tester) async {
      repo.gate = Completer<void>();
      await openEdit(tester);
      await write(tester, title: '고친 제목', content: '고친 내용');
      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('글을 고치는 중이에요…'), findsOneWidget);
      expect(find.text('글을 올리는 중이에요…'), findsNothing);

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(BoardWriteScreen), findsNothing);
    });

    testWidgets('고칠 글이 목록에 없으면 그렇게 알리고 화면을 둔다', (tester) async {
      // 목록을 읽지 않았다(글 목록은 최신 것만 들고 있다).
      await open(tester, edit: _mine());
      await write(tester, title: '고친 제목', content: '고친 내용');
      await submit(tester);

      expect(repo.updated, isEmpty);
      expect(find.byKey(const ValueKey('write-failed-dialog')), findsOneWidget);
      expect(find.textContaining('고칠 글을 찾지 못했어요'), findsOneWidget);
      expect(find.byType(BoardWriteScreen), findsOneWidget);
    });
  });

  group('닫기', () {
    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
    }

    testWidgets('새 글: 적은 것이 없으면 바로 닫힌다(주제만 고른 것은 안 친다)', (tester) async {
      await open(tester);
      await pickTopic(tester, '꿀팁');
      await close(tester);
      expect(find.byType(BoardWriteScreen), findsNothing);
    });

    testWidgets('새 글: 태그만 붙여도 버릴지 묻는다', (tester) async {
      await open(tester);
      await openTagInput(tester);
      await addTag(tester, '쉐도잉');
      await close(tester);

      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('draft-discard')));
      await tester.pumpAndSettle();
      expect(find.byType(BoardWriteScreen), findsNothing);
      expect(repo.added, isEmpty);
    });

    testWidgets('새 글: 엔터를 안 누른 태그만 있어도 버릴지 묻는다', (tester) async {
      await open(tester);
      await openTagInput(tester);
      await tester.enterText(find.byType(TextField).last, '쉐도잉');
      await tester.pump();
      await close(tester);
      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('draft-discard')));
      await tester.pumpAndSettle();
    });

    testWidgets('고치기: 바꾼 것이 없으면 바로 닫힌다', (tester) async {
      await open(tester, edit: _mine());
      await close(tester);
      expect(find.byType(BoardWriteScreen), findsNothing);
    });

    testWidgets('고치기: 태그를 하나 지웠으면 버릴지 묻는다', (tester) async {
      await open(tester, edit: _mine());
      await tester.tap(find.descendant(
          of: find.widgetWithText(Chip, '#쉐도잉'), matching: find.byType(Icon)));
      await tester.pump();
      await close(tester);

      expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('draft-keep')));
      await tester.pumpAndSettle();
      expect(find.byType(BoardWriteScreen), findsOneWidget);
    });
  });

  // 사진 한도(정리 잡 반복 419). 한도는 `PostValidator.maxBoardImages` 한 곳이고
  // 남은 칸 계산·안내·'사진 (n/한도)'가 그것을 쓴다.
  group('사진 한도', () {
    const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');
    late Directory dir;
    late List<MethodCall> pickerCalls;
    late List<String> nextPick;

    /// 가로세로 1점짜리 PNG.
    const png = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];

    setUp(() {
      dir = Directory.systemTemp.createTempSync('board_images');
      pickerCalls = [];
      nextPick = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pickerChannel, (call) async {
        pickerCalls.add(call);
        return nextPick;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pickerChannel, null);
      dir.deleteSync(recursive: true);
    });

    List<String> photos(int count) => [
          for (var i = 0; i < count; i++)
            (File('${dir.path}/p$i.png')..writeAsBytesSync(png)).path,
        ];

    Future<void> tapPhotos(WidgetTester tester) async {
      await tester.tap(find.textContaining('사진 ('));
      await tester.pumpAndSettle();
    }

    testWidgets('처음엔 0/한도로 보이고, 사진첩에 남은 칸만큼만 고르게 한다', (tester) async {
      await open(tester);
      expect(
          find.text('사진 (0/${PostValidator.maxBoardImages})'), findsOneWidget);

      nextPick = photos(2);
      await tapPhotos(tester);
      expect(pickerCalls, hasLength(1));
      int limitOf(MethodCall call) => (call.arguments as Map)['limit'] as int;
      expect(limitOf(pickerCalls.single), PostValidator.maxBoardImages);
      expect(
          find.text('사진 (2/${PostValidator.maxBoardImages})'), findsOneWidget);

      nextPick = photos(1);
      await tapPhotos(tester);
      expect(limitOf(pickerCalls.last), PostValidator.maxBoardImages - 2);
    });

    testWidgets('한도를 채우면 사진첩을 열지 않고 알린다', (tester) async {
      await open(tester);
      nextPick = photos(PostValidator.maxBoardImages);
      await tapPhotos(tester);
      expect(find.text('사진 (5/5)'), findsOneWidget,
          reason: '한도가 바뀌면 이 글도 같이 고친다');

      pickerCalls.clear();
      await tapPhotos(tester);
      expect(pickerCalls, isEmpty);
      expect(find.text('사진은 ${PostValidator.maxBoardImages}장까지 넣을 수 있어요.'),
          findsOneWidget);
    });

    test('글쓰기 화면은 한도를 손으로 적지 않는다', () {
      final code = File(
              'lib/features/community/board/presentation/board_write_screen.dart')
          .readAsStringSync();
      expect(code, isNot(contains('5 - currentCount')));
      expect(code, isNot(contains('사진은 5장')));
      expect(code, isNot(contains('}/5)')));
      expect('PostValidator.maxBoardImages'.allMatches(code), hasLength(3));
    });
  });
}
