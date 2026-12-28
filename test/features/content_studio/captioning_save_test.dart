// 자막 편집기의 저장(정리 잡 반복 255).
//
// `CaptioningProvider.save()`는 클립을 DB에 넣는 자리인데 테스트에서 돌지 않았다.
// 깨지면 저장을 눌렀는데 아무 일도 없거나, 실패했는데 닫혀 버린다.
//
// - 영상을 안 골랐으면 알리고 아무것도 안 넣는다
// - 영상 준비(mp3 → mp4)에 실패하면 알리고 멈춘다
// - 칸이 모자라면 검사 말을 알리고 안 넣는다
// - 넣으면 클립·구간이 DB에 들어가고 '저장 완료!', 성공 상태로 닫힌다
// - 넣다 실패하면 사람 말로 알리고 오류 상태로 남는다(닫지 않는다)
//
// 실행: flutter test test/features/content_studio/captioning_save_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/models/edit_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../support/delete_busy_folder.dart';

class _Wallet extends Fake implements UserProvider {
  @override
  AppUser? get currentUser => null;
}

/// 값의 **정적** 타입. 받는 쪽이 dynamic이면 확장이 안 붙어 실행 중에 넘어진다.
extension<T> on T {
  Type get staticType => T;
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
    super.initialSegment,
  });
  final toasts = <String>[];
  @override
  void showToast(String msg) => toasts.add(msg);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late _Vm vm;
  late String videoPath;
  var dbClosed = false;

  setUp(() async {
    dbClosed = false;
    root = Directory.systemTemp.createTempSync('caption_save');
    PathProviderPlatform.instance = _Paths(root);
    videoPath = '${root.path}/v.mp4';
    File(videoPath).writeAsBytesSync([0, 1, 2]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.justsoft.xyz/video_thumbnail'),
            (_) async => null);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    vm = _Vm(
      // 로그인 안 한 사람으로. 안 주면 Firebase 인증을 읽어 테스트에서 넘어진다.
      clipProvider: ClipProvider(db, currentUid: () => null),
      userProvider: _Wallet(),
    );
  });

  tearDown(() async {
    await pumpEventQueue();
    vm.dispose();
    if (!dbClosed) await db.close();
    await deleteBusyFolder(root);
  });

  /// 저장할 수 있게 다 채운다.
  Future<void> fill({String path = '', String title = '첫 클립'}) async {
    await vm.setExistingFile(path.isEmpty ? videoPath : path);
    vm.durationCtl.text = '5000';
    vm.titleCtl.text = title;
    vm.collectionNameCtl.text = '여행';
    vm.setSegmentAt(0,
        start: '00:00.000',
        end: '00:02.000',
        original: 'Hello',
        pron: '헬로',
        ko: '안녕');
  }

  Future<List<Clip>> clips() => db.select(db.clips).get();

  test('영상을 안 골랐으면 알리고 아무것도 안 넣는다', () async {
    await vm.save();
    expect(vm.toasts, [ClipValidator.noFileMessage]);
    expect(await clips(), isEmpty);
    expect(vm.saveState, EditSaveState.idle);
    expect(vm.saveBlockedReason, ClipValidator.noFileMessage);
  });

  test('영상 준비(mp3 → mp4)에 실패하면 알리고 멈춘다', () async {
    final audio = '${root.path}/a.mp3';
    File(audio).writeAsBytesSync([0]);
    await fill(path: audio);
    await vm.save();
    expect(vm.toasts.last, contains('영상을 준비하지 못했어요'));
    expect(await clips(), isEmpty);
    expect(vm.shouldClose, isFalse);
  });

  test('구간 탓에 막히면 어느 구간인지 알려 준다', () async {
    await fill();
    expect(vm.saveBlockedSegment, isNull);
    vm.addSegment();
    vm.segmentForms[1].originalCtl.text = 'Bye';
    expect(vm.saveBlockedReason, contains('구간 2'));
    expect(vm.saveBlockedSegment, 1);
  });

  // '+ 추가'를 한 번 더 누르면 빈 구간이 남아, 지울 때까지 저장이 막혔다
  // (손님 눈 목록 34 '디2', 12-26).
  test('글도 끝도 안 넣은 빈 구간은 막지 않고 빼고 저장한다', () async {
    await fill();
    vm.addSegment();
    vm.setSegmentAt(1,
        start: '00:03.000',
        end: '00:04.000',
        original: 'Bye',
        pron: '',
        ko: '잘 가');
    vm.addSegment();
    expect(vm.saveBlockedReason, isNull);
    await vm.save();
    final segs = await db.select(db.segments).get();
    expect(segs.map((s) => s.original), ['Hello', 'Bye']);
  });

  test('시각까지 넣고 글만 안 적은 구간은 알려 준다', () async {
    await fill();
    vm.addSegment();
    vm.segmentForms[1].endCtl.text = '00:04.000';
    expect(vm.saveBlockedReason, '구간 2: 원문과 해석을 적어 주세요.');
  });

  test('글은 다 적고 끝을 안 찍었으면 끝을 넣으라고 한다', () async {
    await fill();
    for (final end in ['', '00:00.000']) {
      vm.segmentForms[0].endCtl.text = end;
      expect(vm.saveBlockedReason, '구간 1: 끝나는 시각(B)을 넣어 주세요.');
    }
  });

  test('넣을 수 있는 길이를 넘으면 저장을 누르기 전에 알린다', () async {
    await fill(title: '');
    vm.durationCtl.text = '${ClipValidator.maxDurationMs + 1}';
    expect(vm.saveBlockedReason, ClipValidator.tooLongMessage());
  });

  test('칸이 모자라면 검사 말을 알리고 안 넣는다', () async {
    await fill(title: '  ');
    await vm.save();
    expect(vm.toasts.single, ClipValidator.noTitleMessage);
    expect(await clips(), isEmpty);
    expect(vm.saveState, EditSaveState.idle);
  });

  test('넣으면 클립·구간이 DB에, 저장 완료로 닫힌다', () async {
    await fill();
    expect(vm.saveBlockedReason, isNull);
    await vm.save();

    final saved = (await clips()).single;
    expect(saved.title, '첫 클립');
    expect(saved.durationMs, 5000);
    final segs = await db.select(db.segments).get();
    expect(segs.map((s) => (s.startMs, s.endMs, s.original, s.trans)),
        [(0, 2000, 'Hello', '안녕')]);
    final folder = await db.collectionsDao.findById(saved.collectionId!);
    expect(folder?.name, '여행');

    expect(vm.toasts.last, '저장 완료!');
    expect(vm.saveState, EditSaveState.success);
    expect(vm.isSaving, isFalse);
    expect(vm.shouldClose, isTrue);
    expect(vm.closeResult, isTrue);
    // 닫을 때 돌려주는 값은 bool?로 적는다(반복 451). dynamic이면 여기서 넘어진다.
    expect(vm.closeResult.staticType.toString(), 'bool?');
  });

  // 적어 두고 '추가'를 안 누른 태그가 말없이 빠졌다(손님 눈 목록 39 '라3').
  test("'추가'를 안 누른 태그도 함께 저장한다", () async {
    await fill();
    vm.addTag('여행');
    vm.tagsCtl.text = '#가족, 여행';
    await vm.save();
    expect(vm.toasts.last, '저장 완료!');
    final names = [for (final t in await db.select(db.tags).get()) t.name];
    expect(names..sort(), ['가족', '여행']);
    expect(await db.select(db.clipTags).get(), hasLength(2));
  });

  // 5분 영상에 자막 100줄(손님 눈 목록 29 '무2', 12-26). 저장하고, 다시 열어
  // 가운데 줄 하나를 고쳐 또 저장해도 줄이 빠지거나 섞이지 않는다.
  test('자막 100줄도 그대로 저장되고, 다시 열어 고칠 수 있다', () async {
    String at(int ms) =>
        '${'${ms ~/ 60000}'.padLeft(2, '0')}:${'${ms ~/ 1000 % 60}'.padLeft(2, '0')}.000';
    await fill();
    vm.durationCtl.text = '${ClipValidator.maxDurationMs}';
    vm.ensureSegmentFormsLength(100);
    for (var i = 0; i < 100; i++) {
      vm.setSegmentAt(i,
          start: at(i * 3000),
          end: at(i * 3000 + 2000),
          original: 'line ${i + 1}',
          pron: '',
          ko: '줄 ${i + 1}');
    }
    final watch = Stopwatch()..start();
    expect(vm.saveBlockedReason, isNull);
    await vm.save();
    expect(vm.toasts.last, '저장 완료!');
    final id = (await clips()).single.id;

    final again = _Vm(
      clipProvider: ClipProvider(db, currentUid: () => null),
      userProvider: _Wallet(),
      clipId: id,
      initialSegment: 57,
    );
    addTearDown(again.dispose);
    // 줄을 채운 뒤에 영상을 붙인다. 다 불러올 때까지 기다린다(화면도 그동안은
    // 덮어 둔다). 줄만 보고 저장하면 컴퓨터가 바쁠 때 영상이 아직 없었다.
    for (var i = 0;
        i < 500 && (again.segmentForms.length < 100 || again.isLoadingForEdit);
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(again.segmentForms, hasLength(100));
    expect(again.segmentToShow.value, 57);
    again.segmentForms[57].koCtl.text = '고친 줄';
    await again.save();
    expect(again.toasts.last, '저장했어요.');

    final segs = await (db.select(db.segments)
          ..orderBy([(t) => OrderingTerm.asc(t.startMs)]))
        .get();
    expect(segs.map((s) => s.original),
        [for (var i = 1; i <= 100; i++) 'line $i']);
    expect(segs[57].trans, '고친 줄');
    expect(segs[56].trans, '줄 57');
    // 느려지면 알아챌 만큼만 넉넉하게 본다.
    expect(watch.elapsed, lessThan(const Duration(seconds: 8)));
  });

  // 옮긴 뒤 어디로 갔는지 말하지 않았다(손님 눈 목록 38 '헤2').
  test('다시 열어 폴더를 바꾸면 어디로 옮겼는지 말한다', () async {
    await fill();
    await vm.save();
    final id = (await clips()).single.id;
    final again = _Vm(
      clipProvider: ClipProvider(db, currentUid: () => null),
      userProvider: _Wallet(),
      clipId: id,
    );
    addTearDown(again.dispose);
    for (var i = 0;
        i < 500 && (again.titleCtl.text.isEmpty || again.isLoadingForEdit);
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    again.collectionNameCtl.text = '여행/일본';
    await again.save();
    expect(again.toasts.last, "'일본' 폴더로 옮겼어요.");
    final names = [for (final c in await db.collectionsDao.fetchAll()) c.name];
    expect(names, unorderedEquals(['여행', '여행/일본']));
  });

  test('넣다 실패하면 알리고 오류 상태로 남는다(닫지 않는다)', () async {
    await fill();
    await db.close();
    dbClosed = true;
    await vm.save();
    expect(vm.toasts.last, '저장하지 못했어요. 잠시 뒤 다시 시도해 주세요.');
    expect(vm.saveState, EditSaveState.error);
    expect(vm.isSaving, isFalse);
    expect(vm.shouldClose, isFalse);
    expect(vm.closeResult, isNull, reason: '닫지 않으면 돌려줄 값도 없다');
  });

  // 편집으로 열었는데 영상 파일이 없어졌을 때(정리 잡 반복 489). 고른 영상으로
  // 치지 않고 '불러오는 중'도 풀고 까닭을 알린다. 깨지면 없는 파일을 고른
  // 것처럼 남아 저장하다 넘어지거나, 빙글이가 영영 돈다.
  test('예전 영상 파일이 없으면 고르지 않고 알린다', () async {
    await vm.setExistingFile('${root.path}/gone.mp4');
    expect(vm.picked, isNull);
    expect(vm.isVideoLoading, isFalse);
    expect(vm.toasts, ['영상 파일이 없어요. 다시 골라 주세요.']);
  });

  test('문서 폴더 기준 상대 경로도 그 아래에서 찾는다', () async {
    File('${root.path}/media/old.mp4')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0, 1]);
    await vm.setExistingFile('media/old.mp4');
    expect(vm.picked?.path, '${root.path}/media/old.mp4');
    expect(vm.picked?.name, 'old.mp4');
    expect(vm.isVideoLoading, isFalse);
  });

  // 이 폰을 같이 쓰는 다른 계정의 폴더 이름이 고르기 창에 떴다(12-29).
  test('폴더 고르기에는 보관함에 보이는 폴더만 온다', () async {
    await pumpEventQueue();
    await db.collectionsDao.findOrCreate('여행', 'local');
    final theirs = await db.collectionsDao.findOrCreate('엄마 여행', 'server');
    await db.into(db.clips).insert(ClipsCompanion.insert(
        title: 'c',
        filePath: '',
        durationMs: 1000,
        collectionId: Value(theirs.id),
        storageMode: const Value('server'),
        ownerScope: const Value('app_account'),
        ownerKey: const Value('mom')));

    await vm.loadCollectionNames();

    expect(vm.allCollectionNames, ['여행']);
  });

  // 폴더 목록을 못 읽어도 새 폴더는 만들 수 있다고 알린다. 이 알림도 이제
  // provider의 showToast로 간다(반복 489 전에는 전역으로 바로 가 못 잡았다).
  test('폴더 목록을 못 읽으면 새 폴더는 만들 수 있다고 알린다', () async {
    // 만들 때 한 번 읽는 것이 먼저 끝나게 둔다.
    await pumpEventQueue();
    expect(vm.toasts, isEmpty);
    await db.close();
    dbClosed = true;
    await vm.loadCollectionNames();
    expect(vm.toasts, ['폴더 목록을 불러오지 못했어요. 새 폴더는 만들 수 있어요.']);
  });
}
