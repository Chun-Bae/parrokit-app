// 내 활동 화면에서 고르는 게시판 이름은 커뮤니티 탭 이름과 같아야 한다(5차).
//
// 전에는 메뉴가 게시판마다 묶음을 두어 활동이 17줄이었다. 지금은 메뉴에 활동마다
// 한 줄이고 게시판은 연 화면에서 고른다(사용자 요청 12-28).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/activity/presentation/activity_screen.dart';
import 'package:parrokit/features/community/menu/data/factories/community_menu_section_factory.dart';

void main() {
  test('게시판 이름이 탭 이름과 같다', () {
    expect(activityBoardNames.values, ['게시판', '질문', '투표']);
    final shell = File(
      'lib/features/community/shell/presentation/community_shell_screen.dart',
    ).readAsStringSync();
    for (final name in activityBoardNames.values) {
      expect(shell.contains("Tab(text: '$name')"), isTrue, reason: name);
    }
  });

  test("'나의 활동'은 여섯 줄이고, 이름이 겹치지 않는다", () {
    final activity = const CommunityMenuSectionFactory()
        .build()
        .firstWhere((s) => s.title == '나의 활동');
    expect([for (final item in activity.items) item.title],
        ['작성한 글', '작성한 댓글', '공감한 글', '좋아요한 댓글', '스크랩', '참여한 투표']);
  });

  test('메뉴 줄 이름에 문어체 "및"을 쓰지 않는다', () {
    for (final section in const CommunityMenuSectionFactory().build()) {
      for (final item in section.items) {
        expect(item.title.contains(' 및 '), isFalse, reason: item.title);
      }
    }
  });
}
