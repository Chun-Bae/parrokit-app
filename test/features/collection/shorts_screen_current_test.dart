// 쇼츠 화면은 지금 보는 장 하나만 틀고, 그 클립만 최근 본 클립에 남긴다(반복 716).
//
// `ShortsScreen`을 띄우는 테스트가 없어, 아래를 `==`↔`!=`로 바꿔도 통과했다.
// - `isActive: index == current` — 뒤집으면 지금 장은 안 틀고 다른 장을 튼다
// - `_logCurrentClip`의 `_loggedClipId == clipId`면 그만 — 뒤집으면 최근 본
//   클립에 아무것도 안 남는다
//
// 테스트에선 영상 파일이 없어 한 장이 불러오기를 시도하면 보관함에 그 클립을
// 묻는다(`fetchClipById`). 물은 클립이 곧 튼 장이다.
//
// 실행: flutter test test/features/collection/shorts_screen_current_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/ad_provider.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/shorts_screen.dart';
import 'package:provider/provider.dart';

ClipItem _item(int id) => ClipItem(
      clip: Clip(
        id: id,
        title: '클립 $id',
        filePath: '/no/such/$id.mp4',
        ownerScope: 'device',
        storageMode: 'local',
        storageBytes: 0,
        durationMs: 6000,
      ),
      tags: const [],
      segments: const [],
    );

class _Shorts extends ChangeNotifier implements ShortsProvider {
  @override
  final List<ClipItem> shorts = [_item(1), _item(2), _item(3)];
  @override
  bool get loading => false;
  @override
  bool get autoNext => false;
  @override
  void setAutoNext(bool value) {}
  @override
  Future<void> loadInitial() async {}
  @override
  Future<void> prefetchNextBatch(int currentIndex) async {}

  void poke() => notifyListeners();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Activity extends ChangeNotifier implements ClipActivityProvider {
  final logged = <int>[];

  @override
  Future<void> logRecent(int clipId, {bool prune = false}) async =>
      logged.add(clipId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Clips extends ChangeNotifier implements ClipProvider {
  final asked = <int>[];

  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    asked.add(clipId);
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Ads extends ChangeNotifier implements AdProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Shorts shorts;
  late _Activity activity;
  late _Clips clips;

  setUp(() {
    AudioFocus.instance.prepareSession = () async {};
    shorts = _Shorts();
    activity = _Activity();
    clips = _Clips();
  });

  // 파일 있는지 보기는 진짜 입출력이라 가짜 시계 안에선 끝나지 않는다.
  Future<void> settle(WidgetTester tester) async {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ShortsProvider>.value(value: shorts),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: activity),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<AdProvider>.value(value: _Ads()),
      ],
      child: const MaterialApp(home: ShortsScreen()),
    ));
    await tester.pump();
    await settle(tester);
  }

  testWidgets('지금 보는 첫 장만 튼다', (tester) async {
    await open(tester);
    expect(clips.asked, [1]);
  });

  testWidgets('지금 보는 클립을 최근 본 클립에 한 번만 남긴다', (tester) async {
    await open(tester);
    expect(activity.logged, [1]);

    // 다시 그려도 또 남기지 않는다.
    shorts.poke();
    await tester.pump();
    await tester.pump();
    expect(activity.logged, [1]);
  });

  // 그린 뒤 다음 프레임 콜백에서 목록을 다시 읽었다. 그 사이 목록이 비면
  // (새로고침·지우기) 빈 목록의 [0]을 읽어 RangeError로 넘어졌다(아이폰
  // 시뮬레이터 실행 기록에서 봄, 안드로이드 점검 175). 그릴 때의 클립을 쓴다.
  testWidgets('그린 뒤 목록이 비어도 지금 클립을 남기다 넘어지지 않는다', (tester) async {
    await open(tester);
    expect(activity.logged, [1]);

    // 다음 프레임의 쇼츠 콜백보다 먼저 목록을 비운다.
    WidgetsBinding.instance.addPostFrameCallback((_) => shorts.shorts.clear());
    shorts.poke();
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });
}
