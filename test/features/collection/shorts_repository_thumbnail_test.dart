// 쇼츠는 표지를 읽지 않는다(손님 눈 목록 31 '드2', 12-26).
//
// 쇼츠 화면은 영상을 바로 틀고 표지를 쓰지 않는다. 그런데 넘길 때마다 열 개씩
// 표지를 읽고, 없으면 영상을 열어 새로 뽑았다. 소리만 있는 클립은 뽑을 그림이
// 없어서 매번 다시 뽑으려 들었고, 그만큼 첫 화면이 늦었다.
//
// 실행: flutter test test/features/collection/shorts_repository_thumbnail_test.dart
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';

const _thumbChannel = MethodChannel('plugins.justsoft.xyz/video_thumbnail');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('영상에서 표지를 뽑지 않는다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final extracted = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_thumbChannel, (call) async {
      extracted.add((call.arguments as Map)['video'] as String);
      return Uint8List.fromList([9, 9]);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_thumbChannel, null));
    await db.into(db.clips).insert(
        ClipsCompanion.insert(title: 'c', filePath: '/v/a.mp4', durationMs: 1));

    final repo = ShortsRepository(db,
        currentUid: () => null, hasVideo: (_) async => true);
    final item = (await repo.getRandomClips(limit: 5)).single;
    expect(item.clip.filePath, '/v/a.mp4');
    expect(item.thumbnail, isNull);
    expect(extracted, isEmpty);
  });
}
