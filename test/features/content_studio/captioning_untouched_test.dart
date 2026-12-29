// 자막 편집기: 나갈 때 확인 창을 띄울지 정하는 '안 건드림' 판단(정리 잡 반복 273).
//
// `isUntouchedNew`·`isUnchangedEdit`는 화면이 나갈 때 '적은 내용이 모두 사라져요'를 물을지 정한다.
// 지문 함수(`clipFormFingerprint`)만 묶여 있었고 이 둘은 돌지 않았다. 틀려서 **건드렸는데 안
// 건드렸다고 하면** 묻지 않고 나가 적은 것이 사라진다.
//
// - 새 클립: 아무것도 안 했으면 참. 제목·태그 칸·태그·영상·폴더 이름(처음 넘겨받은 것과 다르면) 중
//   하나라도 건드리면 거짓. 편집 모드면 늘 거짓
// - 편집: 불러온 그대로면 참, 고치면 거짓, 불러오기가 실패하면 거짓(예전처럼 묻는다)
// - 저장 단추는 구간 칸이 바뀌어도 듣는다 / 영상 길이는 양수일 때만
//
// 실행: flutter test test/features/content_studio/captioning_untouched_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../support/delete_busy_folder.dart';

class _Wallet extends Fake implements UserProvider {
  @override
  AppUser? get currentUser => null;
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final Directory root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;
  @override
  Future<String?> getTemporaryPath() async => root.path;
}

class _Vm extends CaptioningProvider {
  _Vm({
    required super.clipProvider,
    required super.userProvider,
    super.clipId,
    super.initialCollectionName,
  });
  final toasts = <String>[];
  @override
  void showToast(String msg) => toasts.add(msg);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late String videoPath;
  final vms = <_Vm>[];

  setUp(() {
    root = Directory.systemTemp.createTempSync('caption_untouched');
    PathProviderPlatform.instance = _Paths(root);
    videoPath = '${root.path}/v.mp4';
    File(videoPath).writeAsBytesSync([0, 1, 2]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.justsoft.xyz/video_thumbnail'),
            (_) async => null);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
  });

  tearDown(() async {
    await pumpEventQueue();
    for (final vm in vms) {
      vm.dispose();
    }
    vms.clear();
    await db.close();
    await deleteBusyFolder(root);
  });

  _Vm open({int? clipId, String? initialCollectionName}) {
    final vm = _Vm(
      clipProvider: ClipProvider(db, currentUid: () => null),
      userProvider: _Wallet(),
      clipId: clipId,
      initialCollectionName: initialCollectionName,
    );
    vms.add(vm);
    return vm;
  }

