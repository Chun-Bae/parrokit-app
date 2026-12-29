// 쇼츠를 떠났다 오면 넘기던 목록과 보던 클립에서 잇는다(12-29).
//
// 전에는 아래 탭을 옮길 때마다 목록을 비우고 다시 섞었다. 홈에 잠깐 갔다 오면
// 보던 클립이 사라지고, 다시 찾을 길도 없었다.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';

void main() {
  late AppDatabase db;
  late ShortsProvider shorts;
  String? uid;

  setUp(() {
    uid = null;
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    shorts = ShortsProvider(
        ShortsRepository(db,
            currentUid: () => uid,
            hasVideo: (_) async => true,
            online: () async => true),
        ClipProvider(db, currentUid: () => uid));
  });

  tearDown(() => db.close());

  Future<int> add({String? owner}) =>
      db.into(db.clips).insert(ClipsCompanion.insert(
            title: 'c',
            filePath: '/v/c.mp4',
            durationMs: 1000,
            ownerScope: owner == null
                ? const Value.absent()
                : const Value(ClipStorageConstants.ownerScopeAppAccount),
            ownerKey: Value.absentIfNull(owner),
          ));

  Future<void> delete(int id) =>
      (db.delete(db.clips)..where((c) => c.id.equals(id))).go();

  List<int> ids() => [for (final s in shorts.shorts) s.clip.id];

  test('같은 목록, 같은 클립에서 잇고 고친 이름은 새로 읽는다', () async {
    for (var i = 0; i < 30; i++) {
      await add();
    }
    await shorts.open();
    await shorts.prefetchNextBatch(3);
    shorts.leftAt = const Duration(seconds: 2);
    final before = ids();
    await (db.update(db.clips)..where((c) => c.id.equals(before[3])))
        .write(const ClipsCompanion(title: Value('고친 이름')));

    await shorts.open();
    expect(ids(), before);
    expect(shorts.at, 3);
    expect(shorts.leftAt, const Duration(seconds: 2));
    expect(shorts.shorts[3].clip.title, '고친 이름');
    expect(shorts.loading, isFalse);
  });

  test('다시 읽는 사이에 또 드나들어도 보던 자리를 잃지 않는다', () async {
    for (var i = 0; i < 30; i++) {
      await add();
    }
    await shorts.open();
    await shorts.prefetchNextBatch(3);
    shorts.leftAt = const Duration(seconds: 2);
    final before = ids();

    await Future.wait([shorts.open(), shorts.open()]);
    expect(ids(), before);
    expect(shorts.at, 3);
    expect(shorts.leftAt, const Duration(seconds: 2));
  });

  test('앞의 클립을 지웠으면 한 칸 당기고, 보던 클립을 지웠으면 그다음 것', () async {
    for (var i = 0; i < 30; i++) {
      await add();
    }
    await shorts.open();
    await shorts.prefetchNextBatch(3);
    shorts.leftAt = const Duration(seconds: 2);
    final before = ids();

    await delete(before[0]);
    await shorts.open();
    expect(ids()[shorts.at], before[3]);
    expect(shorts.leftAt, const Duration(seconds: 2));

    await delete(before[3]);
    await shorts.open();
    expect(ids()[shorts.at], before[4]);
    expect(shorts.leftAt, Duration.zero);
  });

  test('하나뿐이던 사람이 하나를 더 넣고 오면 새 클립도 나온다', () async {
    final first = await add();
    await shorts.open();
    expect(ids(), [first]);
    await shorts.open();
    expect(ids(), [first], reason: '넣은 것이 없으면 되풀이해 싣지 않는다');

    final second = await add();
    await shorts.open();
    expect(ids(), [first, second]);
    expect(shorts.at, 0);
  });

  test('다 지웠으면 비고, 다른 클립이 남아 있으면 그것을 보인다', () async {
    final all = [for (var i = 0; i < 12; i++) await add()];
    await shorts.open();
    final shown = ids();
    expect(shown, hasLength(10));
    for (final id in shown) {
      await delete(id);
    }
    await shorts.open();
    expect(ids().toSet(), all.toSet().difference(shown.toSet()));
    expect(shorts.at, 0);

    for (final id in all) {
      await delete(id);
    }
    await shorts.open();
    expect(ids(), isEmpty);
    expect(shorts.loading, isFalse);
  });

  test('계정을 바꾸고 오면 앞사람의 클립은 빠진다', () async {
    uid = 'a';
    for (var i = 0; i < 3; i++) {
      await add(owner: 'a');
    }
    final mine = await add(owner: 'b');
    await shorts.open();
    expect(ids(), hasLength(3));

    uid = 'b';
    await shorts.open();
    expect(ids(), [mine]);
  });

  test('몇 번을 드나들어도 아직 안 나온 것부터 나온다', () async {
    for (var i = 0; i < 25; i++) {
      await add();
    }
    final seen = <int>[];
    await shorts.open();
    var at = 0;
    for (var i = 0; i < 25; i++) {
      seen.add(ids()[at]);
      at++;
      await shorts.prefetchNextBatch(at);
      if (at >= ShortsProvider.pageSize) {
        shorts.removeItems(ShortsProvider.pageSize);
        at -= ShortsProvider.pageSize;
      }
      if (i % 4 == 0) {
        await shorts.open();
        expect(shorts.at, at);
      }
    }
    expect(seen.toSet(), hasLength(25));
  });
}
