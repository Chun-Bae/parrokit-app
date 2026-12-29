// 자동 자막(startStt): 패롯을 먼저 보고, 초안을 칸에 채우고, 상태를 돌려놓는다(정리 잡 반복 227).
//
// `captioning_provider.dart`의 자동 자막 길은 서버(Whisper) 서비스를 안에서 만들어 테스트에서
// 돌 수 없었다. 반복 227에서 `generateDraftByEngine`을 받게 했다(안 주면 그대로).
//
// 묶는 약속:
// - 영상이 없으면 '먼저 골라 주세요', 길이를 모르면 오류 상태 — 둘 다 서버를 안 부른다
// - 패롯: 10초마다 1(올림), 모자라면 서버를 안 부르고 처음 상태로, **딱 맞으면 부른다**
// - 진행이 오면 '번역 중'으로, 초안은 구간 칸에 그대로 채우고, 끝나면 2초 뒤 처음 상태로
// - 완료 글은 깎은 패롯과 빈 해석을 함께 말한다
// - 실패 글: 서버 안내·ArgumentError 말은 그대로, 나머지는 뭉뚱그림
//
// 실행: flutter test test/features/content_studio/captioning_auto_caption_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/asr_engine.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
import 'package:parrokit/features/content-studio/captioning/data/ports/caption_draft_port.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/remote_caption_draft_service.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/video_meta_service.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/extract_duration_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/generate_draft_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/clip_form_data.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/models/edit_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../support/delete_busy_folder.dart';

class _Wallet extends Fake implements UserProvider {
  _Wallet(this.coins);
  @override
  AppUser? get currentUser => null;
  @override
  int coins;
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final Directory root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;
  @override
  Future<String?> getTemporaryPath() async => root.path;
}

class _Draft implements CaptionDraftGenerator {
  final calls = <String>[];
  Object? failWith;
  DraftResult result = const DraftResult(segments: [], coinCost: 0);
  List<(int, int)> progress = const [];

  @override
  Future<DraftResult> generate({
    required String filePath,
    required int durationMs,
    void Function(int current, int total, String message)? onProgress,
  }) async {
    calls.add('$filePath $durationMs');
    for (final (c, t) in progress) {
      onProgress?.call(c, t, '번역 중');
    }
    if (failWith != null) throw failWith!;
    return result;
  }
}

/// 토스트를 적어 둔다.
class _Vm extends CaptioningProvider {
  _Vm({
    required super.clipProvider,
    required super.userProvider,
    super.generateDraftByEngine,
  });
  final toasts = <String>[];
  @override
  void showToast(String msg) => toasts.add(msg);

  /// 반복 750: 영상에서 읽을 길이. 정하면 진짜 대신 이 값을 돌려준다.
  int? probed;
  @override
  ExtractDurationUseCase get extractDuration => probed == null
      ? super.extractDuration
      : ExtractDurationUseCase(_Meta(probed!));
}