  group('새 클립', () {
    test('아무것도 안 했으면 참', () {
      expect(open().isUntouchedNew, isTrue);
    });

    test('넘겨받은 폴더 이름 그대로면 참, 바꾸면 거짓', () {
      final vm = open(initialCollectionName: '여행');
      expect(vm.collectionNameCtl.text, '여행');
      expect(vm.isUntouchedNew, isTrue);
      vm.collectionNameCtl.text = '여행 2';
      expect(vm.isUntouchedNew, isFalse);
    });

    // 앞뒤 빈칸만 붙인 폴더 이름(정리 잡 반복 884). 위 테스트는 글자를 바꾼 경우만 봐서
    // 견주는 양쪽의 `.trim()`을 빼도 통과했다 - 그러면 빈칸만 쳐도 '적은 내용이
    // 사라져요'를 묻는다.
    test('폴더 이름에 앞뒤 빈칸만 붙이면 그대로 본다', () {
      final vm = open(initialCollectionName: '여행');
      vm.collectionNameCtl.text = '  여행  ';
      expect(vm.isUntouchedNew, isTrue);
    });

    test('제목·태그 칸·태그 하나라도 건드리면 거짓', () {
      for (final touch in <void Function(_Vm)>[
        (vm) => vm.titleCtl.text = '제목',
        (vm) => vm.tagsCtl.text = '여름',
        (vm) => vm.tags.add('여름'),
        (vm) => vm.collectionNameCtl.text = '폴더',
      ]) {
        final vm = open();
        touch(vm);
        expect(vm.isUntouchedNew, isFalse);
      }
    });

    test('공백만 적었으면 안 건드린 것', () {
      final vm = open();
      vm.titleCtl.text = '   ';
      vm.tagsCtl.text = ' ';
      expect(vm.isUntouchedNew, isTrue);
    });

    test('영상을 고르면 거짓', () async {
      final vm = open();
      await vm.setExistingFile(videoPath);
      expect(vm.isUntouchedNew, isFalse);
    });

    // 적은 것이 없는데 '적은 내용이 모두 사라져요'라고 물었다(12-29).
    test('영상만 골랐으면 나갈 때 묻지 않고, 하나라도 적으면 묻는다', () async {
      for (final touch in <void Function(_Vm)>[
        (vm) => vm.titleCtl.text = '제목',
        (vm) => vm.tagsCtl.text = '여름',
        (vm) => vm.tags.add('여름'),
        (vm) => vm.collectionNameCtl.text = '폴더',
        (vm) => vm.segmentForms.first.koCtl.text = '안녕',
        (vm) => vm.segmentForms.first.endCtl.text = '00:01.000',
      ]) {
        final vm = open();
        expect(vm.asksBeforeLeaving, isFalse);
        await vm.setExistingFile(videoPath);
        expect(vm.hasOnlyVideo, isTrue);
        expect(vm.asksBeforeLeaving, isFalse);
        touch(vm);
        expect(vm.hasOnlyVideo, isFalse);
        expect(vm.asksBeforeLeaving, isTrue);
      }
    });

    // 묻지도 남기지도 않아 적은 자막이 사라졌다(12-29).
    test('자막을 적고 영상을 지웠어도 나갈 때 묻는다', () async {
      final vm = open();
      await vm.setExistingFile(videoPath);
      vm.segmentForms.first.originalCtl.text = 'Hello';
      vm.removePicked();
      expect(vm.picked, isNull);
      expect(vm.isUntouchedNew, isFalse);
      expect(vm.asksBeforeLeaving, isTrue);
    });
  });

