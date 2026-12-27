// 테마가 꾸민 부품의 글자도 앱 글꼴로 나오는지 본다.
//
// 테마에서 글자 모양을 통째로 주면(예: `ListTileThemeData.titleTextStyle`) 글꼴
// 이름이 빠진 만큼 폰 기본 글꼴로 나온다. 보관함 검색 결과 줄만 글씨가 달라
// 보였다(손님 눈 목록 17 '베', 12-25 에뮬레이터).

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';

const _appFont = 'IBMPlexSansKR';

void main() {
  /// 화면에 그려진 그 글자의 글꼴.
  String? fontOf(WidgetTester tester, String text) => tester
      .renderObject<RenderParagraph>(find.text(text))
      .text
      .style
      ?.fontFamily;

  for (final (name, theme) in [
    ('밝은', AppTheme.light),
    ('어두운', AppTheme.dark),
  ]) {
    testWidgets('$name 테마: 목록 줄·단추·칩의 글자가 앱 글꼴이다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: ListView(children: [
            const ListTile(
                title: Text('제목'), subtitle: Text('설명'), trailing: Text('끝')),
            SwitchListTile(
                value: true, onChanged: (_) {}, title: const Text('스위치')),
            FilledButton(onPressed: () {}, child: const Text('채운')),
            ElevatedButton(onPressed: () {}, child: const Text('뜬')),
            OutlinedButton(onPressed: () {}, child: const Text('테두리')),
            TextButton(onPressed: () {}, child: const Text('글자')),
            ChoiceChip(
                label: const Text('칩'), selected: true, onSelected: (_) {}),
            const TextField(
                decoration: InputDecoration(
                    labelText: '이름표', helperText: '도움', errorText: null)),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      final fonts = {
        for (final text in [
          '제목', '설명', '끝', '스위치', '채운', '뜬', '테두리', '글자', '칩', '이름표', '도움', //
        ])
          text: fontOf(tester, text),
      };
      expect(fonts, {for (final key in fonts.keys) key: _appFont});
    });
  }

  // 고른 칩의 바탕은 옅은 주 색인데 체크가 흰색이라 안 보였다(보관함 검색의 '전체',
  // 12-25 에뮬레이터).
  for (final (name, theme) in [
    ('밝은', AppTheme.light),
    ('어두운', AppTheme.dark),
  ]) {
    test('$name 테마: 고른 칩의 체크가 바탕과 갈린다', () {
      final chip = theme.chipTheme;
      final back =
          Color.alphaBlend(chip.selectedColor!, theme.colorScheme.surface);
      final a = back.computeLuminance();
      final b = chip.checkmarkColor!.computeLuminance();
      final contrast =
          (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
      expect(contrast, greaterThan(3));
    });
  }
}
