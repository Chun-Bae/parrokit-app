// 쇼츠에서 앞 배치를 '0개' 버리라고 할 때(정리 잡 반복 616).
//
// `removeItems`는 0개 이하나 목록보다 많으면 아무것도 안 한다. `count <= 0`을
// `< 0`으로 바꿔도 다 통과했다 - 목록은 그대로라 길이만 보면 같다. 하지만
// 그러면 0개일 때도 아래로 내려가 '이 길이에서는 이미 당겨왔다'는 기억을
// 지운다. 그 길이에서 다음 배치를 한 번 더 불러와 같은 클립이 겹쳐 쌓인다.
// (기존 `shorts_cycle_test`는 `dart format` 밖이라 새 파일에 쓴다.)
//
// 실행: flutter test test/features/collection/shorts_remove_none_test.dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';

class _Repo extends ShortsRepository {
  _Repo(super.db, this.batches);

  final List<List<ClipItem>> batches;
  int calls = 0;

  @override
  Future<List<ClipItem>> getRandomClips(
      {required int limit, Set<int> seen = const {}}) async {
    calls++;
    if (batches.isEmpty) return const [];
    return batches.removeAt(0);
  }
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.withExecutor(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('0개를 버리라고 해도 이미 당겨온 길이의 기억은 그대로다', () async {
    Future<List<ClipItem>> make(String prefix) async {
      final out = <ClipItem>[];
      for (var i = 0; i < 10; i++) {
        final id = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '$prefix$i', filePath: '/tmp/$prefix$i.mp4', durationMs: 1));
        final clip = await (db.select(db.clips)..where((c) => c.id.equals(id)))
            .getSingle();
        out.add(ClipItem(clip: clip, tags: const [], segments: const []));
      }
      return out;
    }

    // 묶음은 하나뿐이다. 다음 불러오기는 빈손이라 길이가 10에 머문다.
    final repo = _Repo(db, [await make('a')]);
    final provider = ShortsProvider(repo, ClipProvider(db));
    await provider.loadInitial();
    await provider.prefetchNextBatch(5); // 길이 10에서 당겨왔다(빈손)
    expect(repo.calls, 2);

    provider.removeItems(0);
    await provider.prefetchNextBatch(6); // 같은 길이 10 - 또 당겨오면 안 된다

    expect(provider.shorts.length, 10);
    expect(repo.calls, 2);
  });
}
