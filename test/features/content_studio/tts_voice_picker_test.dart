// 구글 목소리 고르기 창의 '등급 → 성별 → 목소리'(정리 잡 반복 426).
//
// 서버가 준 목소리 목록을 이름(`<언어>-<등급>-<글자>`)으로 갈라, 우리가 파는
// 등급(Standard·WaveNet)만 남기고, 지금 목소리의 등급·성별로 연다. 목록이
// 들어오는 것과 실패·다시 시도는 `tts_voice_load_test`가 보지만, 이 고르는
// 길은 테스트에 안 닿았다(36%). 깨지면 엉뚱한 등급(값이 다른 목소리)을 고르게
// 되거나, 고른 목소리가 아닌 것으로 만든다.
//
// 실행: flutter test test/features/content_studio/tts_voice_picker_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/domain/usecases/generate_tts_usecase.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/voice_sample.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_voice_selection_sheet.dart';

class _User extends Fake implements UserProvider {}

class _Repo implements TtsGenerationRepository {
  _Repo(this.voices);
  final List<Map<String, dynamic>> voices;

  /// 미리 듣기 요청(목소리 id)마다 답을 늦춰 둘 자리(반복 475).
  final previews = <String, Completer<String>>{};

  @override
  Future<String> generateTts({
    required String text,
    required String language,
    TtsProviderType provider = TtsProviderType.google,
    String? voiceId,
    String? modelId,
    double? speakingRate,
    double? pitch,
    ElevenLabsVoiceSettings? elevenLabsSettings,
    bool serverCharge = false,
    void Function(int chargedParrots)? onCharged,
  }) =>
      (previews[voiceId!] = Completer<String>()).future;

  @override
  Future<List<Map<String, dynamic>>> listVoices(String languageCode) async =>
      voices;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _v(String name, String gender) =>
    {'name': name, 'ssmlGender': gender};

final _voices = [
  _v('en-US-Standard-A', 'FEMALE'),
  _v('en-US-Standard-B', 'MALE'),
  _v('en-US-Standard-C', 'FEMALE'),
  _v('en-US-Wavenet-B', 'MALE'),
  _v('en-US-Wavenet-D', 'MALE'),
  _v('en-US-Wavenet-F', 'FEMALE'),
  // 우리가 팔지 않는 등급과 이름 꼴이 아닌 것은 빠진다.
  _v('en-US-Chirp3-HD-A', 'FEMALE'),
  _v('broken', 'MALE'),
];

void main() {
  late _Repo repo;

  Future<TtsProvider> open(WidgetTester tester,
      {List<Map<String, dynamic>>? voices, String? current}) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = TtsProvider(
        userProvider: _User(),
        useCase: GenerateTtsUseCase(repo = _Repo(voices ?? _voices)));
    addTearDown(vm.dispose);
    if (current != null) vm.updateVoiceId(current);
    await tester.runAsync(vm.fetchAvailableVoices);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => TtsVoiceSelectionSheet(provider: vm),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    return vm;
  }

  List<String> voiceRows(WidgetTester tester) => [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
          (tile.title as Text).data!,
      ];

