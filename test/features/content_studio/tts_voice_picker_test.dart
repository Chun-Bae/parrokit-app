// 구글 목소리 고르기 창(정리 잡 반복 426, 한 목록으로 합침 12-29).
//
// 서버가 준 목소리 목록을 이름(`<언어>-<등급>-<글자>`)으로 갈라, 우리가 파는
// 두 등급만 한 목록에 자연스러운 것부터 보이고 성별로만 거른다. 깨지면 우리가
// 팔지 않는 비싼 목소리가 섞이거나, 체크된 것과 다른 목소리로 만든다.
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

  /// 체크가 붙은 줄의 이름들.
  List<String> checked(WidgetTester tester) => [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
          if (tile.trailing != null) (tile.title as Text).data!,
      ];

  bool chipOn(WidgetTester tester, String label) => tester
      .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
      .selected;

  double topOf(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('두 등급이 한 목록에, 자연스러운 것부터 보인다', (tester) async {
    await open(tester, current: 'en-US-Wavenet-F');
    expect(voiceRows(tester), ['여성 F', '여성 A', '여성 C']);
    expect(topOf(tester, '자연스러운 목소리'), lessThan(topOf(tester, '여성 F')));
    expect(topOf(tester, '여성 F'), lessThan(topOf(tester, '또렷한 목소리')));
    expect(topOf(tester, '또렷한 목소리'), lessThan(topOf(tester, '여성 A')));
    // 등급의 영어 이름과 팔지 않는 등급은 안 보인다.
    for (final word in ['Standard', 'WaveNet', 'HD', '딥러닝']) {
      expect(find.textContaining(word), findsNothing, reason: word);
    }
  });

  testWidgets('한 등급만 있으면 묶음 이름을 안 붙인다', (tester) async {
    await open(tester, voices: [
      _v('en-US-Standard-A', 'FEMALE'),
      _v('en-US-Standard-C', 'FEMALE'),
    ]);
    expect(voiceRows(tester), ['여성 A', '여성 C']);
    expect(find.text('또렷한 목소리'), findsNothing);
    // 성별도 하나뿐이면 고를 것이 없다.
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('안 골랐으면 실제로 읽을 목소리에 체크하고 그 성별로 연다', (tester) async {
    final vm = await open(tester);
    expect(vm.voiceId, isEmpty);
    expect(vm.googleVoiceInUse, 'en-US-Wavenet-B');
    expect(chipOn(tester, '남성'), isTrue);
    expect(chipOn(tester, '여성'), isFalse);
    expect(voiceRows(tester), ['남성 B', '남성 D', '남성 B']);
    expect(checked(tester), ['남성 B']);
    expect(
        topOf(tester, '또렷한 목소리'),
        greaterThan(
            tester.getTopLeft(find.byIcon(Icons.check_circle_rounded)).dy),
        reason: '같은 이름이 두 등급에 있다. 체크는 자연스러운 쪽이다');
  });

  testWidgets('지금 목소리의 성별로 열고 그 줄에만 체크한다', (tester) async {
    await open(tester, current: 'en-US-Standard-C');
    expect(chipOn(tester, '여성'), isTrue);
    expect(voiceRows(tester), ['여성 F', '여성 A', '여성 C']);
    expect(checked(tester), ['여성 C']);
  });

  testWidgets('목록에 없는 목소리를 쓰고 있으면 첫 성별로 열고 체크가 없다', (tester) async {
    await open(tester, current: 'en-US-Chirp3-HD-A');
    expect(voiceRows(tester), ['여성 F', '여성 A', '여성 C']);
    expect(checked(tester), isEmpty);
  });

  // 성별 칸이 없는 목소리(정리 잡 반복 860). 빈 성별은 '중립'으로 보이고 이름
  // 차례로 맨 앞이다.
  testWidgets('성별 칸이 없는 목소리는 중립으로 맨 앞에 선다', (tester) async {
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

  testWidgets('성별을 누르면 그 성별만 보이고, 목록을 새로 받아도 그대로다', (tester) async {
    final vm = await open(tester);
    final before = tester.getRect(find.widgetWithText(ChoiceChip, '남성'));
    await tester.tap(find.widgetWithText(ChoiceChip, '여성'));
    await tester.pumpAndSettle();
    expect(voiceRows(tester), ['여성 F', '여성 A', '여성 C']);
    expect(checked(tester), isEmpty);
    expect(tester.getRect(find.widgetWithText(ChoiceChip, '남성')), before,
        reason: '칩이 밀리지 않는다');

    await tester.runAsync(vm.fetchAvailableVoices);
    await tester.pumpAndSettle();
    expect(chipOn(tester, '여성'), isTrue);
  });

  testWidgets('목소리를 누르면 그 목소리로 바꾸고 창을 닫는다', (tester) async {
    final vm = await open(tester, current: 'en-US-Wavenet-D');
    await tester.tap(find.text('남성 B').first);
    await tester.pumpAndSettle();
    expect(vm.voiceId, 'en-US-Wavenet-B');
    expect(find.byType(TtsVoiceSelectionSheet), findsNothing);
  });

  testWidgets('아래 묶음의 같은 이름을 누르면 그 등급의 것으로 바뀐다', (tester) async {
    final vm = await open(tester, current: 'en-US-Wavenet-D');
    await tester.tap(find.text('남성 B').last);
    await tester.pumpAndSettle();
    expect(vm.voiceId, 'en-US-Standard-B');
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
            of: find.widgetWithText(ListTile, label).first,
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
}
