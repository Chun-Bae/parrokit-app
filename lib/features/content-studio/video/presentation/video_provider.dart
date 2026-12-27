import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/settings/subscription/presentation/not_enough_parrots_sheet.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';

import '../data/data_sources/video_remote_data_source.dart';
import '../data/repositories/video_generation_repository_impl.dart';
import '../domain/models/video_generation_models.dart';
import '../domain/usecases/check_video_operation_usecase.dart';
import '../domain/usecases/generate_video_usecase.dart';
import '../domain/usecases/list_recent_video_generations_usecase.dart';

class VideoProvider extends ChangeNotifier {
  static const int dialogueMaxLength = 100;

  late final GenerateVideoUseCase _generateUseCase;
  late final CheckVideoOperationUseCase _checkOperationUseCase;
  late final ListRecentVideoGenerationsUseCase _listRecentUseCase;
  final UserProvider userProvider;

  VideoProvider({
    required this.userProvider,
    GenerateVideoUseCase? generateUseCase,
    CheckVideoOperationUseCase? checkOperationUseCase,
    ListRecentVideoGenerationsUseCase? listRecentUseCase,
  }) {
    // 저장소는 정말 필요할 때만 만든다. 전에는 use case 셋을 다 넘겨도
    // 여기서 VideoRemoteDataSource를 무조건 만들었고, 그게
    // FirebaseFunctions.instance를 즉시 읽어서 테스트에서 이 Provider를
    // 만들 수 없었다.
    VideoGenerationRepositoryImpl? repository;
    VideoGenerationRepositoryImpl repositoryOrCreate() =>
        repository ??= VideoGenerationRepositoryImpl(VideoRemoteDataSource());

    _generateUseCase =
        generateUseCase ?? GenerateVideoUseCase(repositoryOrCreate());
    _checkOperationUseCase = checkOperationUseCase ??
        CheckVideoOperationUseCase(repositoryOrCreate());
    _listRecentUseCase = listRecentUseCase ??
        ListRecentVideoGenerationsUseCase(repositoryOrCreate());
  }

  String _dialogue = '';
  String get dialogue => _dialogue;

  String _scenePrompt = '';
  String get scenePrompt => _scenePrompt;

  /// 대사나 장면 중 하나라도 적었는지. 빈칸만 든 것은 안 적은 것이다.
  ///
  /// 만들기 단추(`VideoScreen`)와 [generateVideo] 첫 줄이 같은 판단을 따로
  /// 적고 있었다(정리 잡 반복 893). 한쪽만 바뀌면 단추는 켜졌는데 눌러도
  /// 아무 일이 없게 된다.
  bool get hasPrompt =>
      _dialogue.trim().isNotEmpty || _scenePrompt.trim().isNotEmpty;

  String _ratio = '16:9';
  String get ratio => _ratio;

  int _duration = 5;
  int get duration => _duration;

  String _model = veo31LiteModelId;
  String get model => _model;

  String _resolution = veo31Resolution720p;
  String get resolution => _resolution;

  /// 1080p는 8초 영상만 지원하므로, 길이 선택을 8초로 고정해야 하는지 여부.
  bool get isDurationLocked => veo31ResolutionRequiresEightSeconds(_resolution);

  bool _isGenerating = false;
  bool get isGenerating => _isGenerating;

  String? _generatedFilePath;
  String? get generatedFilePath => _generatedFilePath;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool _isExportingForCaptioning = false;
  bool get isExportingForCaptioning => _isExportingForCaptioning;

  List<VideoGenerationRecord> _recentVideos = const [];
  List<VideoGenerationRecord> get recentVideos => _recentVideos;

  Timer? _pollingTimer;
  Timer? _recentRefreshTimer;
  int _pendingCost = 0;

  /// 현재 모델/해상도/길이 설정 기준 예상 소모 패롯.
  int get estimatedCost => veo31GenerationCost(
        modelId: _model,
        durationSeconds: _duration,
        resolution: _resolution,
      );

