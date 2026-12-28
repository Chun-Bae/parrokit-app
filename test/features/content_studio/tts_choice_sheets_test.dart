// 음성 만들기의 '고르기' 창 셋: Gemini 모델·ElevenLabs 모델·Gemini 목소리
// (정리 잡 반복 381).
//
// 셋이 제목·목록·색만 다른 같은 아흔 줄이었다. 모델에 따라 **패롯이 다르게
// 든다** — 누른 것과 다른 모델이 골라지거나, 고른 것과 다른 줄에 체크가
// 붙으면 보여 준 값과 실제로 드는 값이 달라진다. 한 창만 고치면 나머지가
// 조용히 어긋나서 `StudioChoiceSheet` 하나로 모았다.
//
// 실행: flutter test test/features/content_studio/tts_choice_sheets_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_gemini_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_elevenlabs_model_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_gemini_model_selection_sheet.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_gemini_voice_selection_sheet.dart';

class _Tts extends ChangeNotifier implements TtsProvider {
  @override
  String? modelId;
  @override
  String voiceId = '';

  /// 화면이 시킨 일.
  final calls = <String>[];

  @override
  void updateModelId(String? newModelId) {
    calls.add('model:$newModelId');
    modelId = newModelId;
    notifyListeners();
  }

  @override
  void updateVoiceId(String newVoiceId) {
    calls.add('voice:$newVoiceId');
    voiceId = newVoiceId;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

typedef _Item = ({String id, String name, String description});

class _Sheet {
  const _Sheet({
    required this.what,
    required this.title,
    required this.build,
    required this.items,
    required this.accent,
    required this.call,
    required this.select,
    required this.whenUnset,
  });

  final String what;
  final String title;
  final Widget Function(TtsProvider provider) build;
  final List<_Item> items;
  final Color Function(BuildContext context) accent;

  /// 그 줄을 눌렀을 때 Provider에 시키는 일.
  final String Function(String id) call;

  /// 그 줄을 이미 고른 상태로 만든다.
  final void Function(_Tts provider, String id) select;

  /// 아무것도 안 골랐을 때 체크가 붙는 줄.
  final String whenUnset;
}

final _sheets = <_Sheet>[
  _Sheet(
    what: 'Gemini 모델',
    title: '모델 고르기',
    build: (p) => TtsGeminiModelSelectionSheet(provider: p),
    items: [
      for (final m in geminiModels)
        (id: m.id, name: m.name, description: m.description)
    ],
    accent: (_) => StudioColors.geminiPurple,
    call: (id) => 'model:$id',
    select: (p, id) => p.modelId = id,
    whenUnset: defaultGeminiTtsModelId,
  ),
  _Sheet(
    what: 'ElevenLabs 모델',
    title: '모델 고르기',
    build: (p) => TtsElevenLabsModelSelectionSheet(provider: p),
    items: [
      for (final m in elevenLabsModels)
        (id: m.id, name: m.name, description: m.description)
    ],
    accent: (context) => context.tokens.secondary,
    call: (id) => 'model:$id',
    select: (p, id) => p.modelId = id,
    whenUnset: defaultElevenLabsModelId,
  ),
  _Sheet(
    what: 'Gemini 목소리',
    title: '목소리 고르기',
    build: (p) => TtsGeminiVoiceSelectionSheet(provider: p),
    items: [
      for (final v in geminiVoices)
        (id: v.id, name: v.name, description: v.description)
    ],
    accent: (_) => StudioColors.geminiPurple,
    call: (id) => 'voice:$id',
    select: (p, id) => p.voiceId = id,
    // 목소리는 비어 있으면 첫 줄을 고른 것으로 본다.
    whenUnset: geminiVoices.first.id,
  ),
];

void main() {
  const screen = Size(440, 1000);

  Future<_Tts> open(WidgetTester tester, _Sheet sheet,
      {void Function(_Tts provider)? before}) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = _Tts();
    before?.call(provider);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => sheet.build(provider),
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

  /// 체크가 붙은 줄의 이름들.
  List<String> checked(WidgetTester tester, _Sheet sheet) => [
        for (final item in sheet.items)
          if (find
              .descendant(
                  of: find.widgetWithText(ListTile, item.name),
                  matching: find.byIcon(Icons.check_circle_rounded))
              .evaluate()
              .isNotEmpty)
            item.name,
      ];

  String nameOf(_Sheet sheet, String id) =>
      sheet.items.firstWhere((i) => i.id == id).name;

  for (final sheet in _sheets) {
    group(sheet.what, () {
      // 목록이 길면 아래 줄은 화면 밖이라 아직 안 그려진다. 보이는 줄로 본다.
      final first = sheet.items.first;
      final second = sheet.items[1];

      testWidgets('제목과 줄마다 이름·설명이 보이고, 창은 줄 수만큼만 크다', (tester) async {
        await open(tester, sheet);

        expect(find.text(sheet.title), findsOneWidget);
        for (final item in [first, second]) {
          expect(find.widgetWithText(ListTile, item.name), findsOneWidget);
          expect(find.text(item.description), findsWidgets);
        }
        final rows = [
          for (final item in sheet.items)
            tester.getSize(find.widgetWithText(ListTile, item.name)).height,
        ].reduce((a, b) => a + b);
        final height =
            tester.getSize(find.byType(sheet.build(_Tts()).runtimeType)).height;
        expect(height, greaterThan(rows));
        expect(height, lessThan(rows + 160));
      });

      testWidgets('고른 줄에만 체크가 붙고 굵게, 제 색으로 보인다', (tester) async {
        await open(tester, sheet, before: (p) => sheet.select(p, second.id));

        expect(checked(tester, sheet), [second.name]);
        final accent = sheet.accent(tester.element(find.text(sheet.title)));
        expect(
            tester.widget<Icon>(find.byIcon(Icons.check_circle_rounded)).color,
            accent);
        final chosen = tester.widget<Text>(find.text(second.name)).style!;
        expect(chosen.fontWeight, FontWeight.bold);
        expect(chosen.color, accent);
        final other = tester.widget<Text>(find.text(first.name)).style!;
        expect(other.fontWeight, FontWeight.normal);
        expect(other.color, isNot(accent));
      });

      testWidgets('아무것도 안 골랐으면 기본 줄에 체크가 붙는다', (tester) async {
        await open(tester, sheet);

        expect(checked(tester, sheet), [nameOf(sheet, sheet.whenUnset)]);
      });

      testWidgets('줄을 누르면 그 줄의 것으로 바꾸고 닫힌다', (tester) async {
        final provider = await open(tester, sheet);
        await tester.tap(find.text(second.name));
        await tester.pumpAndSettle();

        expect(provider.calls, [sheet.call(second.id)]);
        expect(find.text(sheet.title), findsNothing);
      });
    });
  }

  testWidgets('목록이 길어도 끝까지 내려 고를 수 있다', (tester) async {
    final sheet = _sheets.last;
    final provider = await open(tester, sheet);
    final last = sheet.items.last;

    await tester.scrollUntilVisible(find.text(last.name), 300,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(last.name));
    await tester.pumpAndSettle();

    expect(provider.calls, [sheet.call(last.id)]);
  });

  // 셋이 저마다 창을 그리면 한 창만 고쳤을 때 나머지가 조용히 어긋난다.
  test('고르기 창의 틀은 한 곳에서 그린다', () {
    final handWritten = <String>[];
    var users = 0;
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final code = entity
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      if (code.contains('StudioChoiceSheet<') ||
          code.contains('StudioChoiceSheet(')) {
        users++;
      }
      // 체크 달린 줄을 눌러 고르고 닫는 창을 손으로 그린 곳.
      if (code.contains('Icons.check_circle_rounded') &&
          code.contains('ListView.builder') &&
          code.contains('Navigator.pop(context)')) {
        handWritten.add(entity.path.split('/').last);
      }
    }
    // 음성 쪽 셋과 영상 모델 창(반복 382, `video_model_sheet_test`).
    expect(users, greaterThanOrEqualTo(5), reason: '공용 창과 그것을 쓰는 넷');
    expect(handWritten..sort(), [
      // 공용 창.
      'studio_choice_sheet.dart',
      // 아직 손으로 그리는 것(꼴이 조금씩 다르다 — 다음 조각).
      'tts_elevenlabs_voice_selection_sheet.dart',
      'tts_language_selection_sheet.dart',
    ]);
  });
}
