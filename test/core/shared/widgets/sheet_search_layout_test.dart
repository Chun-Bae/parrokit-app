// 찾는 창과 자판(손님 눈 목록 20 '며', 12-25).
//
// 찾은 것이 자판 뒤에 깔리거나, 가로로 눕힌 폰에서 제목과 검색 칸만으로 자리가
// 다 차서 찾은 것이 안 보였다. 틀([SheetSearchLayout])만 넣은 창과 진짜 '보관함
// 검색'으로 본다.
//
// 실행: flutter test test/core/shared/widgets/sheet_search_layout_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';

const _names = ['한국어', '영어', '일본어', '중국어', '스페인어', '프랑스어', '독일어'];

/// 제목·검색 칸·목록만 있는 창.
class _Sheet extends StatefulWidget {
  const _Sheet({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final name in _names)
        if (name.contains(_query)) name,
    ];
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: SheetSearchLayout(
          head: const Text('고르기'),
          field: TextField(onChanged: (text) => setState(() => _query = text)),
          results: found.isEmpty
              ? const Text('검색 결과가 없어요.')
              : ListView(children: [
                  for (final name in found)
                    ListTile(
                      title: Text(name),
                      onTap: () => widget.onPick(name),
                    ),
                ]),
        ),
      ),
    );
  }
}

const _screens = [
  ('세로', Size(411, 914), 300.0),
  ('가로', Size(914, 411), 210.0),
  // 화면을 나눠 두 앱을 쓰는 폰의 반쪽. 자판이 뜨면 안드로이드가 창을 자판 위로
  // 밀어 올리므로 가려지지 않는다.
  ('반쪽 화면', Size(411, 452), 0.0),
];

Future<void> _open(
    WidgetTester tester, Size screen, void Function(BuildContext) show) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) =>
            TextButton(onPressed: () => show(context), child: const Text('열기')),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

/// 검색 칸을 누르고 자판을 올린 뒤 [query]를 적는다.
Future<void> _type(WidgetTester tester, double keyboard, String query) async {
  await tester.tap(find.byType(TextField));
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  tester.view.padding = const FakeViewPadding(top: 24);
  await tester.pumpAndSettle();
  // 자판이 올라오는 동안 칸이 새로 만들어지면 초점을 잃는다.
  expect(tester.testTextInput.hasAnyClients, isTrue);
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

/// 자판 위에 온전히 보이고 눌린다.
void _aboveKeyboard(WidgetTester tester, Finder finder, double keyboardTop) {
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(24), reason: '$finder');
  expect(rect.bottom, lessThanOrEqualTo(keyboardTop), reason: '$finder');
  expect(finder.hitTestable(), findsOneWidget);
}

void main() {
  // 반쪽 화면은 낮지만 좁아서, 나란히 놓으면 찾은 문장이 170dp에 갇힌다(손님 눈
  // 목록 22 '바2', 12-25 에뮬레이터).
  testWidgets('반쪽 화면에서는 찾은 것을 검색 칸 아래에 넓게 둔다', (tester) async {
    await _open(
      tester,
      const Size(411, 452),
      (context) => showAppSheet<void>(
          context: context, builder: (_) => _Sheet(onPick: (_) {})),
    );
    final field = tester.getRect(find.byType(TextField));
    final row = tester.getRect(find.byType(ListTile).first);
    expect(row.top, greaterThanOrEqualTo(field.bottom));
    expect(row.width, greaterThan(300));
  });

  for (final (name, screen, keyboard) in _screens) {
    final top = screen.height - keyboard;
    group(name, () {
      testWidgets('제목·검색 칸·목록만 있는 창', (tester) async {
        final picked = <String>[];
        await _open(
          tester,
          screen,
          (context) => showAppSheet<void>(
              context: context, builder: (_) => _Sheet(onPick: picked.add)),
        );
        await _type(tester, keyboard, '독일');
        _aboveKeyboard(tester, find.byType(TextField), top);
        _aboveKeyboard(tester, find.byType(ListTile), top);

        // 찾은 것이 없을 때의 말도 자판 위에 있다.
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
        _aboveKeyboard(tester, find.text('검색 결과가 없어요.'), top);

        // 다 지우면 마지막 줄까지 밀어서 볼 수 있다.
        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        final last = find.text('독일어');
        await tester.dragUntilVisible(
            last, find.byType(ListView), const Offset(0, -40));
        await tester.pumpAndSettle();
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(picked, ['독일어']);
      });

      testWidgets('보관함 검색', (tester) async {
        await _open(
          tester,
          screen,
          (context) => showAppSheet<void>(
            context: context,
            builder: (context) => SizedBox(
              height: screen.height * 0.75 +
                  MediaQuery.viewInsetsOf(context).bottom,
              child: LibrarySearchSheet(
                accountId: 'guest',
                head: const Text('보관함 검색'),
                onOpenClip: (_, {segment}) {},
                load: () async => const LibrarySearchData(
                  sentences: [
                    DefaultConversationSentence(
                      id: 's1',
                      text: 'See you tomorrow night',
                      translation: '내일 밤에 봐요',
                      language: '영어',
                      pronunciation: '',
                      topic: '',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await _type(tester, keyboard, 'tomorrow');
        _aboveKeyboard(tester, find.byType(TextField), top);
        _aboveKeyboard(tester, find.text('See you tomorrow night'), top);
      });
    });
  }
}
