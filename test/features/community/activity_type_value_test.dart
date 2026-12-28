// 내 활동 종류 값을 한 곳에서 꺼낸다(정리 잡 반복 170).
//
// 메뉴가 경로로 `activityType`을 넘기고, 활동 저장소가 그 값으로 무엇을 읽을지
// 가른다. 양쪽이 글자를 손으로 적고 있었다 - 메뉴 쪽만 틀리면 저장소의 어느
// 갈래에도 안 걸려 **목록이 조용히 빈다.** 제목은 메뉴에서 꺼내므로
// (`activity_title_test`) 화면은 멀쩡해 보인다.
//
// 반복 171에서 화면 쪽 둘까지 옮겨 커뮤니티 코드에 손으로 적은 자리가 없다.
//
// 실행: flutter test test/features/community/activity_type_value_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/features/community/menu/data/factories/community_menu_section_factory.dart';

/// 선언 이름 → 값. 새 종류를 더하면 여기에도 적어야 아래가 지나간다.
const _byName = {
  'writtenActivity': writtenActivity,
  'writtenPostedActivity': writtenPostedActivity,
  'commentedActivity': commentedActivity,
  'likedActivity': likedActivity,
  'likedCommentActivity': likedCommentActivity,
  'scrapedActivity': scrapedActivity,
};

const _declarationFile =
    'lib/features/community/activity/domain/entities/activity_item.dart';
const _menuFile =
    'lib/features/community/menu/data/factories/community_menu_section_factory.dart';
const _repositoryFile =
    'lib/features/community/activity/data/repositories/activity_repository_impl.dart';

/// 그 자리에 올 수 있는 값 글자 모두.
final _literal =
    RegExp(r"'(written_posted|written|commented|liked_comment|liked|scraped)'");

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

Set<String> _menuActivityTypes() => {
      for (final section in const CommunityMenuSectionFactory().build())
        for (final item in section.items)
          if (item.activityType != null) item.activityType!,
    };

/// 커뮤니티 코드 파일(선언 파일은 뺀다).
List<String> _communityFiles() => [
      for (final entity
          in Directory('lib/features/community').listSync(recursive: true))
        if (entity is File &&
            entity.path.endsWith('.dart') &&
            entity.path != _declarationFile)
          entity.path,
    ];

/// 커뮤니티 코드에서 값을 손으로 적은 자리 수.
Map<String, int> _handWritten() {
  final counts = <String, int>{};
  for (final path in _communityFiles()) {
    final n = _literal.allMatches(_code(path)).length;
    if (n > 0) counts[path] = n;
  }
  return counts;
}

void main() {
  test('선언 목록과 이름표가 맞는다', () {
    expect(_byName.values.toSet(), activityTypes.toSet());
    expect(activityTypes.toSet().length, activityTypes.length,
        reason: '같은 값을 두 이름으로 적었다');
  });

  // '게시한 투표'는 메뉴 줄이 없다. '작성한 글'을 열고 투표를 고르면 화면이 쓴다.
  test('메뉴가 넘기는 종류는 모두 선언된 것이고, 게시한 투표만 메뉴에 없다', () {
    expect(_menuActivityTypes(),
        activityTypes.toSet().difference({writtenPostedActivity}));
  });

  test('활동 저장소가 종류마다 갈래를 둔다', () {
    // 메뉴에 있는데 저장소에 갈래가 없으면 그 줄을 누를 때 목록이 빈다.
    final repository = _code(_repositoryFile);
    for (final name in _byName.keys) {
      expect(repository, contains('activityType == $name'), reason: name);
    }
  });

  // 반복 170에서 메뉴·저장소, 171에서 화면 쪽 둘(빈 목록 글귀·활동 화면)을
  // 옮겼다. 54자리 → 0.
  test('커뮤니티 코드는 값을 손으로 적지 않는다', () {
    expect(_handWritten(), isEmpty);
  });

  // 이름이 없으면 빈 화면이 '아직 활동이 없어요.'로 떨어진다 - 깨지지 않으니
  // 조용하다.
  test('게시판과 종류마다 부르는 이름이 있다', () {
    for (final board in [boardPostType, questionPostType, votePostType]) {
      for (final type in activityTypes) {
        // '게시한 투표'는 투표에만 있다.
        if (type == writtenPostedActivity && board != votePostType) continue;
        expect(communityActivityTitle(board, type), isNotNull,
            reason: '$board/$type');
      }
    }
  });

  // 이 검사의 꼴이 살아 있는지(반복 154·155의 교훈).
  test('위 검사가 손으로 적은 값을 실제로 찾는다', () {
    expect(_literal.allMatches("x == 'liked_comment'").single.group(1),
        'liked_comment');
    expect(_literal.allMatches("x == 'written_posted'").single.group(1),
        'written_posted');
    expect(_literal.hasMatch('likedActivity'), isFalse);
    // 훑는 범위가 실제로 화면 쪽 둘과 저장소를 담는다.
    final files = _communityFiles();
    expect(files, contains(_menuFile));
    expect(files, contains(_repositoryFile));
    expect(
        files,
        contains(
            'lib/features/community/activity/presentation/activity_screen.dart'));
    expect(files, isNot(contains(_declarationFile)));
    expect(_code(_repositoryFile), contains('activityType =='));
  });
}
