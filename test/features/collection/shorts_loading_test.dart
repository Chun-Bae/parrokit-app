// 쇼츠 불러오는 중 표시와 겹친 불러오기(정리 잡 반복 524).
//
// 배치 당겨오기 규칙은 `shorts_cycle_test`가 본다. 남은 것은 `loading`
// (쇼츠 화면이 도는 표시에 쓴다): 불러오는 동안 켜지고, 그 사이 또 부르면
// 겹쳐 부르지 않는다(같은 클립이 두 번 붙는다). 불러오기가 터져도 꺼진다 -
// 안 꺼지면 다음 불러오기가 영영 막혀 쇼츠가 멈춘다.
//
// 실행: flutter test test/features/collection/shorts_loading_test.dart
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';

class _Repo extends ShortsRepository {
  _Repo(super.db);

  int calls = 0;
  Completer<List<ClipItem>>? gate;
  bool fails = false;

  @override
  Future<List<ClipItem>> getRandomClips(
      {required int limit, Set<int> seen = const {}}) async {
    calls++;
    if (fails) throw StateError('db');
    return gate?.future ?? const [];
  }
}

void main() {
  late AppDatabase db;
  late _Repo repo;
  late ShortsProvider provider;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    repo = _Repo(db);
    provider = ShortsProvider(repo, ClipProvider(db));
  });
  tearDown(() => db.close());

  test('불러오는 동안 켜지고, 그 사이 또 불러도 겹쳐 부르지 않는다', () async {
    repo.gate = Completer();
    expect(provider.loading, isFalse);
    final first = provider.loadInitial();
    expect(provider.loading, isTrue);

    await provider.loadMore();
    expect(repo.calls, 1, reason: '불러오는 중에는 한 번만');

    repo.gate!.complete(const []);
    await first;
    expect(provider.loading, isFalse);
  });

  test('켜지고 꺼질 때마다 알린다', () async {
    final heard = <bool>[];
    provider.addListener(() => heard.add(provider.loading));
    await provider.loadInitial();
    expect(heard, [true, false]);
  });

  test('불러오기가 터져도 꺼지고, 다음 불러오기는 다시 나간다', () async {
    repo.fails = true;
    await expectLater(provider.loadInitial(), throwsStateError);
    expect(provider.loading, isFalse);

    repo.fails = false;
    await provider.loadMore();
    expect(repo.calls, 2);
  });
}
