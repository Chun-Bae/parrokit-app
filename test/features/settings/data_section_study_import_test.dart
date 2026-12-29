// 더보기 '데이터' 칸의 문장·단어 파일 불러오기가 **보는 계정**에 넣는지
// (정리 잡 반복 412).
//
// 이 칸은 로그인했으면 그 계정, 아니면 손님(`guest`)을 쓴다(`_accountId`,
// 내보내기도 같은 것을 쓴다). 반복 408에서 그 손님 기본값을 `''`로 바꿔도
// 테스트가 통과했다 - 아무도 이 길을 끝까지 안 돌렸다. 계정을 잘못 고르면
// '문장 1개를 불러왔어요'라고 하고는 내 문장에는 아무것도 없다.
//
// 파일 고르기만 가짜로 두고, 불러오기는 진짜 `importStudyData`가 한다.
//
// 실행: flutter test test/features/settings/data_section_study_import_test.dart
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/infrastructure/services/cache_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/sections/data_section.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.temp);
  final String temp;
  @override
  Future<String?> getTemporaryPath() async => temp;
}

class _Picker extends FilePicker with MockPlatformInterfaceMixin {
  String? path;
  int calls = 0;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    final picked = path;
    if (picked == null) return null;
    return FilePickerResult(
        [PlatformFile(name: 'study.json', size: 0, path: picked)]);
  }
}

class _Clips extends ChangeNotifier implements ClipProvider {
  @override
  int cachedRemoteClipCount = 0;
  @override
  int cachedRemoteStorageUsedBytes = 0;
  @override
  bool get hasGoogleDriveLinked => false;
  @override
  Future<void> refreshStorageUsage() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 읽기가 [gate]를 열 때까지 안 끝나는 서버. 불러오기를 붙잡아 둔다.
class _SlowWords implements WordCloud {
  final gate = Completer<void>();

  @override
  Future<List<MyWord>> load(String ownerId) async {
    await gate.future;
    return const [];
  }

