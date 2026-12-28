/// 메뉴 줄의 **색 열쇠** 둘(정리 잡 반복 149).
///
/// 메뉴를 만드는 쪽(`community_menu_section_factory.dart`)이 적고, 메뉴 줄
/// (`community_menu_tile.dart`)이 이 열쇠로 배경·아이콘 색을 고른다. 글자가
/// 어긋나면 **기본 회색**으로 떨어진다 - 터지지 않고 조용히 색만 빠진다.
///
/// 전에는 게시판·질문·투표마다 색이 달랐다. 세 묶음을 하나로 합쳐 색도 하나다
/// (12-28).
const String menuColorActivity = 'activity';

/// 설정류 줄(알림 설정·차단한 사용자). 메뉴 줄이 **기본 색**을 쓴다.
const String menuColorSettings = 'settings';

/// 메뉴가 쓰는 열쇠 전부. 여기 없는 열쇠가 쓰이면 오타다.
const Set<String> menuColorKeys = {menuColorActivity, menuColorSettings};

class CommunityMenuSectionEntry {
  const CommunityMenuSectionEntry({
    required this.title,
    required this.items,
  });

  final String title;
  final List<CommunityMenuEntry> items;
}

class CommunityMenuEntry {
  const CommunityMenuEntry({
    required this.title,
    required this.iconKey,
    required this.colorKey,
    this.boardType,
    this.activityType,
    this.routePath,
  });

  final String title;
  final String iconKey;
  final String colorKey;
  final String? boardType;
  final String? activityType;
  final String? routePath;
}
