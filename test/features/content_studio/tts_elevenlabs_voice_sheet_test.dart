// ElevenLabs 목소리 고르기 창(정리 잡 반복 384).
//
// 목소리 목록을 서버에서 읽어 와 억양으로 거르고 고른다
// (`tts_elevenlabs_voice_selection_sheet` 346줄, 화면 테스트 없음).
// 틀리면: 누른 것과 다른 목소리로 음성을 만든다(패롯이 든다), 못 읽었을 때
// 창을 닫았다 열어야만 다시 읽는다.
//
// 목록은 하나뿐인 `TtsVoiceCache`가 앱이 켜져 있는 동안 들고 있다. 그래서
// **못 읽는 길을 맨 먼저** 본 뒤 가짜 서버로 채우고, 나머지는 채운 것으로 본다.
//
// 실행: flutter test test/features/content_studio/tts_elevenlabs_voice_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:parrokit/features/content-studio/tts/data/data_sources/tts_remote_data_source.dart';
import 'package:parrokit/features/content-studio/tts/data/repositories/tts_voice_cache.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_error_text.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_elevenlabs_voice_selection_sheet.dart';

const _voiceJson = <Map<String, dynamic>>[
  {
    'voice_id': 'rachel',
    'name': 'Rachel',
    'category': 'premade',
    'labels': {
      'accent': 'american',
      'gender': 'female',
      'age': 'young',
      'description': 'calm',
      'use_case': 'narration',
    },
  },
  {
    'voice_id': 'george',
    'name': 'George',
    'category': 'premade',
    'previewUrl': 'https://example.com/george.mp3',
    'labels': {'accent': 'british', 'gender': 'male'},
  },
  {
    'voice_id': 'kenji',
    'name': 'Kenji',
    'category': 'premade',
    'labels': {'language': 'ja'},
  },
  {
    'voice_id': 'aria',
    'name': 'Aria',
    'category': 'premade',
    'labels': {'accent': 'american'},
  },
  // 억양 이름순으로는 맨 앞('독일식')인데 목록에서는 뒤에 있다.
  {
    'voice_id': 'hans',
    'name': 'Hans',
    'category': 'premade',
    'labels': {'language': 'de'},
  },
  {'voice_id': 'plain', 'name': 'Plain', 'category': 'cloned'},
];

class _Remote extends TtsRemoteDataSource {
  @override
  Future<List<Map<String, dynamic>>> listElevenLabsVoices() async => _voiceJson;
}

class _Tts extends ChangeNotifier implements TtsProvider {
  @override
  String voiceId = '';

  /// 화면이 고르라고 시킨 목소리.
  final picked = <String>[];

  @override
  void updateVoiceId(String newVoiceId) {
    picked.add(newVoiceId);
    voiceId = newVoiceId;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  const title = 'ElevenLabs 목소리 고르기';
  final voices = [for (final j in _voiceJson) TtsElevenLabsVoice.fromJson(j)];
  TtsElevenLabsVoice voice(String id) => voices.firstWhere((v) => v.id == id);
  String tag(TtsElevenLabsVoice v) => v.originFlag != null
      ? '${v.originFlag} ${v.originLabel} 억양'
      : '${v.originLabel} 억양';

  Future<void> seed(WidgetTester tester) => tester
      .runAsync(() => TtsVoiceCache().fetchElevenLabsVoicesIfNeeded(_Remote()));

  Future<_Tts> open(WidgetTester tester,
      {String chosen = '', bool seeded = true}) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (seeded) await seed(tester);
    final provider = _Tts()..voiceId = chosen;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) =>
                  TtsElevenLabsVoiceSelectionSheet(provider: provider),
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

  /// 목록에 뜬 목소리 이름(위에서부터).
  List<String> shown(WidgetTester tester) => [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
          (tile.title! as Text).data!,
      ];

  /// 체크가 붙은 줄의 이름들.
  List<String> checked(WidgetTester tester) => [
        for (final name in shown(tester))
          if (find
              .descendant(
                  of: find.widgetWithText(ListTile, name),
                  matching: find.byIcon(Icons.check_circle_rounded))
              .evaluate()
              .isNotEmpty)
            name,
      ];