  @override
  Future<bool> add(String ownerId, MyWord word,
          {bool allowDuplicate = false}) async =>
      true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;
  late _Picker picker;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('study_import');
    final temp = Directory('${root.path}/Caches')..createSync();
    PathProviderPlatform.instance = _Paths(temp.path);
    CacheService.instance.sizeBytes.value = null;
    picker = _Picker();
    FilePicker.platform = picker;
  });

  tearDown(() async {
    CacheService.instance.sizeBytes.value = null;
    await root.delete(recursive: true);
  });

  /// 다른 계정에서 문장 하나를 내보낸 파일.
  Future<String> studyFile(String text) async {
    await MySentenceStore.add('elsewhere', language: '영어', text: text);
    final json = await exportStudyData('elsewhere');
    final file = File('${root.path}/study.json')..writeAsStringSync(json);
    return file.path;
  }

  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 400 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(done(), isTrue, reason: '파일 일이 끝나지 않았다');
  }

  Future<void> importFile(WidgetTester tester,
      {required bool signedIn,
      String until = '불러왔어요',
      String action = 'study-import'}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget app = MaterialApp(
      theme: AppTheme.light,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(body: SingleChildScrollView(child: DataSection())),
    );
    if (signedIn) {
      app = ChangeNotifierProvider<UserProvider>.value(
          value: _User(), child: app);
    }
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
        value: _Clips(), child: app));
    // 전에는 이 칸이 뜨자마자 임시 파일을 쟀다. 그 숫자를 '저장 용량' 창으로
    // 옮겨서 여기서는 재지 않는다(군더더기 덜기, 12-28).
    await tester.pump();

    await tester.tap(find.text('문장·단어 주고받기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(action)));
    await tester.pumpAndSettle();
    if (until.isEmpty) {
      // 기다릴 글이 없으면(고르지 않고 닫음) 몇 번만 흘린다.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      return;
    }
    await settle(
        tester, () => find.textContaining(until).evaluate().isNotEmpty);
  }

  testWidgets('로그인 안 했으면 손님 문장에 넣는다', (tester) async {
    picker.path = await tester.runAsync(() => studyFile('From file'));
    await importFile(tester, signedIn: false);

    expect(find.text('문장 1개를 불러왔어요.'), findsOneWidget);
    final guest = await tester.runAsync(() => MySentenceStore.load('guest'));
    expect(guest!.map((s) => s.text), ['From file']);
  });

  testWidgets('로그인했으면 그 계정에 넣고 손님 몫은 그대로다', (tester) async {
    picker.path = await tester.runAsync(() => studyFile('From file'));
    await importFile(tester, signedIn: true);

    final mine = await tester.runAsync(() => MySentenceStore.load('me'));
    expect(mine!.map((s) => s.text), ['From file']);
    final guest = await tester.runAsync(() => MySentenceStore.load('guest'));
    expect(guest, isEmpty);
  });

  // 많이 든 파일은 몇 초가 걸린다. 그동안 화면에 아무 표시가 없어서 안 눌린
  // 줄 알았다(손님 눈 목록 3 '더', 12-24 에뮬레이터).
  testWidgets('불러오는 동안 돌아가는 표시를 띄우고, 끝나면 치운다', (tester) async {
    final cloud = _SlowWords();
    MyWordStore.cloud = cloud;
    addTearDown(() => MyWordStore.cloud = null);
    final file = File('${root.path}/words.json')
      ..writeAsStringSync(
          '{"version":1,"words":[{"language":"영어","word":"slow"}]}');
    picker.path = file.path;
    const busy = ValueKey('data-file-busy');

    await importFile(tester, signedIn: true, until: '');
    await settle(tester, () => find.byKey(busy).evaluate().isNotEmpty);
    expect(find.textContaining('불러왔어요'), findsNothing);

    cloud.gate.complete();
    await settle(
        tester, () => find.textContaining('불러왔어요').evaluate().isNotEmpty);
    expect(find.byKey(busy), findsNothing);
    expect(find.text('단어 1개를 불러왔어요.'), findsOneWidget);
  });

  testWidgets('못 읽는 파일이어도 돌아가는 표시가 남지 않는다', (tester) async {
    final file = File('${root.path}/other.json')
      ..writeAsStringSync('{"hello": "world"}');
    picker.path = file.path;
    await importFile(tester,
        signedIn: false, until: studyFileUnreadableMessage);
    await tester.pump();
    expect(find.byKey(const ValueKey('data-file-busy')), findsNothing);
  });

  // 불러오기가 안 될 때(정리 잡 반복 478). 엉뚱한 파일이면 다시 해도 같으니
  // 까닭을 그대로 알리고, 그 밖의 실패는 다시 해 보라고 한다.
  group('불러오지 못할 때', () {
    testWidgets('문장·단어가 없는 파일이면 그 까닭을 알리고 아무것도 안 넣는다', (tester) async {
      final file = File('${root.path}/other.json')
        ..writeAsStringSync('{"hello": "world"}');
      picker.path = file.path;
      await importFile(tester,
          signedIn: false, until: studyFileUnreadableMessage);

      expect(find.text(studyFileUnreadableMessage), findsOneWidget);
      final guest = await tester.runAsync(() => MySentenceStore.load('guest'));
      expect(guest, isEmpty);
    });

    testWidgets('파일을 못 읽으면(없어짐 등) 다시 해 보라고 한다', (tester) async {
      picker.path = '${root.path}/gone.json';
      await importFile(tester, signedIn: false, until: '불러오지 못했어요');
      expect(find.text('문장·단어를 불러오지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(find.text(studyFileUnreadableMessage), findsNothing);
    });

    testWidgets('고르지 않고 닫으면 아무 말도 하지 않는다', (tester) async {
      picker.path = null;
      await importFile(tester, signedIn: false, until: '');
      expect(find.textContaining('불러왔어요'), findsNothing);
      expect(find.textContaining('불러오지 못했어요'), findsNothing);
      expect(find.text(studyFileUnreadableMessage), findsNothing);
    });
  });

  // 파일로 내보내기(정리 잡 반복 479). 임시 폴더에 문장·단어 파일을 쓰고
  // 공유 창에 넘긴다. 공유 창은 채널을 가로채 받은 것만 적는다.
  group('파일로 내보내기', () {
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    late List<Map<Object?, Object?>> shared;
    late bool shareFails;

    setUp(() {
      shared = [];
      shareFails = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(share, (call) async {
        if (shareFails) throw PlatformException(code: 'busy');
        shared.add(call.arguments as Map<Object?, Object?>);
        return 'dev.fluttercommunity.plus/share/success';
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(share, null));

    testWidgets('보는 계정의 문장을 파일로 써서 공유 창에 넘긴다(다시 불러올 수 있는 꼴)', (tester) async {
      await tester.runAsync(
          () => MySentenceStore.add('me', language: '영어', text: 'Export me'));
      await importFile(tester,
          signedIn: true, until: '', action: 'study-export');
      // 파일 쓰기·공유는 진짜 비동기라 시간이 아니라 끝났는지를 보고 기다린다.
      // 정해진 50ms만 기다렸더니 전체를 돌릴 때(부하) 가끔 못 미쳤다(반복 483).
      await settle(tester, () => shared.isNotEmpty);

      expect(shared, hasLength(1));
      expect(shared.single['title'], 'Parrokit 문장·단어');
      expect(shared.single['originWidth'], greaterThan(0), reason: '아이패드');
      final path = (shared.single['paths'] as List).single as String;
      expect(path, startsWith('${root.path}/Caches/'));
      // 그 파일을 다른 계정에 불러오면 같은 문장이 들어온다.
      final count = await tester.runAsync(() async =>
          importStudyData('other', await File(path).readAsString()));
      expect(count!.sentences, 1);
      final other = await tester.runAsync(() => MySentenceStore.load('other'));
      expect(other!.map((s) => s.text), ['Export me']);
    });

    testWidgets('공유 창을 못 열면 다시 해 보라고 알린다', (tester) async {
      shareFails = true;
      await importFile(tester,
          signedIn: true, until: '내보내지 못했어요', action: 'study-export');
      expect(find.text('문장·단어를 내보내지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    });
  });

  // 주고받기 창을 아무것도 안 고르고 닫으면 아무 일도 없다. 기존 테스트는
  // 늘 한 줄을 골라서 `choice == null || !mounted`를 `&&`로 바꿔도 통과했다
  // (정리 잡 반복 660) - 그러면 닫기만 해도 '불러오기'로 넘어가 파일 고르기가 뜬다.
  testWidgets('주고받기 창을 고르지 않고 닫으면 파일 고르기를 띄우지 않는다', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: _Clips(),
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: SingleChildScrollView(child: DataSection())),
      ),
    ));
    // 전에는 이 칸이 뜨자마자 임시 파일을 쟀다. 그 숫자를 '저장 용량' 창으로
    // 옮겨서 여기서는 재지 않는다(군더더기 덜기, 12-28).
    await tester.pump();

    await tester.tap(find.text('문장·단어 주고받기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-import')), findsOneWidget);
    await tester.tapAt(const Offset(400, 20));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('study-import')), findsNothing);
    expect(picker.calls, 0);
  });
}