  group('편집', () {
    Future<int> seedClip({bool inFolder = true, bool subtitled = true}) async {
      final clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '원래 제목',
            filePath: videoPath,
            durationMs: 3000,
            collectionId: inFolder
                ? Value(await db
                    .into(db.collections)
                    .insert(CollectionsCompanion.insert(name: '폴더')))
                : const Value.absent(),
          ));
      if (!subtitled) return clipId;
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: clipId,
          startMs: 0,
          endMs: 1000,
          original: 'hi',
          pron: '',
          trans: '안녕'));
      return clipId;
    }

    test('불러온 그대로면 참, 고치면 거짓, 새 클립 판단은 늘 거짓', () async {
      final vm = open(clipId: await seedClip());
      await pumpEventQueue(times: 50);
      expect(vm.isLoadingForEdit, isFalse);
      expect(vm.titleCtl.text, '원래 제목');
      // 저장된 구간을 칸에 채운다(정리 잡 반복 912). 구간 칸을 아무도 안 봐서
      // '구간이 없으면 빈 칸 하나'를 뒤집어도 통과했다 - 그러면 고치려고 연
      // 클립의 자막이 빈 칸 하나로 보인다.
      expect([
        for (final f in vm.segmentForms)
          (f.startCtl.text, f.originalCtl.text, f.koCtl.text)
      ], [
        ('00:00.000', 'hi', '안녕')
      ]);
      expect(vm.isUntouchedNew, isFalse);
      expect(vm.isUnchangedEdit, isTrue);
      vm.segmentForms.first.koCtl.text = '안녕하세요';
      expect(vm.isUnchangedEdit, isFalse);
    });

    test('자막이 없는 클립도 열어 보기만 했으면 묻지 않는다', () async {
      final vm = open(clipId: await seedClip(subtitled: false));
      await pumpEventQueue(times: 50);
      expect(vm.isLoadingForEdit, isFalse);
      expect(vm.asksBeforeLeaving, isFalse);
      // 시각 칸이 화면에 뜨면서 빈칸을 0으로 채운다. 사람이 적은 것이 아니다.
      vm.segmentForms.single
        ..startCtl.text = '00:00.000'
        ..endCtl.text = '00:00.000';
      expect(vm.asksBeforeLeaving, isFalse);
      vm.segmentForms.single.endCtl.text = '00:01.000';
      expect(vm.asksBeforeLeaving, isTrue);
    });

    test("'추가'를 안 누른 태그만 있어도 바뀐 것이다", () async {
      final vm = open(clipId: await seedClip());
      await pumpEventQueue(times: 50);
      expect(vm.isUnchangedEdit, isTrue);
      vm.tagsCtl.text = '여름';
      expect(vm.isUnchangedEdit, isFalse);
    });

    // 앞뒤 빈칸만 붙인 칸(정리 잡 반복 884). 비교 지문은 저장할 값(`_buildFormData`)으로
    // 만든다. 위 테스트는 글자를 바꾼 경우만 봐서 제목·폴더·구간 칸의 `.trim()`을
    // 빼도 통과했다 - 그러면 빈칸만 쳐도 바뀐 것으로 보고, 저장하면 빈칸이 붙은 채 들어간다.
    test('제목·폴더·구간 칸에 앞뒤 빈칸만 붙이면 바뀐 것이 없다', () async {
      final vm = open(clipId: await seedClip());
      await pumpEventQueue(times: 50);
      expect(vm.isUnchangedEdit, isTrue);
      String pad(String v) => '  $v  ';
      vm.titleCtl.text = pad(vm.titleCtl.text);
      vm.collectionNameCtl.text = pad(vm.collectionNameCtl.text);
      final seg = vm.segmentForms.first;
      for (final c in [
        seg.startCtl,
        seg.endCtl,
        seg.originalCtl,
        seg.pronCtl,
        seg.koCtl
      ]) {
        c.text = pad(c.text);
      }
      expect(vm.isUnchangedEdit, isTrue);
    });

    // 폴더 없는 클립을 열 때(정리 잡 반복 862). 위 테스트는 폴더에 든 클립만 열어서,
    // 폴더 칸을 채우는 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 폴더 칸에
    // 'x'가 차서, 저장하면 클립이 'x'라는 폴더로 옮겨 간다.
    test('폴더 없는 클립을 열면 폴더 칸이 비어 있고, 그대로면 안 바뀐 것이다', () async {
      final vm = open(clipId: await seedClip(inFolder: false));
      await pumpEventQueue(times: 50);
      expect(vm.isLoadingForEdit, isFalse);
      expect(vm.titleCtl.text, '원래 제목');
      expect(vm.collectionNameCtl.text, '');
      expect(vm.isUnchangedEdit, isTrue);
    });

    test('불러오기가 실패하면 거짓(예전처럼 묻는다)', () async {
      final vm = open(clipId: 999);
      await pumpEventQueue(times: 50);
      expect(vm.isLoadingForEdit, isFalse);
      expect(vm.isUnchangedEdit, isFalse);
      // 칸은 비었지만 편집으로 연 화면이다. 새 클립처럼 '안 건드림'으로 보면 묻지 않고 나간다.
      expect(vm.isUntouchedNew, isFalse);
      expect(vm.toasts, isNotEmpty);
    });
  });

  test('저장 단추는 구간 칸이 바뀌어도 듣는다', () {
    final vm = open();
    var heard = 0;
    vm.saveWatchables.addListener(() => heard++);
    vm.segmentForms.first.originalCtl.text = 'Hello';
    vm.titleCtl.text = '제목';
    expect(heard, 2);
  });

  test('영상 길이는 양수일 때만', () {
    final vm = open();
    for (final (text, expected) in [
      ('', null),
      ('0', null),
      ('-5', null),
      ('abc', null),
      (' 1500 ', 1500),
    ]) {
      vm.durationCtl.text = text;
      expect(vm.videoDurationMs, expected, reason: text);
    }
  });
}
