// 쇼츠는 보는 것과 그 뒤 두 개만 차례로 미리 불러 둔다(반복 717, 12-29).
//
// 전에는 실린 열 개를 다 불러서, 서버에 둔 클립이 많으면 안 볼 영상까지 받았다.
//
// 미리 불러 두기 고리의 `generation != _warmupGeneration`이면 그만(새로 읽었으면
// 옛 줄은 버림)을 `==`로 바꿔도 통과했다. 그러면 지금 줄도 바로 그만둬서
// 아무것도 미리 불러 두지 않는다. 새로 읽으면 옛 줄을 버리는 것도 함께 본다.
//
// 실행: flutter test test/features/collection/shorts_warmup_test.dart
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';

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

class _Repo extends ShortsRepository {
  _Repo(super.db, this.batches);

  final List<List<ClipItem>> batches;

  @override
  Future<List<ClipItem>> getRandomClips(
          {required int limit, Set<int> seen = const {}}) async =>
      batches.isEmpty ? const [] : batches.removeAt(0);
}

class _Clips extends ChangeNotifier implements ClipProvider {
  final fetched = <int>[];

  /// 걸어 두면 그 클립을 불러오는 동안 기다린다.
  final gates = <int, Completer<void>>{};

  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    fetched.add(clipId);
    await gates[clipId]?.future;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;
  late _Clips clips;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = _Clips();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> drain() => Future<void>.delayed(Duration.zero);

  List<ClipItem> items(int from, int to) =>
      [for (var i = from; i <= to; i++) _item(i)];

  test('보는 것과 뒤의 두 개만 차례로 미리 불러 둔다', () async {
    final provider = ShortsProvider(_Repo(db, [items(1, 10)]), clips);
    await provider.loadInitial();
    await drain();
    expect(clips.fetched, [1, 2, 3]);

    clips.fetched.clear();
    await provider.prefetchNextBatch(1);
    await drain();
    expect(clips.fetched, [2, 3, 4]);
  });

  test('넘기면 받던 것만 마저 받고, 줄은 넘긴 자리부터 다시 선다', () async {
    clips.gates[1] = Completer<void>();
    final provider = ShortsProvider(_Repo(db, [items(1, 10)]), clips);
    await provider.loadInitial();
    await drain();
    expect(clips.fetched, [1]);

    await provider.prefetchNextBatch(4);
    clips.gates[1]!.complete();
    await drain();
    expect(clips.fetched, [1, 5, 6, 7]);
  });

  test('앞의 묶음을 버려도 보던 자리부터 이어 받는다', () async {
    final provider =
        ShortsProvider(_Repo(db, [items(1, 10), items(11, 20)]), clips);
    await provider.loadInitial();
    await provider.prefetchNextBatch(9); // 뒤의 묶음이 붙는다
    await drain();
    expect(clips.fetched.toSet(), containsAll([10, 11, 12]));

    clips.fetched.clear();
    await provider.prefetchNextBatch(10);
    provider.removeItems(10);
    await provider.prefetchNextBatch(0);
    await drain();
    expect(clips.fetched.toSet(), {11, 12, 13});
  });

  test('새로 읽으면 옛 줄의 남은 클립은 버리고 새 줄을 불러 둔다', () async {
    clips.gates[1] = Completer<void>();
    final provider = ShortsProvider(
        _Repo(db, [
          [_item(1), _item(2), _item(3)],
          [_item(7), _item(8)],
        ]),
        clips);

    await provider.loadInitial();
    await drain();
    expect(clips.fetched, [1]);

    await provider.refresh();
    await drain();
    clips.gates[1]!.complete();
    await drain();

    expect(clips.fetched, [1, 7, 8]);
  });
}