  /// 억양 거르개에서 [label] 줄을 고른다.
  Future<void> filterBy(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButton<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  // 맨 먼저 돈다: 아직 아무것도 들고 있지 않을 때.
  //
  // 전에는 '다시 시도'가 setState에 Future를 돌려줘 디버그에서 예외를 내고
  // 다시 그리지 않았다(반복 384에서 찾음, 2026-12-03 고침).
  testWidgets('못 읽으면 알리고, 다시 시도를 누르면 그 자리에서 다시 읽는다', (tester) async {
    expect(TtsVoiceCache().elevenLabsVoices, isNull,
        reason: '이 테스트가 이 파일에서 맨 먼저 돌아야 한다');
    // 테스트에는 Firebase가 없어 서버를 부르는 데서 넘어진다.
    await open(tester, seeded: false);

    expect(find.text(title), findsOneWidget);
    expect(find.text(voiceListLoadFailedMessage), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
    final retry = find.byKey(const ValueKey('retry-elevenlabs-voices'));
    expect(find.descendant(of: retry, matching: find.text('다시 시도')),
        findsOneWidget);
    // 넘어진 것을 들고 있지 않는다.
    expect(TtsVoiceCache().elevenLabsVoices, isNull);

    // 이제 읽을 수 있게 됐다. 창을 닫지 않고 누르기만 하면 목록이 뜬다.
    await seed(tester);
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(voiceListLoadFailedMessage), findsNothing);
    expect(
        shown(tester), ['Rachel', 'George', 'Kenji', 'Aria', 'Hans', 'Plain']);
  });

  testWidgets('제목·안내와 목소리마다 이름·설명·억양이 보인다', (tester) async {
    await open(tester);

    expect(find.text(title), findsOneWidget);
    expect(find.textContaining('억양이 표시된 목소리는 다른 언어로 생성해도'), findsOneWidget);
    expect(shown(tester), [for (final v in voices) v.name]);

    final rachel = voice('rachel');
    final rachelTile = find.widgetWithText(ListTile, 'Rachel');
    expect(
        find.descendant(
            of: rachelTile, matching: find.text(rachel.friendlyDescription)),
        findsOneWidget);
    expect(find.descendant(of: rachelTile, matching: find.text(tag(rachel))),
        findsOneWidget);
    // 언어만 아는 목소리는 그 언어로 적는다.
    expect(
        find.descendant(
            of: find.widgetWithText(ListTile, 'Kenji'),
            matching: find.text(tag(voice('kenji')))),
        findsOneWidget);
    // 아무 표시도 없는 목소리에는 억양 줄이 없다.
    expect(voice('plain').originLabel, isNull);
    expect(
        find.descendant(
            of: find.widgetWithText(ListTile, 'Plain'),
            matching: find.textContaining('억양')),
        findsNothing);
  });

  testWidgets('고른 목소리에만 체크가 붙고 굵게, 보라색으로 보인다', (tester) async {
    await open(tester, chosen: 'kenji');

    expect(checked(tester), ['Kenji']);
    expect(tester.widget<Icon>(find.byIcon(Icons.check_circle_rounded)).color,
        StudioColors.geminiPurple);
    final chosen = tester.widget<Text>(find.text('Kenji')).style!;
    expect(chosen.fontWeight, FontWeight.bold);
    expect(chosen.color, StudioColors.geminiPurple);
    expect(tester.widget<Text>(find.text('Rachel')).style!.fontWeight,
        FontWeight.normal);
  });

  testWidgets('아직 안 골랐으면 첫 줄에 체크가 붙는다', (tester) async {
    await open(tester);

    expect(checked(tester), ['Rachel']);
  });

  // 패롯이 가장 많이 드는 엔진인데 고르기 전에 들어 볼 길이 없었다(12-26).
  testWidgets('샘플이 있는 목소리에만 듣기 단추가 있다', (tester) async {
    await open(tester);
    final george =
        find.ancestor(of: find.text('George'), matching: find.byType(ListTile));
    expect(find.descendant(of: george, matching: find.byTooltip('목소리 미리 듣기')),
        findsOneWidget);
    expect(find.byTooltip('목소리 미리 듣기'), findsOneWidget);
  });

  test('이름은 설명을 뗀 앞부분이다', () {
    const voice = TtsElevenLabsVoice(
        id: 'r', name: 'Roger - Laid-Back, Casual', category: 'premade');
    expect(voice.shortName, 'Roger');
    expect(voices.first.shortName, 'Rachel');
  });

  testWidgets('목소리를 누르면 그 목소리로 바꾸고 닫힌다', (tester) async {
    final provider = await open(tester);
    await tester.tap(find.text('George'));
    await tester.pumpAndSettle();

    expect(provider.picked, ['george']);
    expect(find.text(title), findsNothing);
  });

  group('억양으로 거르기', () {
    testWidgets('거르개에는 전체보기와 목소리에 있는 억양만, 이름순으로 나온다', (tester) async {
      await open(tester);
      await tester.tap(find.byType(DropdownButton<String?>));
      await tester.pumpAndSettle();

      final labels = {
        for (final v in voices)
          if (v.originLabel != null) v.originLabel!: tag(v),
      };
      final sorted = labels.keys.toList()..sort();
      expect(sorted, hasLength(4));
      expect(sorted.first, voice('hans').originLabel,
          reason: '목록 순서와 이름순이 달라야 이름순인지 알 수 있다');
      final items = tester
          .widgetList<DropdownMenuItem<String?>>(
              find.byType(DropdownMenuItem<String?>))
          .map((item) => (item.child as Text).data)
          .toList();
      // 닫힌 단추가 지금 값도 한 번 그린다. 펼친 목록은 그 뒤다.
      expect(items.sublist(items.length - 5),
          ['전체보기', for (final label in sorted) labels[label]]);
    });

    testWidgets('억양을 고르면 그 억양의 목소리만 보이고, 전체보기로 돌아온다', (tester) async {
      await open(tester, chosen: 'aria');
      await filterBy(tester, tag(voice('rachel')));

      expect(shown(tester), ['Rachel', 'Aria']);
      expect(checked(tester), ['Aria']);

      await filterBy(tester, '전체보기');
      expect(shown(tester), hasLength(6));
    });

    testWidgets('거른 뒤 누르면 보이는 그 목소리가 골라진다', (tester) async {
      final provider = await open(tester);
      await filterBy(tester, tag(voice('kenji')));
      expect(shown(tester), ['Kenji']);

      await tester.tap(find.text('Kenji'));
      await tester.pumpAndSettle();
      expect(provider.picked, ['kenji']);
    });

    // 아직 안 골랐을 때 '첫 줄'은 전체 목록의 첫 목소리다. 전에는 걸러진
    // 목록의 첫 줄이라 거를 때마다 체크가 옮겨 갔다(반복 384, 2026-12-03 고침).
    testWidgets('아직 안 골랐을 때 걸러도 체크는 전체의 첫 목소리에 남는다', (tester) async {
      final provider = await open(tester);
      expect(checked(tester), ['Rachel']);

      await filterBy(tester, tag(voice('george')));
      expect(shown(tester), ['George']);
      expect(checked(tester), isEmpty);

      await filterBy(tester, tag(voice('rachel')));
      expect(checked(tester), ['Rachel']);
      expect(provider.picked, isEmpty);
    });
  });
}
