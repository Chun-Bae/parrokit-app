// 게시판 종류 값 셋(정리 잡 반복 145).
//
// `'board'`·`'vote'`·`'question'`은 `postTypeField`에 들어가는 값이고,
// **조회에도 그대로 들어간다**(`.where(postTypeField, isEqualTo: ...)`).
// 오타 하나면 목록이 조용히 빈다 - 터지지 않는다.
//
// 아직 화면·provider 여럿이 손으로 적는다. 한 번에 못 옮겨서 **저장·조회
// 길부터** 꿰는 중이고, 그동안 **새로 생기는 것은 막는다**(아래 래칫).
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';

void main() {
  String code(String path) => File(path)
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  test('값은 서버에 쌓인 글자 그대로다', () {
    // 바꾸면 이미 올라간 글을 못 찾는다.
    expect(boardPostType, 'board');
    expect(votePostType, 'vote');
    expect(questionPostType, 'question');
  });

  test('셋이 서로 다르다', () {
    expect({boardPostType, votePostType, questionPostType}, hasLength(3));
  });

  group('없으면 게시판 글로 본다', () {
    // 옛 글(칸이 없던 시절)이 게시판 목록에 그대로 남게 하려는 기울기다.
    // 뒤집으면 **옛 글이 게시판에서 사라진다.**
    test('글', () {
      expect(Post.fromJson(const {'id': 'p1'}).postType, boardPostType);
    });

    test('댓글', () {
      expect(Comment.fromJson(const {'id': 'c1'}).postType, boardPostType);
      expect(
          const Comment(
            id: 'c1',
            postId: 'p1',
            authorId: 'u1',
            authorNickname: '나',
            content: '내용',
          ).postType,
          boardPostType);
    });
  });

  test('아무것도 안 주면 게시판 글을 거른다', () async {
    // 저장소의 기본값이 조회에 그대로 들어간다.
    final firestore = FakeFirebaseFirestore();
    final repository = CommunityRepository(firestore: firestore);

    Future<void> seed(String id, String type) =>
        firestore.collection('posts').doc(id).set(Post(
              id: id,
              postType: type,
              category: '자유',
              title: '제목',
              content: '내용',
              snippet: '내용',
              authorId: 'u1',
              authorNickname: '나',
              createdAt: DateTime(2026, 1, 1),
            ).toJson());

    await seed('p1', votePostType);
    await seed('p2', boardPostType);

    final page = await repository.getPosts();

    expect(page.posts.map((p) => p.id), ['p2']);
  });

  group('저장·조회 길은 공용 값을 쓴다', () {
    const wired = {
      '글 모델': 'lib/data/models/post.dart',
      '댓글 모델': 'lib/data/models/comment.dart',
      '글 저장소':
          'lib/features/community/board/data/repositories/community_repository_post.dart',
      '글 쓰기':
          'lib/features/community/shell/domain/usecases/post/add_post_usecase.dart',
    };

    test('꿴 자리에 손으로 적은 값이 없다', () {
      final pattern = RegExp(r"'(board|vote|question)'");
      wired.forEach((name, path) {
        final source = path == 'lib/data/models/post.dart'
            // 선언 세 줄은 당연히 글자를 적는다.
            ? code(path)
                .replaceAll(RegExp(r"const String \w+PostType = '\w+';"), '')
            : code(path);
        expect(pattern.hasMatch(source), isFalse, reason: '$name($path)');
      });
    });

    test('적어 둔 파일이 실제로 있다', () {
      for (final path in wired.values) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    });
  });

  // 커뮤니티 메뉴의 `boardType`은 경로로 넘어가 활동 목록의 **조회**에
  // 들어간다(반복 146). 같은 글자를 쓰는 `colorKey`는 **색 고르는 열쇠**라
  // 묶지 않는다 - 서버 값과 색이 한 줄로 엮이면 안 된다.
  test('메뉴의 게시판 종류는 공용 값을 쓰고, 색 열쇠는 따로다', () {
    final factory = code(
        'lib/features/community/menu/data/factories/community_menu_section_factory.dart');
    expect(RegExp(r"boardType: '(board|vote|question)'").hasMatch(factory),
        isFalse,
        reason: 'boardPostType·votePostType·questionPostType을 쓴다');
    for (final value in ['boardPostType', 'votePostType']) {
      expect(factory, contains('boardType: $value'), reason: value);
    }
    // 색 열쇠는 공용 값을 끌어다 쓰지 않는다.
    expect(RegExp(r'colorKey: \w+PostType').hasMatch(factory), isFalse);
  });

  // 내 활동 쪽 셋(반복 147). 메뉴가 넘긴 `boardType`을 받아 **어느 조회를
  // 돌릴지**(저장소), **어떤 화면 갈래로 갈지**(화면), **빈 글귀를 무엇으로
  // 할지**(빈 글귀)를 고른다. 비교하는 값이 메뉴와 어긋나면 갈래를 잘못
  // 골라 목록·글귀가 조용히 엇나간다.
  test('내 활동 쪽은 메뉴와 같은 값으로 갈래를 고른다', () {
    final pattern = RegExp(r"'(board|vote|question)'");
    for (final path in [
      'lib/features/community/activity/data/repositories/activity_repository_impl.dart',
      'lib/features/community/activity/presentation/activity_screen.dart',
    ]) {
      expect(pattern.hasMatch(code(path)), isFalse, reason: path);
    }
  });

  // 알림 쪽(반복 148). 알림 문서의 `boardType`은 **서버가 글의 `postType`을
  // 그대로 옮겨 적은 것**이다(`postData.postType || "board"`). 이름만 다르고
  // 값은 같다. 그래서 값은 공용으로 쓰고, 서버가 쓰는 글자와 같은지 본다.
  group('알림의 게시판 종류', () {
    test('알림 쪽에 손으로 적은 값이 없다', () {
      final pattern = RegExp(r"'(board|vote|question)'");
      for (final path in [
        'lib/features/community/notification/presentation/widgets/community_notification_tile.dart',
        'lib/features/community/notification/presentation/widgets/community_notification_chip.dart',
        'lib/features/community/notification/presentation/utils/notification_text.dart',
        'lib/features/community/notification/data/models/community_notification_model.dart',
      ]) {
        expect(pattern.hasMatch(code(path)), isFalse, reason: path);
      }
    });

    test('서버가 쓰는 글자와 같다', () {
      final server = code('functions/src/communityNotifications.ts');
      // 글에 종류가 없으면 서버도 게시판으로 본다. 앱의 기울기와 같아야
      // 옛 글의 알림이 게시판 알림으로 읽힌다.
      expect(server, contains('postData.postType) || "$boardPostType"'));
      // 투표 마감 알림은 서버가 종류를 못 박아 쓴다.
      expect(server, contains('boardType: "$votePostType"'));
      expect(server, contains('case "$questionPostType":'));
      expect(server, contains('case "$votePostType":'));
    });

    test('알림 모델도 없으면 게시판으로 본다', () {
      final model = code(
          'lib/features/community/notification/data/models/community_notification_model.dart');
      expect(model, contains("json['boardType'] as String? ?? boardPostType"));
    });
  });

  // 투표가 쓰이고·걸러지고·보이는 길(반복 150). **쓰는 쪽이 가장 위험하다** -
  // 투표 글을 다른 글자로 저장하면 그 글은 투표 목록에 영영 안 나온다.
  // 서버에 그대로 쌓이므로 앱을 고쳐도 이미 올라간 글은 안 돌아온다.
  group('투표 길', () {
    const files = {
      '투표 쓰기':
          'lib/features/community/vote/presentation/vote_write_screen.dart',
      '투표 목록': 'lib/features/community/vote/presentation/vote_screen.dart',
      '투표 provider':
          'lib/features/community/vote/presentation/provider/community_provider_vote.dart',
      '투표 보기': 'lib/features/community/vote/presentation/vote_view_screen.dart',
    };

    test('손으로 적은 값이 없다', () {
      files.forEach((name, path) {
        expect(code(path).contains("'vote'"), isFalse, reason: name);
      });
    });

    test('투표 글은 투표 값으로 저장한다', () {
      expect(code(files['투표 쓰기']!), contains('postType: votePostType'));
    });

    test('투표 목록은 투표 값으로 불러온다', () {
      final list = code(files['투표 목록']!);
      expect(
          RegExp(r'fetchPosts\(\s*postType: votePostType')
              .allMatches(list)
              .length,
          2,
          reason: '처음 열 때와 당겨서 새로 고칠 때');
    });
  });

  // 질문 길(반복 151). 쓰는 쪽은 usecase라 거기 테스트가 **실제로 저장되는
  // 글**을 본다(`question_usecases_test.dart`).
  group('질문 길', () {
    const files = {
      '질문 쓰기':
          'lib/features/community/shell/domain/usecases/question/add_question_usecase.dart',
      '질문 목록':
          'lib/features/community/question/presentation/question_screen.dart',
      '질문 거르개':
          'lib/features/community/question/presentation/question_filter.dart',
      '질문 보기':
          'lib/features/community/question/presentation/question_view_screen.dart',
    };

    test('손으로 적은 값이 없다', () {
      files.forEach((name, path) {
        expect(code(path).contains("'question'"), isFalse, reason: name);
      });
    });

    test('질문 목록은 질문 값으로 불러온다', () {
      final list = code(files['질문 목록']!);
      expect(
          RegExp(r'fetchPosts\(\s*postType: questionPostType')
              .allMatches(list)
              .length,
          3,
          reason: '처음 열 때, 당겨서 새로 고칠 때, 한참 떠났다 돌아왔을 때');
    });
  });

  // 게시판 길(반복 152). 쓰는 쪽은 `board_post_type_test.dart`가 실제로
  // 저장해 본다.
  group('게시판 길', () {
    const files = {
      '게시판 목록': 'lib/features/community/board/presentation/board_screen.dart',
      '게시판 provider':
          'lib/features/community/board/presentation/provider/community_provider_post.dart',
      '게시판 보기':
          'lib/features/community/board/presentation/board_view_screen.dart',
      '커뮤니티 provider':
          'lib/features/community/shell/presentation/providers/community_provider.dart',
    };

    test('손으로 적은 값이 없다', () {
      files.forEach((name, path) {
        expect(code(path).contains("'board'"), isFalse, reason: name);
      });
    });

    test('게시판 목록은 게시판 값으로 불러온다', () {
      expect(
          RegExp(r'fetchPosts\(postType: boardPostType')
              .allMatches(code(files['게시판 목록']!))
              .length,
          3,
          reason: '처음 열 때, 당겨서 새로 고칠 때, 한참 떠났다 돌아왔을 때');
    });
  });

  // 경로·없는 글 화면·활동 카드·댓글 쓰기(반복 153). 댓글 쓰기는 **들고 있는
  // 글을 못 찾으면 게시판으로 본다** - 그 값으로 댓글의 종류가 저장된다.
  test('경로·보이는 쪽·댓글 쓰기에 손으로 적은 값이 없다', () {
    final pattern = RegExp(r"'(board|vote|question)'");
    for (final path in [
      'lib/core/app/router/app_routes.dart',
      'lib/features/community/shell/presentation/missing_post_view.dart',
      'lib/features/community/activity/presentation/widgets/activity_card.dart',
      'lib/features/community/shell/presentation/providers/community_provider_comment.dart',
    ]) {
      expect(pattern.hasMatch(code(path)), isFalse, reason: path);
    }
  });

  // 래칫이 **0**에 닿았다(반복 145 → 155: 122 → 0). 이제 '늘지 않는다'가
  // 아니라 **'하나도 없다'**다.
  //
  // 한 번에 못 옮기는 동안은 수를 못 박고 조각마다 내렸다(122 → 105 → 74 →
  // 62 → 36 → 28 → 23 → 17 → 9 → 0). 다 옮겼으니 이 검사는 다른 `lib/` 전체
  // 가드와 같은 꼴이 된다.
  test('손으로 적은 게시판 종류 값이 하나도 없다', () {
    final pattern = RegExp(r"'(board|vote|question)'");
    final where = <String, int>{};
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('.g.dart')) continue;
      // 선언한 파일은 뺀다. 메뉴 색 열쇠는 글자만 같은 **다른 상수**다
      // (반복 149, `community_menu_entry.dart`).
      if (entity.path == 'lib/data/models/post.dart') continue;
      if (entity.path ==
          'lib/features/community/menu/domain/entities/community_menu_entry.dart') {
        continue;
      }
      final n = pattern.allMatches(code(entity.path)).length;
      if (n > 0) where[entity.path] = n;
    }
    expect(where, isEmpty,
        reason: 'boardPostType·votePostType·questionPostType을 쓴다');
  });

  // 위 검사가 **실제로 무엇을 잡는지** 한 번 확인해 둔다. 반복 154에서 가드를
  // 고치다 통째로 꺼 버린 적이 있다 - 찾는 꼴이 틀리면 아무것도 못 잡고 늘
  // 통과한다. 줄 끝 주석은 세고, 줄 머리 주석은 안 센다.
  test('위 검사의 꼴이 살아 있다', () {
    final pattern = RegExp(r"'(board|vote|question)'");
    expect(pattern.hasMatch("x == 'vote'"), isTrue);
    expect(pattern.hasMatch("final t = boardPostType;"), isFalse);
    expect(code('lib/data/models/post.dart'), contains("'board'"),
        reason: '선언 파일에는 있어야 한다 - 없으면 code()가 줄을 다 버리는 것');
  });
}
