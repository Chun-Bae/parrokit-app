// AI 영상 만들기 화면의 상태(정리 잡 반복 219, 커버리지 0%였던 파일 묶기).
//
// `video_provider.dart`는 166줄 중 0줄이 테스트에서 돌았다. 패롯이 걸린 길이다:
// - 모자라면 서버를 **부르지 않는다**(경계: 딱 맞으면 부른다)
// - 시작이 실패하면 에러 글과 함께 만드는 중을 끈다
// - 5초마다 상태를 묻고, 끝나면(성공·실패·조회 실패) **묻기를 멈춘다**
// - 화면을 떠나면(dispose) 묻기를 멈춘다
// - 1080p는 8초로 묶인다
//
// 쓰는 use case는 생성자로 받으므로 가짜 저장소를 끼운다.
//
// 실행: flutter test test/features/content-studio/video/video_provider_test.dart
import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';
import 'package:parrokit/features/content-studio/video/domain/repositories/video_generation_repository.dart';
import 'package:parrokit/features/content-studio/video/domain/usecases/check_video_operation_usecase.dart';
import 'package:parrokit/features/content-studio/video/domain/usecases/generate_video_usecase.dart';
import 'package:parrokit/features/content-studio/video/domain/usecases/list_recent_video_generations_usecase.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Wallet implements UserProvider {
  _Wallet(this.coins);
  @override
  int coins;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements VideoGenerationRepository {
  final generateCalls = <String>[];
  int checks = 0;
  int lists = 0;
  Object? generateError;

  /// 상태 조회가 차례로 돌려줄 답. 비면 '아직'.
  final answers = <Object>[];
  List<VideoGenerationRecord> recent = const [];

  @override
  Future<String> generateVideo({
    required String dialogue,
    required String scenePrompt,
    required String ratio,
    int duration = 5,
    String model = veo31LiteModelId,
    String resolution = '720p',
    bool debug = false,
  }) async {
    generateCalls
        .add('$dialogue|$scenePrompt|$ratio|$duration|$model|$resolution');
    if (generateError != null) throw generateError!;
    return 'op/1';
  }

  @override
  Future<Map<String, dynamic>> checkVideoOperation(String operationName) async {
    checks++;
    if (answers.isEmpty) return {'done': false};
    final next = answers.removeAt(0);
    if (next is Map<String, dynamic>) return next;
    throw next;
  }

  @override
  Future<List<VideoGenerationRecord>> listRecentVideoGenerations() async {
    lists++;
    return recent;
  }
}

