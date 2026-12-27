// 찾는 창 셋과 자판(손님 눈 목록 20 '며', 12-25).
//
// 말하기 스튜디오의 '언어 고르기'는 자판을 피하지 않아 찾은 언어가 그 뒤에
// 깔렸다. 가로로 눕힌 폰에서는 자판을 피하는 '학습 언어'와 '보관함 검색'도
// 제목과 검색 칸만으로 자리가 다 차서 찾은 것이 안 보였다.
//
// 실행: flutter test test/core/shared/widgets/sheet_search_layout_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_language_selection_sheet.dart';

class _Tts extends ChangeNotifier implements TtsProvider {
  @override
  String language = 'en-US';

  @override
  void updateLanguage(String newLanguage) => language = newLanguage;

  @override
  Future<void> fetchAvailableVoices() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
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
      (context) => LearningLanguagePicker(value: '영어', onChanged: (_) {})
          .openPicker(context),
    );
    final field = tester.getRect(find.byType(TextField));
    final row = tester.getRect(find.byType(ListTile).first);
    expect(row.top, greaterThanOrEqualTo(field.bottom));
    expect(row.width, greaterThan(300));
  });

  for (final (name, screen, keyboard) in _screens) {
    final top = screen.height - keyboard;
    group(name, () {
      testWidgets('말하기 스튜디오 언어 고르기', (tester) async {
        final provider = _Tts();
        await _open(
          tester,
          screen,
          (context) => showAppSheet<void>(
              context: context,
              builder: (_) => TtsLanguageSelectionSheet(provider: provider)),
        );
        await _type(tester, keyboard, '독일');
        _aboveKeyboard(tester, find.byType(TextField), top);
        _aboveKeyboard(tester, find.byType(ListTile), top);

        // 끝에 빈칸이 붙어도 찾고, 없으면 없다고 말한다.
        await tester.enterText(find.byType(TextField), '독일 ');
        await tester.pumpAndSettle();
        expect(find.byType(ListTile), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
        _aboveKeyboard(tester, find.text('검색 결과가 없어요.'), top);

        // 다 지우면 마지막 언어까지 밀어서 볼 수 있다.
        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        final last = find.text('독일어 (de-DE)');
        await tester.dragUntilVisible(
            last, find.byType(ListView), const Offset(0, -40));
        await tester.pumpAndSettle();
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(provider.language, 'de-DE');
      });

      testWidgets('학습 언어', (tester) async {
        await _open(
          tester,
          screen,
          (context) => LearningLanguagePicker(value: '영어', onChanged: (_) {})
              .openPicker(context),
        );
        await _type(tester, keyboard, '중국');
        _aboveKeyboard(tester, find.byType(TextField), top);
        _aboveKeyboard(tester, find.byType(ListTile), top);
        await tester.tap(find.byType(ListTile));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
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