  /// 이 Provider는 콘텐츠 제작 화면에서 만들어지고 화면을 떠나면 dispose된다.
  /// 생성·조회가 도는 중에 떠나면 dispose 뒤에 notifyListeners가 불린다.
  /// debug 빌드에서는 ChangeNotifier의 assert에 걸려 빨간 화면이 뜨고,
  /// release에서는 조용히 넘어간다. 개발 중에만 터지는 종류라 더 늦게 보인다.
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    // 영상 하나에 몇 분 걸린다. 기다리는 동안 화면이 꺼지지 않게 한다('주2').
    KeepScreenOn.set(this, _isGenerating || _isExportingForCaptioning);
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    KeepScreenOn.set(this, false);
    _pollingTimer?.cancel();
    _recentRefreshTimer?.cancel();
    super.dispose();
  }

  void updateDialogue(String newDialogue) {
    if (newDialogue.length > dialogueMaxLength) {
      _dialogue = newDialogue.substring(0, dialogueMaxLength);
    } else {
      _dialogue = newDialogue;
    }
    notifyListeners();
  }

  void updateScenePrompt(String newPrompt) {
    _scenePrompt = newPrompt;
    notifyListeners();
  }

  void updateRatio(String newRatio) {
    _ratio = newRatio;
    notifyListeners();
  }

  void updateDuration(int newDuration) {
    if (isDurationLocked) return;
    _duration = newDuration;
    notifyListeners();
  }

  void updateModel(String newModel) {
    _model = newModel;
    notifyListeners();
  }

  void updateResolution(String newResolution) {
    _resolution = newResolution;
    if (veo31ResolutionRequiresEightSeconds(newResolution)) {
      _duration = 8;
    }
    notifyListeners();
  }

  void showSavedVideo(String videoUrl) {
    _generatedFilePath = videoUrl;
    _errorMessage = null;
    notifyListeners();
  }

  Future<String?> prepareGeneratedVideoForCaptioning() async {
    final source = _generatedFilePath;
    if (source == null || source.isEmpty) {
      return null;
    }

    if (source.startsWith('file://')) {
      return Uri.parse(source).toFilePath();
    }

    if (source.startsWith('/')) {
      return source;
    }

    if (source.startsWith('data:')) {
      return null;
    }

    _isExportingForCaptioning = true;
    notifyListeners();

    final client = HttpClient();
    File? partialFile;
    try {
      final request = await client.getUrl(Uri.parse(source));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('download failed: ${response.statusCode}');
      }

      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/parrokit_caption_video_${DateTime.now().millisecondsSinceEpoch}.mp4',
      );
      partialFile = file;
      final sink = file.openWrite();
      await response.pipe(sink);
      await sink.close();
      partialFile = null;
      return file.path;
    } catch (e, stack) {
      AppLogger.e('[VideoProvider][ExportToCaptioning] error reason=$e',
          error: e, stackTrace: stack);
      // 내려받다 끊기면 반쯤 쓰인 mp4가 임시 폴더에 남는다. 영상 파일이라
      // 작지 않고, 아무도 가리키지 않는다.
      if (partialFile != null) {
        try {
          if (await partialFile.exists()) await partialFile.delete();
        } catch (_) {}
      }
      _errorMessage = '자막 편집기로 보낼 영상을 준비하지 못했어요.';
      notifyListeners();
      return null;
    } finally {
      // HttpClient는 닫아 줘야 연결이 정리된다.
      client.close();
      _isExportingForCaptioning = false;
      notifyListeners();
    }
  }

  Future<void> loadRecentVideos() async {
    AppLogger.i('[VideoProvider][Recent] start');
    try {
      _recentVideos = await _listRecentUseCase.call();
      for (final record in _recentVideos) {
        AppLogger.i(
          '[VideoProvider][Recent] item uid=${record.uid} operator=${record.isOperatorAccount} generationId=${record.generationId}',
        );
      }
      AppLogger.i(
          '[VideoProvider][Recent] success count=${_recentVideos.length}');
      _syncRecentRefreshTimer();
      notifyListeners();
    } catch (e, stack) {
      AppLogger.e('[VideoProvider][Recent] error reason=$e',
          error: e, stackTrace: stack);
    }
  }

  void _syncRecentRefreshTimer() {
    final shouldRefresh = _recentVideos.any((record) {
      return record.hasExpiryCountdown;
    });

    if (!shouldRefresh) {
      _recentRefreshTimer?.cancel();
      _recentRefreshTimer = null;
      return;
    }

    if (_recentRefreshTimer != null) {
      return;
    }

    _recentRefreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      notifyListeners();
    });
  }

  Future<void> generateVideo() async {
    if (!hasPrompt) return;

    final cost = veo31GenerationCost(
      modelId: _model,
      durationSeconds: _duration,
      resolution: _resolution,
    );
    if (userProvider.coins < cost) {
      // 할 수 있는 일(광고 보기·구독)을 시트로 알린다(5차 4단계).
      unawaited(showNotEnoughParrots(needed: cost, have: userProvider.coins));
      return;
    }
    _pendingCost = cost;

    _isGenerating = true;
    _errorMessage = null;
    _generatedFilePath = null;
    notifyListeners();

    AppLogger.i(
        '[VideoProvider][Generate] start ratio=$_ratio duration=$_duration model=$_model resolution=$_resolution');

    try {
      final operationName = await _generateUseCase.call(
        dialogue: _dialogue,
        scenePrompt: _scenePrompt,
        ratio: _ratio,
        duration: _duration,
        model: _model,
        resolution: _resolution,
        debug: false,
      );

      AppLogger.i(
          '[VideoProvider][Generate] success operationName=$operationName');
      _startPolling(operationName);
    } catch (e, stack) {
      AppLogger.e('[VideoProvider][Generate] error reason=$e',
          error: e, stackTrace: stack);
      // 예외 원문(영어, 서버 모델 이름 등)을 그대로 보였다(5차). 서버는 시작에
      // 실패하면 깎은 패롯을 돌려준다.
      _errorMessage = userErrorMessage(e,
          fallback: '영상을 만들지 못했어요. 쓴 패롯은 돌려드려요. 잠시 뒤 다시 시도해 주세요.');
      _isGenerating = false;
      _pendingCost = 0;
      notifyListeners();
    }
  }

  void _startPolling(String operationName) {
    AppLogger.i('[VideoProvider][Polling] start operationName=$operationName');
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      AppLogger.d(
          '[VideoProvider][Polling] check operationName=$operationName');
      try {
        final result = await _checkOperationUseCase.call(operationName);
        if (result['done'] == true) {
          timer.cancel();
          if (result['error'] != null) {
            AppLogger.e(
                '[VideoProvider][Polling] error reason=${result['error']}');
            // 생성 중 실패. 서버가 상태 조회에서 패롯을 돌려준다.
            _errorMessage = '영상을 만들지 못했어요. 쓴 패롯은 돌려드려요.';
            _pendingCost = 0;
          } else {
            AppLogger.i(
                '[VideoProvider][Polling] success videoUri=${result['videoUri']}');
            _generatedFilePath = result['videoUri'];
            // 패롯은 생성 요청 때 서버(generateVideo)가 이미 깎았다.
            // 생성이 실패하면 서버가 상태 조회에서 돌려준다.
            if (_pendingCost > 0) {
              showToast('영상 생성 완료! ($_pendingCost패롯 소모)');
            }
            _pendingCost = 0;
            await loadRecentVideos();
          }
          _isGenerating = false;
          notifyListeners();
        }
      } catch (e, stack) {
        AppLogger.e('[VideoProvider][Polling] error reason=$e',
            error: e, stackTrace: stack);
        timer.cancel();
        _errorMessage = userErrorMessage(e,
            fallback: '만드는 중인 영상의 상태를 확인하지 못했어요. 잠시 뒤 최근 영상에서 확인해 주세요.');
        _isGenerating = false;
        _pendingCost = 0;
        notifyListeners();
      }
    });
  }
}
