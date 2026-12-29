// 자막 만들기의 영상 칸(FileHeroCard)이 빈 칸과 고른 칸 중 무엇을 그리는지
// (정리 잡 반복 498).
//
// 29줄 중 19줄이 안 돌았다. 고른 영상이 없거나, 영상이나 파형을 불러오는
// 중이면 빈 칸(불러오는 중이면 돌림 표시)을 그리고, 다 불러왔으면 고른 칸에
// 받은 것을 그대로 넘긴다. 하나라도 빠뜨리면 그 단추가 조용히 안 듣는다.
//
// 실행: flutter test test/features/content_studio/file_hero_card_test.dart
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/models/edit_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/audio_waveform_bar.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/empty_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/file_hero_card.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/picked_state.dart';
import 'package:video_player/video_player.dart';

/// 그리기만 견디는 플레이어. 준비 전이라 고른 칸이 영상 대신 썸네일 자리를 그린다
/// (영상을 그리려면 플랫폼이 있어야 한다).
class _Player implements VideoPlayerController {
  @override
  VideoPlayerValue value = const VideoPlayerValue(
      duration: Duration(minutes: 1),
      position: Duration.zero,
      isInitialized: false);

  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
  @override
  int get playerId => 1;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  final file = PlatformFile(name: 'a.mp4', size: 1024, path: '/a.mp4');
  void onPick() {}
  void onRemove() {}
  void onPhotos() {}
  void onPlay() {}
  void onToggle() {}
  void onStop() {}
  void onRange(WaveformOverlayRange _) {}
  void onStartAdjusted(int i, int d) {}
  void onEndAdjusted(int i, int d) {}
  // 썸네일은 실제로 그려지므로 진짜 1×1 PNG여야 한다.
  final thumb = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
  final waveform = [0.1, 0.5, 0.9];
  // 비어 있어도 따로 만든 목록이라 기본값(const [])과 구별된다.
  final forms = <SegmentFormData>[];
  const segments = SizedBox(key: ValueKey('segments'));
  final player = _Player();

  Future<void> pump(WidgetTester tester,
      {PlatformFile? picked,
      bool isVideoLoading = false,
      bool isReplacing = false,
      bool waveformLoading = false}) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: FileHeroCard(
            picked: picked,
            onPick: onPick,
            onRemove: onRemove,
            onPickFromPhotos: onPhotos,
            thumb: thumb,
            isPlayingInline: true,
            playerController: player,
            onPlayInline: onPlay,
            onToggleInline: onToggle,
            onStopInline: onStop,
            waveformData: waveform,
            waveformLoading: waveformLoading,
            isVideoLoading: isVideoLoading,
            isReplacing: isReplacing,
            segmentsWidget: segments,
            segmentForms: forms,
            onOverlayRangeChanged: onRange,
            onOverlayStartAdjusted: onStartAdjusted,
            onOverlayEndAdjusted: onEndAdjusted,
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  EmptyState empty(WidgetTester tester) =>
      tester.widget<EmptyState>(find.byType(EmptyState));

  testWidgets('고른 영상이 없으면 빈 칸(돌림 표시 없이)에 고르기 길을 넘긴다', (tester) async {
    await pump(tester);
    expect(find.byType(PickedState), findsNothing);
    final e = empty(tester);
    expect(e.isLoading, isFalse);
    expect(e.onPick, same(onPick));
    expect(e.onPickFromPhotos, same(onPhotos));
    expect(find.text('영상을 불러오는 중...'), findsNothing);
  });

  for (final (label, video, wave) in [
    ('영상', true, false),
    ('파형', false, true),
  ]) {
    testWidgets('골랐어도 $label을 불러오는 중이면 빈 칸에 돌림 표시', (tester) async {
      await pump(tester,
          picked: file, isVideoLoading: video, waveformLoading: wave);
      expect(find.byType(PickedState), findsNothing);
      expect(empty(tester).isLoading, isTrue);
      expect(find.text('영상을 불러오는 중...'), findsOneWidget);
    });
  }

  // 아이폰에서 영상을 바꿀 때(12-29). 큰 영상은 한참 걸리는데 아무 표시가 없었다.
  testWidgets('새 영상을 기다리는 동안 쓰던 칸을 두고 그 위에 알린다', (tester) async {
    await pump(tester, picked: file);
    final kept = tester.state(find.byType(PickedState));
    expect(find.text('새 영상을 불러오는 중...'), findsNothing);

    await pump(tester, picked: file, isReplacing: true);
    expect(tester.state(find.byType(PickedState)), same(kept));
    expect(find.text('새 영상을 불러오는 중...'), findsOneWidget);

    await pump(tester, picked: file);
    expect(tester.state(find.byType(PickedState)), same(kept));
    expect(find.text('새 영상을 불러오는 중...'), findsNothing);
  });

  testWidgets('다 불러왔으면 고른 칸에 받은 것을 그대로 넘긴다', (tester) async {
    await pump(tester, picked: file);
    expect(find.byType(EmptyState), findsNothing);
    final p = tester.widget<PickedState>(find.byType(PickedState));
    expect(p.picked, same(file));
    expect(p.onReplace, same(onPick), reason: '바꾸기는 고르기와 같은 길');
    expect(p.onPickFromPhotos, same(onPhotos));
    expect(p.onRemove, same(onRemove));
    expect(p.thumb, same(thumb));
    expect(p.isPlayingInline, isTrue);
    expect(p.playerController, same(player));
    expect(p.onPlayInline, same(onPlay));
    expect(p.onToggleInline, same(onToggle));
    expect(p.onStopInline, same(onStop));
    expect(p.waveformData, same(waveform));
    expect(p.waveformLoading, isFalse);
    expect(p.segmentsWidget, same(segments));
    expect(p.segmentForms, same(forms));
    expect(p.onOverlayRangeChanged, same(onRange));
    expect(p.onOverlayStartAdjusted, same(onStartAdjusted));
    expect(p.onOverlayEndAdjusted, same(onEndAdjusted));
  });
}
