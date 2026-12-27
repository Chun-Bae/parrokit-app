// 한자가 배우는 언어의 모양으로 그려지는지 본다.
//
// 直·海·今 같은 한자는 글자 번호가 하나인데 모양은 나라마다 다르다. 앱 언어가
// 한국어라 일본어·중국어 문장도 한국 한자 모양으로 나왔고, 아이폰은 한 문장
// 안에서 글자 크기까지 들쭉날쭉했다(손님 눈 목록 41 '하3', 12-27).

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/han_shape.dart';

void main() {
  TextStyle styleOf(WidgetTester tester, String text) => tester
      .renderObject<RenderParagraph>(find.descendant(
          of: find.text(text),
          matching: find.byType(RichText),
          matchRoot: true))
      .text
      .style!;

  for (final brightness in Brightness.values) {
    testWidgets('$brightness: 화면·창·메뉴의 글자가 모두 일본 한자 모양이다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('ko'),
        theme: AppTheme.learning(brightness, 'ja'),
        home: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(title: const Text('위')),
            body: ListView(children: [
              const Text('그냥'),
              Text('역할', style: context.texts.titleLarge),
              Text('상수',
                  style:
                      AppTextScale.headlineSmall.copyWith(color: Colors.red)),
              const ListTile(
                  title: Text('제목'), subtitle: Text('설명'), trailing: Text('끝')),
              FilledButton(onPressed: () {}, child: const Text('채운')),
              TextButton(
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const AlertDialog(
                          title: Text('창 제목'), content: Text('창 본문'))),
                  child: const Text('창 열기')),
              TextButton(
                  onPressed: () => ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('알림줄'))),
                  child: const Text('알림줄 열기')),
              ChoiceChip(
                  label: const Text('칩'), selected: true, onSelected: (_) {}),
              PopupMenuButton<int>(
                  icon: const Icon(Icons.more_horiz),
                  itemBuilder: (_) =>
                      const [PopupMenuItem(value: 1, child: Text('메뉴 줄'))]),
              TextField(controller: TextEditingController(text: '적은 글')),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final seen = <String, TextStyle>{
        for (final text in [
          '위', '그냥', '역할', '상수', '제목', '설명', '끝', '채운', '칩', //
        ])
          text: styleOf(tester, text),
        '적은 글': tester.widget<EditableText>(find.byType(EditableText)).style,
      };
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      seen['메뉴 줄'] = styleOf(tester, '메뉴 줄');
      await tester.tap(find.text('메뉴 줄'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림줄 열기'));
      await tester.pumpAndSettle();
      seen['알림줄'] = styleOf(tester, '알림줄');
      await tester.tap(find.text('창 열기'));
      await tester.pumpAndSettle();
      seen['창 제목'] = styleOf(tester, '창 제목');
      seen['창 본문'] = styleOf(tester, '창 본문');

      final han = hanShapeStyle('ja')!;
      expect({
        for (final MapEntry(:key, :value) in seen.entries)
          key: (value.locale, value.fontFamily, value.fontFamilyFallback?.last)
      }, {
        for (final key in seen.keys)
          key: (han.locale, 'IBMPlexSansKR', 'Hiragino Sans')
      });
      expect(seen['상수']!.color, Colors.red);
    });
  }

  test('영어를 배우면 테마가 그대로다', () {
    expect(hanShapeStyle('en'), isNull);
    expect(AppTheme.learning(Brightness.light, 'en'), same(AppTheme.light));
    expect(AppTheme.learning(Brightness.dark, 'en'), same(AppTheme.dark));
  });

  test('이모지 글꼴이 한자 글꼴보다 앞이고, 앱 글꼴이 맨 앞이다', () {
    for (final code in ['ja', 'zh']) {
      final han = hanShapeStyle(code)!;
      expect(han.fontFamily, 'IBMPlexSansKR');
      expect(han.fontFamilyFallback!.first, 'Apple Color Emoji');
    }
  });

  test('한자를 쓰는 언어는 모두 모양이 정해져 있다', () {
    for (final one in availableLearningLanguages) {
      if (one.code == 'en') continue;
      expect(hanShapeStyle(one.code)?.locale?.languageCode, one.code);
    }
  });
}
