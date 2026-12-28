// 음성 만들기의 언어 고르기 창(정리 잡 반복 383).
//
// 언어를 바꾸면 그 언어의 목소리 목록을 서버에서 다시 읽는다. 다른 고르기
// 창과 달리 검색 칸이 있고, **같은 언어를 다시 누르면 아무 일도 하지 않는다**
// (목소리를 다시 읽으면 골라 둔 목소리가 풀린다). 화면 테스트가 없었다.
//
// 실행: flutter test test/features/content_studio/tts_language_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_language_selection_sheet.dart';

class _Tts extends ChangeNotifier implements TtsProvider {
  @override
  String language = 'ko-KR';

  /// 화면이 시킨 일(순서대로).
  final calls = <String>[];

  @override
  void updateLanguage(String newLanguage) {
    calls.add('language:$newLanguage');
    language = newLanguage;
    notifyListeners();
  }

  @override
  Future<void> fetchAvailableVoices() async {
    // 바뀐 언어로 읽는지 보려고 그때의 언어를 함께 적는다.
    calls.add('voices:$language');
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  const screen = Size(440, 1200);
  const title = '언어 고르기';

  TtsLanguage lang(String code) =>
      supportedTtsLanguages.firstWhere((l) => l.ttsCode == code);
  final korean = lang('ko-KR');
  final english = lang('en-US');
  final japanese = lang('ja-JP');

  Future<_Tts> open(WidgetTester tester, {String? chosen}) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = _Tts();
    if (chosen != null) provider.language = chosen;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => TtsLanguageSelectionSheet(provider: provider),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    return provider;
  }

  /// 목록에 뜬 언어 이름(위에서부터).
  List<String> shown(WidgetTester tester) => [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
          (tile.title! as Text).data!,
      ];

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, TtsLanguage language) async {
    await tester.tap(find.text(language.displayName));
    await tester.pumpAndSettle();
  }

  // 시트는 화면 아래 끝까지 깔린다. 아래 시스템 줄(세 단추 48dp)을 비우지
  // 않아 목록 끝 언어가 그 밑에 깔렸다(안드로이드 점검 173).
  testWidgets('목록을 끝까지 내려도 마지막 언어가 아래 시스템 줄 위에 있다', (tester) async {
    const short = Size(440, 520);
    const navBar = 48.0;
    tester.view.physicalSize = short;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: navBar);
    tester.view.viewPadding = const FakeViewPadding(bottom: navBar);
    addTearDown(tester.view.reset);
    final provider = _Tts();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => TtsLanguageSelectionSheet(provider: provider),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    final last = supportedTtsLanguages.last.displayName;
    final row =
        find.ancestor(of: find.text(last), matching: find.byType(ListTile));
    expect(
        tester.getRect(row).bottom, lessThanOrEqualTo(short.height - navBar));
  });

  testWidgets('제목·검색 칸과 언어가 다 보이고, 화면의 80%까지 찬다', (tester) async {
    await open(tester);

    expect(find.text(title), findsOneWidget);
    expect(find.text('언어 검색...'), findsOneWidget);
    expect(
        shown(tester), [for (final l in supportedTtsLanguages) l.displayName]);
    expect(tester.getSize(find.byType(TtsLanguageSelectionSheet)).height,
        screen.height * 0.8);
  });

  testWidgets('지금 언어에만 체크가 붙고 굵게, 테마의 주 색으로 보인다', (tester) async {
    await open(tester, chosen: japanese.ttsCode);

    final primary =
        Theme.of(tester.element(find.text(title))).colorScheme.primary;
    expect(
        find.descendant(
            of: find.widgetWithText(ListTile, japanese.displayName),
            matching: find.byIcon(Icons.check_circle_rounded)),
        findsOneWidget);
    final check = tester.widget<Icon>(find.byIcon(Icons.check_circle_rounded));
    expect(check.color, primary);
    final chosen = tester.widget<Text>(find.text(japanese.displayName)).style!;
    expect(chosen.fontWeight, FontWeight.bold);
    expect(chosen.color, primary);
    final other = tester.widget<Text>(find.text(korean.displayName)).style!;
    expect(other.fontWeight, FontWeight.normal);
    expect(other.color, isNot(primary));
  });

  testWidgets('다른 언어를 누르면 그 언어로 바꾼 뒤 그 언어의 목소리를 읽고 닫힌다', (tester) async {
    final provider = await open(tester);
    await pick(tester, japanese);

    expect(provider.calls, ['language:ja-JP', 'voices:ja-JP']);
    expect(find.text(title), findsNothing);
  });

  testWidgets('지금 언어를 다시 누르면 아무 일도 하지 않고 닫힌다', (tester) async {
    final provider = await open(tester);
    await pick(tester, korean);

    expect(provider.calls, isEmpty);
    expect(find.text(title), findsNothing);
  });

  group('검색', () {
    testWidgets('이름에 든 글자로 거른다', (tester) async {
      await open(tester);
      await search(tester, '일본');

      expect(shown(tester), [japanese.displayName]);
    });

    testWidgets('코드로도, 대소문자를 가리지 않고 거른다', (tester) async {
      await open(tester);
      await search(tester, 'EN-US');

      expect(shown(tester), [english.displayName]);
    });

    testWidgets('맞는 것이 없으면 목록이 비고, 지우면 다시 다 보인다', (tester) async {
      await open(tester);
      await search(tester, '없는 말');
      expect(shown(tester), isEmpty);

      await search(tester, '');
      expect(shown(tester), hasLength(supportedTtsLanguages.length));
    });

    // 다른 검색 칸에는 다 있는데 여기만 지우기 단추가 없었다(12-28).
    testWidgets('적은 것이 있으면 지우기 단추가 뜨고, 누르면 한 번에 지운다', (tester) async {
      await open(tester);
      final clear = find.byKey(const ValueKey('tts-language-search-clear'));
      expect(clear, findsNothing);

      await search(tester, '없는 말');
      expect(shown(tester), isEmpty);
      await tester.tap(clear);
      await tester.pumpAndSettle();

      expect(shown(tester), hasLength(supportedTtsLanguages.length));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      expect(clear, findsNothing);
    });

    testWidgets('거른 뒤 누르면 보이는 그 언어가 골라진다', (tester) async {
      final provider = await open(tester);
      await search(tester, '영어');
      await pick(tester, english);

      expect(provider.calls, ['language:en-US', 'voices:en-US']);
    });

    testWidgets('거른 목록에서도 지금 언어에 체크가 붙는다', (tester) async {
      await open(tester, chosen: english.ttsCode);
      await search(tester, '영어');

      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });
  });
}
