// 만들던 클립이 앱이 뒤에서 닫혀도 남는지(안드로이드 점검 221번).
//
// 고른 영상, 손으로 고친 구간, 패롯을 쓴 자동 자막이 모두 사라졌다. 틀리면
// - 다시 열었을 때 비어 있다
// - '나가기'로 버린 것이 다시 나오거나, 버린 영상이 기기에 쌓인다
// - 그새 바뀐 클립을 옛 글로 덮는다
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/delete_busy_folder.dart';

class _User extends Fake implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;

  @override
  Future<String?> getTemporaryPath() async => root.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late File staged;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('captioning_keep');
    addTearDown(() => deleteBusyFolder(root));
    PathProviderPlatform.instance = _FakePathProvider(root);
    staged = File('${root.path}/video_staging/a.mp4')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0, 1, 2]);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
  });

  Future<void> settle(CaptioningProvider vm) async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    for (var i = 0;
        i < 100 && (vm.isLoadingForEdit || vm.isVideoLoading);
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }

  /// [ok]가 될 때까지, 길어야 5초 기다린다. 정해 둔 시간만 기다리면 컴퓨터가
  /// 바쁠 때(전체 테스트) 모자라서 가끔 떨어졌다. 끝내 안 되면 아래 확인이 떨어진다.
  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 250 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<CaptioningProvider> open({int? clipId, bool restore = true}) async {
    final vm = CaptioningProvider(
      clipProvider: ClipProvider(db),
      userProvider: _User(),
      clipId: clipId,
      restoreKept: restore,
    );
    await settle(vm);
    return vm;
  }

  /// 영상을 고르고 제목·태그·구간 둘을 적은 데까지.
  Future<CaptioningProvider> make() async {
    final vm = await open();
    await vm.reopenFile(staged.path, name: '여행.mov', originalPath: staged.path);
    vm.titleCtl.text = '여행';
    vm.tags.add('일본어');
    vm.durationCtl.text = '9000';
    vm.ensureSegmentFormsLength(2);
    vm.setSegmentAt(0,
        start: '00:00.000',
        end: '00:01.000',
        original: 'こんにちは',
        pron: '곤니치와',
        ko: '안녕');
    vm.setSegmentAt(1,
        start: '00:01.000',
        end: '00:02.000',
        original: 'はい',
        pron: '하이',
        ko: '네');
    return vm;
  }

  Future<void> close(CaptioningProvider vm) async {
    vm.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test('묻지 않고 닫혔으면 영상·제목·태그·구간이 돌아온다', () async {
    await close(await make());
    expect(staged.existsSync(), isTrue, reason: '남긴 영상은 지우지 않는다');

    final again = await open();
    await until(() => again.picked != null && again.segmentForms.length == 2);
    expect(again.titleCtl.text, '여행');
    expect(again.tags, ['일본어']);
    expect(again.durationCtl.text, '9000');
    expect(again.picked?.path, staged.path);
    expect(again.picked?.name, '여행.mov');
    expect(again.originalStagedPath, staged.path);
    expect(again.segmentForms, hasLength(2));
    expect(again.segmentForms[0].originalCtl.text, 'こんにちは');
    expect(again.segmentForms[1].koCtl.text, '네');
    again.discardDraft();
    await close(again);
  });

  test('긴 영상에서 자른 것이면 어디서 잘랐는지도 돌아와 자막 파일이 맞는다', () async {
    final vm = await make();
    await vm.reopenFile(staged.path, partFromMs: 600000);
    vm.durationCtl.text = '9000';
    await close(vm);

    final again = await open();
    await until(() => again.picked != null && again.partFromMs > 0);
    expect(again.partFromMs, 600000);
    expect(again.placeSubtitle('1\n00:00:01,000 --> 00:00:03,000\nOpening.\n'),
        '자막 파일에 이 부분(10:00 – 10:09)의 자막이 없어요.');
    again.placeSubtitle('1\n00:10:01,000 --> 00:10:03,000\nHello.\n');
    expect(again.segmentForms.single.startCtl.text, '00:01.000');
    again.discardDraft();
    await close(again);
  });

  test('나가기를 골랐으면 다시 나오지 않고 영상도 지운다', () async {
    final vm = await make();
    vm.discardDraft();
    await close(vm);
    await until(() => !staged.existsSync());
    expect(staged.existsSync(), isFalse);

    final again = await open();
    expect(again.isUntouchedNew, isTrue);
    await close(again);
  });

  // 묻지 않고 나가므로 남기지도 않는다. 남기면 다음 새 클립이 안 쓰기로 한 영상을
  // 들고 열린다(12-29).
  test('영상만 고르고 나갔으면 남기지 않고 영상도 지운다', () async {
    final vm = await open();
    await vm.reopenFile(staged.path, name: '여행.mov', originalPath: staged.path);
    expect(vm.hasOnlyVideo, isTrue);
    await close(vm);
    await until(() => !staged.existsSync());
    expect(staged.existsSync(), isFalse);

    final again = await open();
    expect(again.picked, isNull);
    expect(again.isUntouchedNew, isTrue);
    await close(again);
  });

  test('영상을 지웠어도 적은 자막은 남긴다', () async {
    final vm = await open();
    await vm.reopenFile(staged.path, name: '여행.mov', originalPath: staged.path);
    vm.setSegmentAt(0,
        start: '00:00.000',
        end: '00:01.000',
        original: 'はい',
        pron: '',
        ko: '네');
    vm.removePicked();
    await close(vm);

    final again = await open();
    await until(() => again.segmentForms.first.koCtl.text == '네');
    expect(again.picked, isNull);
    expect(again.segmentForms.first.koCtl.text, '네');
    again.discardDraft();
    await close(again);
  });

  test('영상이 치워졌으면 글과 구간만 돌아온다', () async {
    await close(await make());
    staged.deleteSync();
    final again = await open();
    expect(again.picked, isNull);
    expect(again.titleCtl.text, '여행');
    expect(again.segmentForms, hasLength(2));
    again.discardDraft();
    await close(again);
  });

  test('다른 만들기에서 파일을 들고 왔으면 채우지 않는다', () async {
    await close(await make());
    final again = await open(restore: false);
    expect(again.isUntouchedNew, isTrue);
    await close(again);
  });

  test('편집: 고치던 것이 돌아오고, 그새 바뀐 클립은 덮지 않는다', () async {
    File('${root.path}/clips/b.mp4')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0, 1, 2]);
    final clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: '원래 제목',
          filePath: 'clips/b.mp4',
          durationMs: 3000,
        ));
    final vm = await open(clipId: clipId);
    expect(vm.titleCtl.text, '원래 제목');
    vm.titleCtl.text = '고치던 제목';
    await close(vm);

    final again = await open(clipId: clipId);
    expect(again.titleCtl.text, '고치던 제목');
    expect(again.isUnchangedEdit, isFalse);
    await close(again);

    await (db.update(db.clips)..where((c) => c.id.equals(clipId)))
        .write(const ClipsCompanion(title: Value('다른 기기에서 바꾼 제목')));
    final changed = await open(clipId: clipId);
    expect(changed.titleCtl.text, '다른 기기에서 바꾼 제목');
    await close(changed);
  });
}