VideoGenerationRecord _record({DateTime? expiresAt}) => VideoGenerationRecord(
      uid: 'someone',
      generationId: 'g1',
      prompt: 'p',
      modelId: veo31LiteModelId,
      aspectRatio: '16:9',
      durationSeconds: 5,
      status: 'done',
      videoUrl: 'https://v/1.mp4',
      createdAt: null,
      updatedAt: null,
      expiresAt: expiresAt,
      ttlHours: null,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repo repo;
  late _Wallet wallet;
  late VideoProvider vp;

  VideoProvider make() => VideoProvider(
        userProvider: wallet,
        generateUseCase: GenerateVideoUseCase(repo),
        checkOperationUseCase: CheckVideoOperationUseCase(repo),
        listRecentUseCase: ListRecentVideoGenerationsUseCase(repo),
      );

  setUp(() {
    repo = _Repo();
    wallet = _Wallet(10000);
    vp = make();
  });

  group('입력', () {
    test('대사는 100자에서 자른다', () {
      vp.updateDialogue('가' * 101);
      expect(vp.dialogue.length, VideoProvider.dialogueMaxLength);
      vp.updateDialogue('가' * 100);
      expect(vp.dialogue.length, 100);
    });

    test('1080p는 8초로 묶이고 길이를 못 바꾼다, 720p로 돌아오면 풀린다', () {
      vp.updateResolution(veo31Resolution1080p);
      expect(vp.duration, 8);
      expect(vp.isDurationLocked, isTrue);
      vp.updateDuration(4);
      expect(vp.duration, 8);
      vp.updateResolution(veo31Resolution720p);
      expect(vp.isDurationLocked, isFalse);
      vp.updateDuration(4);
      expect(vp.duration, 4);
    });

    test('예상 패롯은 모델·길이·해상도로 센다', () {
      vp.updateModel(veo31FastModelId);
      vp.updateDuration(6);
      expect(
          vp.estimatedCost,
          veo31GenerationCost(
              modelId: veo31FastModelId,
              durationSeconds: 6,
              resolution: veo31Resolution720p));
    });
  });

  // 만들기 단추와 만들기 첫 줄이 같은 판단을 쓴다(정리 잡 반복 893).
  group('적은 것이 있는지', () {
    test('대사나 장면 중 하나라도 글자가 있어야 참이다', () {
      expect(vp.hasPrompt, isFalse);
      vp.updateDialogue('  ');
      vp.updateScenePrompt('\n ');
      expect(vp.hasPrompt, isFalse);
      vp.updateDialogue(' 안녕 ');
      expect(vp.hasPrompt, isTrue);
      vp.updateDialogue('');
      vp.updateScenePrompt('바다');
      expect(vp.hasPrompt, isTrue);
    });

    test('만들기 단추도 같은 판단으로 켜고 끈다', () {
      final screen = File(
              'lib/features/content-studio/video/presentation/video_screen.dart')
          .readAsStringSync();
      expect(screen, contains('provider.isGenerating || !provider.hasPrompt'));
      expect(screen, isNot(contains('provider.dialogue.trim()')));
      expect(screen, isNot(contains('provider.scenePrompt.trim()')));
    });
  });

  // 손님 눈 목록 30 '주2'(12-26): 영상 하나에 몇 분 걸리는데 기다리다 화면이 꺼졌다.
  test('만드는 동안 화면을 켜 두고, 다 되거나 화면을 떠나면 놓는다', () {
    addTearDown(KeepScreenOn.reset);
    fakeAsync((async) {
      vp.updateDialogue('안녕');
      expect(KeepScreenOn.heldBy(vp), isFalse);
      repo.answers.addAll([
        {'done': false},
        {'done': true, 'videoUri': 'https://v/1.mp4'},
      ]);
      unawaited(vp.generateVideo());
      async.elapse(const Duration(seconds: 6));
      expect(KeepScreenOn.heldBy(vp), isTrue);
      async.elapse(const Duration(seconds: 6));
      expect(vp.isGenerating, isFalse);
      expect(KeepScreenOn.heldBy(vp), isFalse);

      unawaited(vp.generateVideo());
      async.elapse(const Duration(seconds: 1));
      expect(KeepScreenOn.heldBy(vp), isTrue);
      vp.dispose();
      expect(KeepScreenOn.heldBy(vp), isFalse);
    });
  });

  group('만들기 시작', () {
    test('대사도 장면도 비었으면 아무것도 안 한다', () async {
      vp.updateDialogue('   ');
      await vp.generateVideo();
      expect(repo.generateCalls, isEmpty);
      expect(vp.isGenerating, isFalse);
    });

    // 패롯이 넉넉할 때(정리 잡 반복 892). 위 테스트는 패롯이 0이라 빈칸 검사를 빼도
    // 패롯 검사에서 돌아섰다 - 그러면 빈칸만 적고 눌러도 만드는 중이 켜졌다가 뒤의
    // 검사에 막혀 에러 글이 뜬다.
    test('패롯이 넉넉해도 대사·장면이 빈칸뿐이면 부르지 않는다', () async {
      wallet.coins = vp.estimatedCost * 10;
      vp.updateDialogue('   ');
      vp.updateScenePrompt('  ');
      await vp.generateVideo();
      expect(repo.generateCalls, isEmpty);
      expect(vp.isGenerating, isFalse);
      // 뒤의 검사(`VideoValidator`)가 막아도 그때는 에러 글이 뜬다. 여기서 조용히
      // 돌아서야 한다.
      expect(vp.errorMessage, isNull);
    });

    test('패롯이 모자라면 서버를 부르지 않는다', () async {
      vp.updateDialogue('안녕');
      wallet.coins = vp.estimatedCost - 1;
      await vp.generateVideo();
      expect(repo.generateCalls, isEmpty);
      expect(vp.isGenerating, isFalse);
    });

    test('패롯이 딱 맞으면 고른 값 그대로 부르고 만드는 중이 된다', () {
      fakeAsync((async) {
        vp.updateDialogue('안녕');
        vp.updateScenePrompt('바다');
        vp.updateRatio('9:16');
        wallet.coins = vp.estimatedCost;
        vp.generateVideo();
        async.flushMicrotasks();
        expect(repo.generateCalls,
            ['안녕|바다|9:16|5|$veo31LiteModelId|$veo31Resolution720p']);
        expect(vp.isGenerating, isTrue);
        vp.dispose();
      });
    });

    test('시작이 실패하면 돌려준다는 글을 보이고 만드는 중을 끈다', () async {
      vp.updateDialogue('안녕');
      repo.generateError = Exception('INTERNAL model veo-3.1 404');
      await vp.generateVideo();
      expect(vp.isGenerating, isFalse);
      expect(vp.errorMessage, contains('돌려드려요'));
      expect(vp.errorMessage, isNot(contains('veo')), reason: '영어 원문은 안 보인다');
    });
  });

  group('상태 묻기', () {
    void start(FakeAsync async) {
      vp.updateDialogue('안녕');
      vp.generateVideo();
      async.flushMicrotasks();
    }

    test('5초마다 묻고, 끝나면 영상을 걸고 최근 목록을 부르고 묻기를 멈춘다', () {
      fakeAsync((async) {
        repo.answers.addAll([
          {'done': false},
          {'done': true, 'videoUri': 'https://v/new.mp4'},
        ]);
        start(async);
        async.elapse(const Duration(seconds: 4));
        expect(repo.checks, 0);
        async.elapse(const Duration(seconds: 1));
        expect(repo.checks, 1);
        expect(vp.isGenerating, isTrue);
        async.elapse(const Duration(seconds: 5));
        expect(repo.checks, 2);
        expect(vp.generatedFilePath, 'https://v/new.mp4');
        expect(vp.isGenerating, isFalse);
        expect(repo.lists, 1);
        async.elapse(const Duration(seconds: 30));
        expect(repo.checks, 2, reason: '끝나면 더 묻지 않는다');
        vp.dispose();
      });
    });

    test('끝났는데 에러면 돌려준다는 글을 보이고 영상은 없다', () {
      fakeAsync((async) {
        repo.answers.add({'done': true, 'error': 'blocked'});
        start(async);
        async.elapse(const Duration(seconds: 5));
        expect(vp.isGenerating, isFalse);
        expect(vp.generatedFilePath, isNull);
        expect(vp.errorMessage, contains('돌려드려요'));
        expect(repo.lists, 0);
        async.elapse(const Duration(seconds: 30));
        expect(repo.checks, 1);
        vp.dispose();
      });
    });

    test('묻기가 실패하면 최근 영상을 보라고 하고 멈춘다', () {
      fakeAsync((async) {
        repo.answers.add(Exception('socket closed'));
        start(async);
        async.elapse(const Duration(seconds: 5));
        expect(vp.isGenerating, isFalse);
        expect(vp.errorMessage, contains('최근 영상'));
        async.elapse(const Duration(seconds: 30));
        expect(repo.checks, 1);
        vp.dispose();
      });
    });

    test('화면을 떠나면 더 묻지 않는다', () {
      fakeAsync((async) {
        start(async);
        async.elapse(const Duration(seconds: 5));
        expect(repo.checks, 1);
        vp.dispose();
        async.elapse(const Duration(seconds: 30));
        expect(repo.checks, 1);
      });
    });
  });

  group('최근 영상', () {
    test('지워질 날짜가 있는 것이 있으면 1초마다 다시 그린다', () {
      fakeAsync((async) {
        repo.recent = [_record(expiresAt: DateTime(2030))];
        var redraws = 0;
        vp.addListener(() => redraws++);
        vp.loadRecentVideos();
        async.flushMicrotasks();
        expect(vp.recentVideos, hasLength(1));
        redraws = 0;
        async.elapse(const Duration(seconds: 3));
        expect(redraws, 3);
        vp.dispose();
        async.elapse(const Duration(seconds: 3));
        expect(redraws, 3, reason: '떠난 뒤에는 멈춘다');
      });
    });

    test('지워질 날짜가 없으면 다시 그리지 않고, 다시 불러 없어지면 멈춘다', () {
      fakeAsync((async) {
        repo.recent = [_record(expiresAt: DateTime(2030))];
        vp.loadRecentVideos();
        async.flushMicrotasks();
        repo.recent = [_record()];
        vp.loadRecentVideos();
        async.flushMicrotasks();
        var redraws = 0;
        vp.addListener(() => redraws++);
        async.elapse(const Duration(seconds: 3));
        expect(redraws, 0);
        vp.dispose();
      });
    });
  });

  group('자막 편집기로 보낼 영상', () {
    test('없거나 data: 주소면 null, 기기 경로는 그대로', () async {
      expect(await vp.prepareGeneratedVideoForCaptioning(), isNull);
      vp.showSavedVideo('data:video/mp4;base64,AAAA');
      expect(await vp.prepareGeneratedVideoForCaptioning(), isNull);
      vp.showSavedVideo('/var/a.mp4');
      expect(await vp.prepareGeneratedVideoForCaptioning(), '/var/a.mp4');
      vp.showSavedVideo('file:///var/b%20c.mp4');
      expect(await vp.prepareGeneratedVideoForCaptioning(), '/var/b c.mp4');
    });

    test('내려받기가 실패하면 null과 에러 글, 준비 중은 꺼진다', () async {
      // 테스트 바인딩의 HttpClient는 모든 요청에 400을 돌려준다.
      vp.showSavedVideo('https://v/remote.mp4');
      final states = <bool>[];
      vp.addListener(() => states.add(vp.isExportingForCaptioning));
      expect(await vp.prepareGeneratedVideoForCaptioning(), isNull);
      expect(vp.errorMessage, contains('자막 편집기'));
      expect(states.first, isTrue);
      expect(vp.isExportingForCaptioning, isFalse);
    });

    // 받다 끊기면 반쯤 쓰인 파일을 지운다(정리 잡 반복 932). 위 실패 테스트는 400으로
    // 파일을 만들기 전에 끝나서, 끊긴 뒤 지우는 줄(`partialFile.delete()`)을 빼도
    // 통과했다 - 빠지면 **끊길 때마다 반쯤 받은 mp4가 임시 폴더에 쌓인다.**
    test('받다 끊기면 반쯤 받은 파일을 임시 폴더에 남기지 않는다', () async {
      final tmp = await Directory.systemTemp.createTemp('vp_partial');
      addTearDown(() => tmp.delete(recursive: true));
      final before = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPaths(tmp.path);
      addTearDown(() => PathProviderPlatform.instance = before);

      // 머리와 앞부분만 보내고 연결을 끊는 서버.
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        req.response.contentLength = 1 << 20;
        final socket = await req.response.detachSocket();
        socket.add(List.filled(4096, 1));
        await socket.flush();
        socket.destroy();
      });

      final result = await HttpOverrides.runZoned(() async {
        vp.showSavedVideo('http://127.0.0.1:${server.port}/v.mp4');
        return vp.prepareGeneratedVideoForCaptioning();
      }, createHttpClient: (c) => _RealHttp().createHttpClient(c));

      expect(result, isNull);
      expect(vp.errorMessage, contains('자막 편집기'));
      expect(tmp.listSync(), isEmpty);
    });
  });
}

class _RealHttp extends HttpOverrides {}

class _TempPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _TempPaths(this.tmp);
  final String tmp;
  @override
  Future<String?> getTemporaryPath() async => tmp;
}
