// 커뮤니티 메뉴 줄의 아이콘 바탕색(정리 잡 반복 668).
//
// 다크에서만, 그리고 색 열쇠(활동)일 때만 아이콘 색을 옅게 깐다
// (`brightness == dark && colorKey == menuColorActivity`). 바탕색을
// 보는 테스트가 없어서 `||`로 바꿔도 통과했다 - 그러면 라이트에서도 파스텔
// 바탕 대신 옅은 아이콘 색이 깔리고, 다크의 설정 줄도 회색 대신 그렇게 된다.
//
// 실행: flutter test test/features/community/menu/menu_tile_background_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/community/menu/domain/entities/community_menu_entry.dart';
import 'package:parrokit/features/community/menu/presentation/widgets/community_menu_tile.dart';

void main() {
  Future<Color?> backgroundOf(
      WidgetTester tester, ThemeData theme, String colorKey) async {
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: Scaffold(
        body: CommunityMenuTile(
          item: CommunityMenuEntry(
              title: '줄', iconKey: 'article', colorKey: colorKey),
        ),
      ),
    ));
    final box = tester.widget<Container>(find
        .descendant(of: find.byType(ListTile), matching: find.byType(Container))
        .first);
    return (box.decoration as BoxDecoration?)?.color;
  }

  testWidgets('라이트에서는 색 열쇠도 파스텔 바탕이다', (tester) async {
    expect(await backgroundOf(tester, AppTheme.light, menuColorActivity),
        AppColors.communityBoardAccentSoft);
  });

  testWidgets('다크에서도 설정 줄은 옅은 아이콘 색을 깔지 않는다', (tester) async {
    final settings =
        await backgroundOf(tester, AppTheme.dark, menuColorSettings);
    final board = await backgroundOf(tester, AppTheme.dark, menuColorActivity);
    expect(board, isNot(AppColors.communityBoardAccentSoft),
        reason: '다크의 색 열쇠는 옅은 아이콘 색');
    expect(settings!.a, 1.0, reason: '설정 줄은 불투명한 기본 바탕');
  });
}