  testWidgets('파는 등급만 차례대로 보이고, 모르는 목소리는 첫 등급·첫 성별로 연다', (tester) async {
    await open(tester, current: 'nobody');
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('WaveNet'), findsOneWidget);
    expect(find.textContaining('HD'), findsNothing);
    expect(tester.getTopLeft(find.text('Standard')).dy,
        lessThan(tester.getTopLeft(find.text('WaveNet')).dy));
    // 성별은 이름 차례(FEMALE이 앞). 목록은 여성 A·C.
    expect(voiceRows(tester), ['여성 A', '여성 C']);
  });

  // 성별 칸이 없는 목소리(정리 잡 반복 860). 다른 테스트는 성별을 늘 적어서,
  // 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다. 빈 성별은 '중립'으로 보이고
  // 이름 차례로 맨 앞이라 처음 열 때 그 칩이 켜진다 - 'x'면 맨 뒤로 밀려
  // 남성 목소리가 먼저 켜진다.
  testWidgets('성별 칸이 없는 목소리는 중립으로 맨 앞에 서고 처음 켜진다', (tester) async {
    await open(tester, current: 'nobody', voices: [
      {'name': 'en-US-Standard-A'},
      _v('en-US-Standard-B', 'MALE'),
    ]);
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    expect([for (final c in chips) (c.label as Text).data], ['중립', '남성']);
    expect(chips.first.selected, isTrue);
    // 지금 동작: 줄 이름은 성별을 아는 것만 앞에 붙여서 그냥 'A'다.
    expect(voiceRows(tester), ['A']);
  });

  testWidgets('지금 목소리가 안 파는 등급이면 그 목소리들을 띄우지 않는다', (tester) async {
    await open(tester, current: 'en-US-Chirp3-HD-A');
    expect(voiceRows(tester), ['여성 A', '여성 C']);
    // 목소리 줄에는 고른 표시가 없다(등급 칸의 표시는 따로다).
    expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .where((t) => t.trailing != null),
        isEmpty);
  });

  testWidgets('지금 목소리의 등급·성별로 열고 그 줄에 표시한다', (tester) async {
    await open(tester, current: 'en-US-Wavenet-D');
    expect(voiceRows(tester), ['남성 B', '남성 D']);
    final checked = find.ancestor(
        of: find.byIcon(Icons.check_circle_rounded),
        matching: find.byType(ListTile));
    expect((tester.widget<ListTile>(checked).title as Text).data, '남성 D');
  });

  testWidgets('등급을 바꾸면 그 등급의 첫 성별로 바뀐다', (tester) async {
    await open(tester, current: 'en-US-Standard-B');
    expect(voiceRows(tester), ['남성 B']);
    await tester.tap(find.text('WaveNet'));
    await tester.pumpAndSettle();
    expect(voiceRows(tester), ['여성 F']);

    await tester.tap(find.widgetWithText(ChoiceChip, '남성'));
    await tester.pumpAndSettle();
    expect(voiceRows(tester), ['남성 B', '남성 D']);
  });

  testWidgets('목소리를 누르면 그 목소리로 바꾸고 창을 닫는다', (tester) async {
    final vm = await open(tester, current: 'en-US-Wavenet-D');
    await tester.tap(find.text('남성 B'));
    await tester.pumpAndSettle();
    expect(vm.voiceId, 'en-US-Wavenet-B');
    expect(find.byType(TtsVoiceSelectionSheet), findsNothing);
  });

  testWidgets('파는 등급의 목소리가 하나도 없으면 그렇게 알린다', (tester) async {
    await open(tester,
        voices: [_v('en-US-Chirp3-HD-A', 'FEMALE'), _v('broken', 'MALE')]);
    expect(find.text('고를 수 있는 목소리가 없어요.'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  // 미리 듣기가 실패하면 시트 안에 적는다(토스트는 시트 뒤에 깔렸다, 5차 391).
  // 기다리는 동안 다른 목소리를 누르면 늦게 온 앞 결과는 버린다(정리 잡 반복 475).
  group('미리 듣기', () {
    Finder previewOf(String label) => find.ancestor(
        of: find.descendant(
            of: find.widgetWithText(ListTile, label),
            matching: find.byTooltip('목소리 미리 듣기')),
        matching: find.byType(IconButton));

    // 기다리는 줄은 빙글이가 돌아 pumpAndSettle이 안 끝난다. 몇 번만 흘린다.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('기다리는 동안 그 줄 단추는 꺼지고, 실패하면 시트 안에 알린다', (tester) async {
      await open(tester, current: 'en-US-Wavenet-D');
      await tester.tap(previewOf('남성 B'));
      await tester.pump();
      expect(repo.previews.keys, ['en-US-Wavenet-B']);
      expect(tester.widget<IconButton>(previewOf('남성 B')).onPressed, isNull);
      expect(tester.widget<IconButton>(previewOf('남성 D')).onPressed, isNotNull);

      repo.previews['en-US-Wavenet-B']!.completeError(StateError('서버'));
      await settle(tester);
      expect(find.text(voicePreviewFailed), findsOneWidget);
      expect(tester.widget<IconButton>(previewOf('남성 B')).onPressed, isNotNull);
    });

    testWidgets('기다리는 동안 다른 목소리를 누르면 늦게 온 앞 결과는 버린다', (tester) async {
      await open(tester, current: 'en-US-Wavenet-D');
      await tester.tap(previewOf('남성 B'));
      await tester.pump();
      await tester.tap(previewOf('남성 D'));
      await tester.pump();

      repo.previews['en-US-Wavenet-B']!.completeError(StateError('늦은 실패'));
      await settle(tester);
      expect(find.text(voicePreviewFailed), findsNothing,
          reason: '앞 목소리의 실패는 이제 상관없다');
      expect(tester.widget<IconButton>(previewOf('남성 D')).onPressed, isNull,
          reason: 'D는 아직 기다린다');

      repo.previews['en-US-Wavenet-D']!.completeError(StateError('실패'));
      await settle(tester);
      expect(find.text(voicePreviewFailed), findsOneWidget);
    });
  });

  // 반복 710: 아래 셋은 `==`↔`!=`를 바꿔도 통과했다. 고른 등급·성별 표시와,
  // 성별 칩을 그 등급의 목소리에서만 모으는 자리다.
  group('고른 표시와 등급별 성별', () {
    Finder tierCheck(String tier) => find.descendant(
        of: find
            .ancestor(of: find.text(tier), matching: find.byType(InkWell))
            .first,
        matching: find.byIcon(Icons.check_circle_rounded));

    testWidgets('지금 등급 칸에만 체크가 붙는다', (tester) async {
      await open(tester, current: 'en-US-Wavenet-D');
      expect(tierCheck('WaveNet'), findsOneWidget);
      expect(tierCheck('Standard'), findsNothing);
    });

    testWidgets('지금 성별 칩만 켜진다', (tester) async {
      await open(tester, current: 'en-US-Wavenet-D');
      bool on(String label) => tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
          .selected;
      expect(on('남성'), isTrue);
      expect(on('여성'), isFalse);
    });

    testWidgets('성별 칩은 고른 등급에 있는 성별만 모은다', (tester) async {
      await open(tester, current: 'en-US-Standard-A', voices: [
        _v('en-US-Standard-A', 'FEMALE'),
        _v('en-US-Wavenet-B', 'MALE'),
      ]);
      expect(find.widgetWithText(ChoiceChip, '여성'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '남성'), findsNothing);
    });
  });
}
