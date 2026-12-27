// 서버에만 있는 영상을 미리 받기(손님 눈 목록 37 '베2', 12-26).
//
// 전에는 하나씩 열어 봐야만 받아졌다. 새 폰으로 바꾼 사람이 비행기를 타면 열어 본
// 것 말고는 하나도 안 나왔다.
//
// 실행: flutter test test/core/state/keep_on_device_test.dart
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/data/models/clip_view.dart';

Clip _clip(int id) => Clip(
      id: id,
      title: 'c$id',
      filePath: '',
      ownerScope: 'app_account',
      storageMode: 'server',
      storageBytes: 1,
      durationMs: 1,
    );

class _Provider extends ClipProvider {
  _Provider(super.db) : super(currentUid: () => 'u1');

  final asked = <int>[];
  final broken = <int>{};

  /// 이 클립부터는 폰이 꽉 차 못 받는다.
  int? fullAt;

  /// 받기가 끝나는 때를 테스트가 정하고 싶을 때.
  Completer<void>? hold;

  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    asked.add(clipId);
    await hold?.future;
    if (clipId == fullAt) {
      throw const UserFileStorageException(diskFullMessage);
    }
    if (broken.contains(clipId)) throw StateError('못 받음');
    return ClipView(clip: _clip(clipId), segments: const []);
  }

  @override
  Future<List<ClipItem>> fetchClipItemsByStorageMode(String mode) async => [
        for (final id in [1, 2, 3])
          ClipItem(
              clip: _clip(id),
              tags: const [],
              segments: const [],
              onDevice: id == 2),
      ];

  @override
  Future<void> refreshStorageUsage() async {}
}

void main() {
  late AppDatabase db;
  late _Provider provider;
  var online = true;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    provider = _Provider(db);
    online = true;
    final real = internetLookup;
    internetLookup = () async => online;
    addTearDown(() => internetLookup = real);
  });

  tearDown(() async {
    provider.dispose();
    await db.close();
  });

  test('서버에만 있는 것만 고른다', () async {
    expect([for (final i in await provider.fetchServerOnlyClips()) i.clip.id],
        [1, 3]);
  });

  test('차례로 받고 몇 개째인지 알리고, 끝나면 표시를 걷는다', () async {
    final seen = <String>[];
    provider.addListener(() {
      final p = provider.keepProgress;
      seen.add(p == null ? '끝' : '${p.done}/${p.total}');
    });
    await provider.keepOnDevice([1, 2, 3]);
    expect(provider.asked, [1, 2, 3]);
    expect(seen, ['0/3', '1/3', '2/3', '끝']);
  });

  test('하나가 깨졌으면 나머지는 이어서 받는다', () async {
    provider.broken.add(1);
    await provider.keepOnDevice([1, 2, 3]);
    expect(provider.asked, [1, 2, 3]);
  });

  test('인터넷이 끊겼으면 거기서 멈춘다', () async {
    provider.broken.add(2);
    online = false;
    await provider.keepOnDevice([1, 2, 3]);
    expect(provider.asked, [1, 2]);
    expect(provider.keepProgress, isNull);
  });

  // 전에는 남은 영상을 하나씩 끝까지 받다 말고, '받지 못했어요'라고만 했다
  // ('마3', 12-26).
  test('폰이 꽉 찼으면 거기서 멈춘다', () async {
    provider.fullAt = 2;
    await provider.keepOnDevice([1, 2, 3]);
    expect(provider.asked, [1, 2]);
    expect(provider.keepProgress, isNull);
  });

  test('멈추면 지금 받는 것까지만 받는다', () async {
    provider.hold = Completer();
    final done = provider.keepOnDevice([1, 2, 3]);
    provider.stopKeeping();
    expect(provider.isKeepStopping, isTrue);
    provider.hold!.complete();
    await done;
    expect(provider.asked, [1]);
    expect(provider.isKeepStopping, isFalse);
  });

  test('받는 중에 또 부르면 뒤에 잇고, 같은 것은 두 번 받지 않는다', () async {
    provider.hold = Completer();
    final done = provider.keepOnDevice([1]);
    await provider.keepOnDevice([1, 2]);
    expect(provider.keepProgress, (done: 0, total: 2));
    provider.hold!.complete();
    await done;
    expect(provider.asked, [1, 2]);
  });

  test('끝나고 하는 말', () {
    String text(int kept,
            {int failed = 0,
            bool offline = false,
            bool stopped = false,
            bool full = false}) =>
        keepResultText(
            kept: kept,
            failed: failed,
            offline: offline,
            stopped: stopped,
            full: full);
    expect(text(1), '영상을 받았어요. 인터넷이 없어도 열려요.');
    expect(text(3), '영상 3개를 받았어요. 인터넷이 없어도 열려요.');
    expect(text(2, failed: 1), '2개를 받았어요. 1개는 받지 못했어요.');
    expect(text(0, failed: 1), startsWith('영상을 받지 못했어요.'));
    expect(text(2, stopped: true), '2개를 받고 멈췄어요.');
    expect(text(2, failed: 1, offline: true), startsWith('2개를 받고 멈췄어요. 인터넷'));
    expect(text(0, failed: 1, offline: true), startsWith('인터넷'));
    expect(text(0, failed: 1, full: true), diskFullMessage);
    expect(text(2, failed: 1, full: true), '2개를 받고 멈췄어요. $diskFullMessage');
  });
}