class _Meta implements VideoMetaService {
  _Meta(this.ms);
  final int ms;
  @override
  Future<int?> durationMs(String path) async => ms;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late _Draft draft;
  late _Wallet wallet;
  late _Vm vm;
  late String videoPath;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('auto_caption');
    PathProviderPlatform.instance = _Paths(root);
    videoPath = '${root.path}/v.mp4';
    File(videoPath).writeAsBytesSync([0, 1, 2]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.justsoft.xyz/video_thumbnail'),
            (_) async => null);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    draft = _Draft();
    wallet = _Wallet(100);
    vm = _Vm(
      clipProvider: ClipProvider(db),
      userProvider: wallet,
      generateDraftByEngine: {
        AsrEngine.whisper: GenerateDraftUseCase(service: draft),
      },
    );
  });

  tearDown(() async {
    await pumpEventQueue();
    vm.dispose();
    await db.close();
    await deleteBusyFolder(root);
  });

  /// 영상을 고르고 길이를 적는다.
  Future<void> pick({required int durationMs}) async {
    await vm.setExistingFile(videoPath);
    vm.durationCtl.text = '$durationMs';
  }

  group('패롯 값', () {
    test('10초마다 1패롯(올림), 0초는 0', () {
      expect(captionParrotCost(0), 0);
      expect(captionParrotCost(1), 1);
      expect(captionParrotCost(10000), 1);
      expect(captionParrotCost(10001), 2);
      expect(captionParrotCost(100000), 10);
    });
  });

  group('시작 전 문턱', () {
    test('영상이 없으면 먼저 고르라고 하고 서버를 안 부른다', () async {
      await vm.startStt(AsrEngine.whisper);
      expect(vm.toasts, [ClipValidator.noFileMessage]);
      expect(vm.sttState, SttProcessState.idle);
      // 반복 721: 처음·오류·끝 상태는 '만드는 중'이 아니다.
      expect(vm.isSttProcessing, isFalse);
      expect(draft.calls, isEmpty);
    });

    // 반복 750: 길이 칸이 숫자가 아니면 영상에서 길이를 읽어 쓴다.
    test('길이 칸이 비었으면 영상에서 읽은 길이로 부른다', () async {
      await pick(durationMs: 0);
      vm.durationCtl.text = '';
      vm.probed = 7000;
      await vm.startStt(AsrEngine.whisper);
      expect(draft.calls, ['$videoPath 7000']);
    });

    test('길이를 모르면 오류 상태로 두고 서버를 안 부른다', () async {
      await pick(durationMs: 0);
      await vm.startStt(AsrEngine.whisper);
      expect(vm.toasts, ['영상 길이를 확인하지 못했어요.']);
      expect(vm.sttState, SttProcessState.error);
      expect(vm.isSttProcessing, isFalse);
      expect(draft.calls, isEmpty);
    });

    test('패롯이 1 모자라면 서버를 안 부르고 처음 상태로', () async {
      await pick(durationMs: 25000); // 3패롯
      wallet.coins = 2;
      await vm.startStt(AsrEngine.whisper);
      expect(draft.calls, isEmpty);
      expect(vm.sttState, SttProcessState.idle);
    });

    test('딱 맞으면 고른 영상과 길이로 부른다', () async {
      await pick(durationMs: 25000);
      wallet.coins = 3;
      await vm.startStt(AsrEngine.whisper);
      expect(draft.calls, ['$videoPath 25000']);
    });
  });

  group('초안 받기', () {
    setUp(() => pick(durationMs: 5000));

    test('진행이 오면 번역 중으로 바뀌고 진행 글을 보여 준다', () async {
      final states = <SttProcessState>[];
      vm.addListener(() => states.add(vm.sttState));
      final busy = <bool>[];
      vm.addListener(() => busy.add(vm.isSttProcessing));
      draft.progress = [(1, 3), (2, 3)];
      await vm.startStt(AsrEngine.whisper);
      expect(
          states,
          containsAllInOrder([
            SttProcessState.extracting,
            SttProcessState.transcribing,
            SttProcessState.translating,
            SttProcessState.done,
          ]));
      expect(vm.sttProgressText, '2/3');
      // 뽑기·받아쓰기·번역 중에는 '만드는 중'이다.
      expect(busy, contains(true));
    });

    test('초안을 구간 칸에 그대로 채우고, 완료 글에 패롯과 빈 칸을 말한 뒤 처음 상태로', () async {
      draft.result = DraftResult(segments: [
        SegmentInput(
            start: '0', end: '1000', original: 'hello', pron: '헬로', ko: '안녕'),
        SegmentInput(
            start: '1000', end: '2000', original: 'bye', pron: '', ko: ''),
      ], coinCost: 1);
      await vm.startStt(AsrEngine.whisper);
      expect(vm.segmentForms, hasLength(2));
      expect(vm.segmentForms[0].originalCtl.text, 'hello');
      expect(vm.segmentForms[0].pronCtl.text, '헬로');
      expect(vm.segmentForms[1].startCtl.text, '1000');
      expect(vm.sttState, SttProcessState.done);
      expect(vm.isSttProcessing, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(vm.toasts, ['자막 생성 완료! (1패롯 소모) 해석이 빈 구간이 있어요. 채워야 저장할 수 있어요.']);
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(vm.sttState, SttProcessState.idle);
    });

    test('빈 초안이면 칸도 글도 그대로', () async {
      await vm.startStt(AsrEngine.whisper);
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(vm.toasts, isEmpty);
      expect(vm.sttState, SttProcessState.done);
    });
  });

  group('실패 글', () {
    setUp(() => pick(durationMs: 5000));

    Future<String> failWith(Object error) async {
      draft.failWith = error;
      await vm.startStt(AsrEngine.whisper);
      expect(vm.sttState, SttProcessState.error);
      await Future<void>.delayed(const Duration(milliseconds: 450));
      return vm.toasts.single;
    }

    test('서버 안내는 그대로', () async {
      expect(await failWith(const RemoteCaptionDraftException('로그인이 필요해요.')),
          '로그인이 필요해요.');
    });

    test('ArgumentError 말은 그대로', () async {
      expect(await failWith(ArgumentError('파일이 너무 길어요.')), '파일이 너무 길어요.');
    });

    // 답을 못 받은 것이면 패롯은 이미 깎였고, 이 영상으로 다시 눌러야 또 깎이지
    // 않는다. 영상만 고른 것으로 보고 묻지 않고 버리면 안 된다(12-29).
    test('자막을 만들던 영상은 영상만 고른 것으로 치지 않는다', () async {
      expect(vm.hasOnlyVideo, isTrue);
      await failWith(StateError('socket'));
      expect(vm.hasOnlyVideo, isFalse);
      expect(vm.asksBeforeLeaving, isTrue);
    });

    test('나머지는 뭉뚱그리고, 2초 뒤 처음 상태로', () async {
      expect(
          await failWith(StateError('socket')), EditStrings.sttFailedMessage);
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(vm.sttState, SttProcessState.idle);
    });
  });
}
