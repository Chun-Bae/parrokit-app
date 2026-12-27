// 쇼츠는 모든 클립이 한 번씩 나온 뒤에 되풀이한다(손님 눈 목록 31 '드2', 12-26).
//
// 전에는 열 개씩 매번 처음부터 다시 뽑았다. 클립 삼백 개로 삼백 번 넘기면
// 백 개 남짓은 한 번도 안 나오고 어떤 클립은 다섯 번 나왔다.
//
// 실행: flutter test test/features/collection/shorts_all_before_repeat_test.dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';

void main() {
  late AppDatabase db;
  late ShortsProvider shorts;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    shorts = ShortsProvider(
        ShortsRepository(db,
            currentUid: () => null, hasVideo: (_) async => true),
        ClipProvider(db, currentUid: () => null));
  });

  tearDown(() => db.close());

  Future<void> addClips(int count) async {
    for (var i = 0; i < count; i++) {
      await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'c$i', filePath: '/v/$i.mp4', durationMs: 1000));
    }
  }

  /// 화면처럼 넘긴다. 끝이 가까우면 더 받고, 열 개를 지나면 앞을 버린다.
  Future<List<int>> swipe(int times) async {
    final seen = <int>[];
    var at = 0;
    for (var i = 0; i < times; i++) {
      seen.add(shorts.shorts[at].clip.id);
      at++;
      await shorts.prefetchNextBatch(at);
      if (at >= ShortsProvider.pageSize) {
        shorts.removeItems(ShortsProvider.pageSize);
        at -= ShortsProvider.pageSize;
      }
    }
    return seen;
  }

  test('클립 120개: 120번 넘기는 동안 같은 것이 다시 나오지 않는다', () async {
    await addClips(120);
    await shorts.loadInitial();
    final seen = await swipe(120);
    expect(seen.toSet(), hasLength(120));
  });

  test('한 바퀴가 열 개로 안 나눠떨어져도 빠지는 클립 없이 계속 돈다', () async {
    await addClips(23);
    await shorts.loadInitial();
    final seen = await swipe(230);
    expect(seen.take(23).toSet(), hasLength(23), reason: '첫 바퀴에 다 나온다');
    for (var id = 1; id <= 23; id++) {
      final times = seen.where((s) => s == id).length;
      expect(times, inInclusiveRange(6, 14), reason: '클립 $id: $times번');
    }
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], isNot(seen[i - 1]), reason: '연달아 나오지 않는다');
    }
  });

  test('나갔다 들어와도 아직 안 본 것부터 나온다', () async {
    await addClips(30);
    await shorts.loadInitial();
    final first = {for (final s in shorts.shorts) s.clip.id};
    await shorts.refresh();
    final second = {for (final s in shorts.shorts) s.clip.id};
    expect(first.intersection(second), isEmpty);
  });

  test('클립이 몇 개뿐이어도 끊기지 않는다', () async {
    await addClips(3);
    await shorts.loadInitial();
    expect((await swipe(40)).toSet(), hasLength(3));
  });
}
