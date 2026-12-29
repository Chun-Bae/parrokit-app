import 'package:parrokit/core/content/typed_tags.dart';
import 'package:parrokit/features/content-studio/captioning/domain/caption_draft_notice.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
import 'dart:async';
// ============================================================================
// lib/features/content-studio/captioning/presentation/providers/captioning_provider.dart
// ============================================================================
//
// [역할]
// 캡션링 provider. UI 상태 관리에 집중.
// 비즈니스 로직은 Domain/UseCase 레이어에 위임.
//
// [레이어]
// Presentation Layer - Provider
// ============================================================================

import 'package:parrokit/core/content/parrot_cost_text.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_router.dart';

import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart' as utils;
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import 'package:parrokit/features/settings/subscription/presentation/not_enough_parrots_sheet.dart';

import '../../data/adapters/asr_engine.dart';
import '../../data/adapters/openai_api_exception.dart';
import '../../data/adapters/video_picker_files.dart';
import '../../data/adapters/video_picker_gallery.dart';
import '../../data/services/audio_to_video.dart';
import '../../data/services/clip_load_service.dart';
import '../../data/services/clip_save_service.dart';
import '../../data/services/file_staging_service.dart';
import '../../data/services/remote_caption_draft_service.dart';
import '../../data/services/video_meta_service.dart';
import '../../data/usecases/extract_duration_usecase.dart';
import '../../data/usecases/extract_thumbnail_usecase.dart';
import '../../data/usecases/generate_draft_usecase.dart';
import '../../data/usecases/load_clip_for_edit_usecase.dart';
import '../../data/usecases/pick_video_usecase.dart';
import '../../data/usecases/save_clip_usecase.dart';

import '../../domain/models/clip_form_data.dart';
import '../../domain/models/edit_mode.dart';
import '../../domain/validators/clip_validator.dart';
import '../models/edit_state.dart';
import 'package:parrokit/features/collection/library/presentation/folder_tree.dart';

import 'mixins/edit_file_mixin.dart';
import 'mixins/edit_segment_mixin.dart';
import 'mixins/edit_tag_mixin.dart';
import 'mixins/edit_autocomplete_mixin.dart';

/// 자동 자막을 만드는 중에 화면을 떠났을 때.
const String captionsKeepGoingMessage = '자막을 다 만들면 알려 드릴게요.';

/// 캡션링 provider.
class CaptioningProvider extends ChangeNotifier
    with EditFileMixin, EditSegmentMixin, EditTagMixin, EditAutocompleteMixin {
  CaptioningProvider({
    required this.clipProvider,
    required this.userProvider,
    this.clipId,
    this.initialCollectionName,
    this.restoreKept = true,
    int? initialSegment,
    Map<AsrEngine, GenerateDraftUseCase>? generateDraftByEngine,
  }) : _injectedDraftByEngine = generateDraftByEngine {
    segmentToShow.value = initialSegment;
    _init();
  }

  /// 자동 자막을 만드는 중에 화면을 떠난 것. 끝까지 만들고, 같은 클립(새 클립은
  /// null)을 다시 열면 이어 쓴다.
  ///
  /// 전에는 다 만들 때까지 뒤로를 막아서, 긴 영상이면 몇 분을 이 화면에서 기다려야
  /// 했다(12-29).
  static final Map<int?, CaptioningProvider> _left = {};
  String? _leftOwner;

  static CaptioningProvider? takeLeft(int? clipId, String? owner) {
    final left = _left[clipId];
    if (left == null || left._leftOwner != owner) return null;
    return _left.remove(clipId);
  }

  @visibleForTesting
  static void forgetLeft() => _left.clear();

  bool get _hasLeft => identical(_left[clipId], this);

  void _openAgain() {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;
    unawaited(GoRouter.of(context).push(clipId == null
        ? '${AppRoutes.clipsPath}/${AppRoutes.clipsCreatePath}'
        : AppRoutes.clipsEditPathOf(clipId!)));
  }

  /// 자동 자막이 끝났다고 알린다. 떠난 뒤면 [label]을 눌러 돌아온다.
  void _tellAfterStt(String message, {required String label}) {
    // 진행 창이 닫힌 뒤에 띄운다.
    Future.delayed(const Duration(milliseconds: 400), () {
      if (_hasLeft) {
        // 그 사이 다른 계정으로 바꿨으면 그 사람 일이 아니다.
        if (_leftOwner != userProvider.currentUser?.id) return;
        utils.showToast(message, action: (label: label, onPressed: _openAgain));
      } else {
        showToast(message);
      }
    });
  }

  /// 자동 자막 초안 만들기를 바꿔 끼울 자리(정리 잡 반복 227). 안 주면 아래
  /// 기본값(서버 Whisper)을 처음 쓸 때 만든다. 전에는 바꿀 수 없어서, 패롯이
  /// 걸린 [startStt]가 테스트에서 한 줄도 안 돌았다.
  final Map<AsrEngine, GenerateDraftUseCase>? _injectedDraftByEngine;

  final String? initialCollectionName;

  /// 지난번에 만들던 것을 채울지. 음성·영상 만들기에서 파일을 들고 왔으면 그
  /// 파일로 새로 만드는 것이라 채우지 않는다.
  final bool restoreKept;

  // ─────────────────────────────────────────────────────────────────
  // 의존성
  // ─────────────────────────────────────────────────────────────────
  final ClipProvider clipProvider;
  final UserProvider userProvider;
  final int? clipId;

  @override
  late final FileStagingService staging;
  @override
  late final AudioToVideoService audioToVideo;
  @override
  late final ExtractThumbnailUseCase extractThumb;
  @override
  late final ExtractDurationUseCase extractDuration;
  @override
  late final PickVideoUseCase pickVideo;

  late final SaveClipUseCase _saveClip;
  late final LoadClipForEditUseCase _loadClipForEdit;
  // 처음 쓸 때 만든다(자동 자막을 누를 때). 만들 때 Firebase 인스턴스를 잡아서,
  // 화면을 여는 것만으로는 필요 없다.
  late final Map<AsrEngine, GenerateDraftUseCase> _generateDraftByEngine =
      _injectedDraftByEngine ??
          {
            AsrEngine.whisper: GenerateDraftUseCase(
              service: RemoteCaptionDraftService(engine: AsrEngine.whisper),
            ),
          };
  final ClipValidator _validator = ClipValidator();

  // ─────────────────────────────────────────────────────────────────
  // 상태
  // ─────────────────────────────────────────────────────────────────

  // 저장 상태
  EditSaveState _saveState = EditSaveState.idle;
  EditSaveState get saveState => _saveState;
  bool get isSaving => _saveState == EditSaveState.saving;

  // STT 처리 진행 상태
  SttProcessState _sttState = SttProcessState.idle;
  SttProcessState get sttState => _sttState;
  bool get isSttProcessing =>
      _sttState != SttProcessState.idle &&
      _sttState != SttProcessState.done &&
      _sttState != SttProcessState.error;

  // 배치 진행률 (번역 단계에서)
  int _sttProgress = 0;
  int _sttTotal = 0;
  int get sttProgress => _sttProgress;
  int get sttTotal => _sttTotal;
  String get sttProgressText => _sttTotal > 0 ? '$_sttProgress/$_sttTotal' : '';

  // 에디터 모드
  EditModeBase _mode = const CreateMode();

  /// 편집을 열 때 이 클립이 들어 있던 폴더.
  String _folderBeforeEdit = '';
  EditModeBase get mode => _mode;
  bool get isEdit => _mode is EditMode;

  // 편집 데이터(영상 파일 포함) 로드 중 여부. 서버/gdrive 클립은 캐시가
  // 없으면 원본을 새로 내려받아야 해서 시간이 걸릴 수 있어, 그동안 화면이
  // 멈춘 것처럼 보이지 않도록 로딩 오버레이를 띄우는 데 사용한다.
  bool _isLoadingForEdit = false;
  bool get isLoadingForEdit => _isLoadingForEdit;

  // TextEditingControllers (View에서 직접 사용)
  final titleCtl = TextEditingController(); // 클립 제목
  final collectionNameCtl = TextEditingController(); // 컬렉션 이름 (선택)
  @override
  final durationCtl = TextEditingController();
  final tagsCtl = TextEditingController();

  /// 새 클립 화면에서 아직 아무것도 고르거나 입력하지 않았는지.
  /// 이때는 나갈 때 "입력한 내용이 삭제된다" 확인 창을 띄우지 않는다.
  /// 편집 모드는 불러오기가 끝나야 [isEdit]가 켜지므로 [clipId]로 판단한다.
  bool get isUntouchedNew =>
      clipId == null &&
      (picked == null || _formFingerprint() == _anotherFingerprint) &&
      _nothingWritten;

  /// 자동 자막을 만들려고 이 영상을 보낸 적이 있는지. 서버는 만들기 전에 패롯을
  /// 깎고, 이 영상으로 다시 누르면 또 깎지 않는다. 그래서 영상을 버리면 안 된다.
  bool _captionsTried = false;

  /// 새 클립에서 영상만 고르고 아무것도 안 적었는지. 쓸 부분을 골라 잘랐거나 자동
  /// 자막을 만들던 영상이면 거짓이다.
  bool get hasOnlyVideo =>
      clipId == null &&
      picked != null &&
      usedPart == null &&
      !_captionsTried &&
      _anotherFingerprint == null &&
      _nothingWritten;

  /// 나가면 잃을 것이 있어 물어야 하는지. 자동 자막을 만드는 중에는 나가도 그대로
  /// 남아 있어 잃는 것이 없다.
  ///
  /// 전에는 영상만 고르고 나가도 '적은 내용이 모두 사라져요'라고 물었다. 적은 것이
  /// 없으니 맞지 않는 말이고, 영상은 다시 고르면 된다(12-29).
  bool get asksBeforeLeaving =>
      !isSttProcessing && !(isUntouchedNew || isUnchangedEdit || hasOnlyVideo);

  /// 자막 줄도 본다. 전에는 자막을 적고 영상을 지운 뒤 나가면 묻지도 남기지도
  /// 않고 사라졌다(12-29).
  bool get _nothingWritten =>
      titleCtl.text.trim().isEmpty &&
      tagsCtl.text.trim().isEmpty &&
      _validator.nothingWritten(_segmentInputs()) &&
      (_anotherFingerprint != null ||
          tags.isEmpty &&
              collectionNameCtl.text.trim() ==
                  (initialCollectionName ?? '').trim());

  /// 저장하고 같은 영상으로 하나 더 만들려고 비운 직후의 모습. 그대로면 나갈 때
  /// 묻지 않는다.
  String? _anotherFingerprint;

  /// 하나 더 만들려고 칸을 비울 때마다 늘어난다. 화면이 맨 위로 올린다.
  final another = ValueNotifier<int>(0);

  /// 불러온 직후의 모습. 편집 모드에서 바뀐 것이 있는지 견준다(5차 523).
  String? _loadedFingerprint;

  /// 편집으로 열었는데 아무것도 바꾸지 않았는지.
  ///
  /// [isUntouchedNew]가 `clipId == null`을 요구해서, 편집 모드는 구경만 하고
  /// 나가도 늘 '지금 나가면 적은 내용이 모두 사라져요'가 떴다. 파일 정보 칸을
  /// 펼쳤다 닫기만 해도 그랬다. 매번 뜨는 경고는 읽히지 않아서, 정작 고친 것이
  /// 있을 때도 그냥 눌러 버리게 된다.
  ///
  /// 불러오기가 실패해 스냅샷이 없으면 예전처럼 묻는다.
  bool get isUnchangedEdit =>
      clipId != null &&
      _loadedFingerprint != null &&
      _formFingerprint() == _loadedFingerprint;

  String _formFingerprint() => clipFormFingerprint(_buildFormData());

  // 저장 후 닫기 플래그
  bool _shouldClose = false;
  bool get shouldClose => _shouldClose;

  // 닫을 때 화면 밖으로 돌려줄 값. 저장해서 닫으면 true, 아니면 null이다.
  // 전에는 dynamic이었다(정리 잡 반복 451) - 그 둘 말고는 넣는 곳이 없다.
  bool? _closeResult;
  bool? get closeResult => _closeResult;

  // ─────────────────────────────────────────────────────────────────
  // 초기화
  // ─────────────────────────────────────────────────────────────────

  @override
  void showToast(String msg) => utils.showToast(msg);

  @override
  int get linesFromMs => partFromMs;

  @override
  String? get partLabel {
    if (usedPart case final part?) {
      return segmentRangeLabel(part.startMs, part.endMs);
    }
    // 만들던 것을 다시 열면 어디서 잘랐는지만 남아 있다.
    if (partFromMs == 0) return null;
    final lengthMs = int.tryParse(durationCtl.text) ?? 0;
    return segmentRangeLabel(partFromMs, partFromMs + lengthMs);
  }

  @override
  void onPartOpened(int? fromBefore) {
    if (fromBefore == null) return dropHeldLines();
    final said = moveLinesToPart(fromBefore: fromBefore);
    if (said != null) showToast(said);
  }

  void _init() {
    staging = FileStagingService();
    // 앱이 편집 중에 죽으면(설치·메모리 부족) 닫을 때 지우는 길을 못 타서
    // 스테이징 영상이 남는다. 48시간 지난 것은 편집기를 열 때 치운다 - 전에는
    // sweepOld를 부르는 곳이 없었다(안드로이드 점검 102번, 12-21).
    _swept = staging.sweepOld();
    audioToVideo = FfmpegAudioToVideoService();
    extractThumb = ExtractThumbnailUseCase(VideoMetaServiceImpl());
    extractDuration = ExtractDurationUseCase(VideoMetaServiceImpl());
    pickVideo = PickVideoUseCase(
      files: VideoPickerFiles(),
      gallery: VideoPickerGallery(),
    );

    // Service 기반 UseCase 초기화
    _saveClip = SaveClipUseCase(
      service: ClipSaveService(repo: clipProvider, staging: staging),
    );
    _loadClipForEdit = LoadClipForEditUseCase(
      service: ClipLoadService(clipProvider: clipProvider),
    );

    // 세그먼트 폼 초기화
    initSegmentForms();

    // 편집 모드 로드
    if (clipId != null) {
      _isLoadingForEdit = true;
      _loadForEdit(clipId!);
    } else {
      _keepDraft();
    }

    // 컬렉션 이름 목록 로드
    loadCollectionNames();
    unawaited(_loadUsedTags());

    // 초기 컬렉션 이름 pre-fill
    if (initialCollectionName != null && clipId == null) {
      collectionNameCtl.text = initialCollectionName!;
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // 만들던 것 남기기
  // ─────────────────────────────────────────────────────────────────

  /// 만들던 클립을 기기에 남긴다. 앱이 뒤에서 닫히면 고른 영상, 손으로 고친
  /// 구간, 패롯을 쓴 자동 자막까지 모두 사라졌다(안드로이드 점검 221번).
  WriteDraftKeeper? _keeper;
  late final Future<void> _swept;

  /// 새 클립은 화면을 열 때, 편집은 다 불러온 뒤에 부른다. 편집은 고치기 전
  /// 모습이 남길 때와 같을 때만 채운다. 그 사이 클립이 바뀌었으면 새것을 옛
  /// 글로 덮지 않는다.
  void _keepDraft() {
    if (_disposed) return;
    _keeper = WriteDraftKeeper(
      kind: clipId == null ? 'clip' : 'clip.$clipId',
      accountId: userProvider.currentUser?.id ?? '',
      read: _readDraft,
      restore: _restoreDraft,
    );
  }

  Map<String, Object?>? _readDraft() {
    if (isUntouchedNew || isUnchangedEdit) return null;
    return {
      'loaded': _loadedFingerprint,
      'title': titleCtl.text,
      'collection': collectionNameCtl.text,
      'duration': durationCtl.text,
      'tags': _allTags,
      'segments': [
        for (final seg in _segmentInputs())
          [seg.start, seg.end, seg.original, seg.pron, seg.ko],
      ],
      'file': picked?.path,
      'fileName': picked?.name,
      'original': originalStagedPath,
      'from': partFromMs,
    };
  }

  Future<void> _restoreDraft(Map<String, dynamic> draft) async {
    if (_disposed || !restoreKept) return;
    if (draft['loaded'] != _loadedFingerprint) return;
    titleCtl.text = draft['title'] as String;
    collectionNameCtl.text = draft['collection'] as String;
    durationCtl.text = draft['duration'] as String;
    tags
      ..clear()
      ..addAll((draft['tags'] as List).cast<String>());
    _fillSegmentsFromDraft([
      for (final seg in (draft['segments'] as List).cast<List<dynamic>>())
        SegmentInput(
          start: seg[0] as String,
          end: seg[1] as String,
          original: seg[2] as String,
          pron: seg[3] as String,
          ko: seg[4] as String,
        ),
    ]);
    // 치우는 중인 옛 영상을 걸지 않게, 다 치운 뒤에 본다.
    await _swept;
    if (_disposed) return;
    final file = draft['file'] as String?;
    if (file != null && file != picked?.path) {
      await reopenFile(
        file,
        name: draft['fileName'] as String?,
        originalPath: draft['original'] as String?,
        partFromMs: draft['from'] as int? ?? 0,
      );
    }
  }

  /// 사용자가 '나가기'를 골랐다. 남기지 않고, 고른 영상도 닫을 때 지운다.
  void discardDraft() {
    if (!isSttProcessing) _keeper?.finish();
  }

  // ─────────────────────────────────────────────────────────────────
  // STT + 초안 생성 (UseCase 위임)
  // ─────────────────────────────────────────────────────────────────

  /// 선택된 비디오 파일에 대해 STT를 수행하고 초안을 생성합니다.
  Future<void> startStt(AsrEngine engine) async {
    final generateDraft = _generateDraftByEngine[engine]!;
    if (picked == null || (picked!.path ?? '').isEmpty) {
      showToast(ClipValidator.noFileMessage);
      return;
    }

    // STT에는 원본 경로 사용 (mp3→mp4→wav 이중 변환 방지)
    // OpenAI API는 mp3, mp4, wav 등을 직접 지원
    final path = originalStagedPath ?? picked!.path!;

    // Step 1: 오디오 추출 준비
    _setSttState(SttProcessState.extracting);

    int? durationMs = int.tryParse(durationCtl.text.trim());
    durationMs ??= await extractDuration(path);

    if (durationMs == null || durationMs <= 0) {
      showToast('영상 길이를 확인하지 못했어요.');
      _setSttState(SttProcessState.error);
      return;
    }

    // 패롯이 모자라면 시작하지 않는다. 서버도 같은 값으로 먼저 깎고, 모자라면
    // 거절한다. 전에는 가진 만큼만 깎고 만들어 줘서 0패롯이면 공짜였다.
    final cost = captionParrotCost(durationMs);
    if (userProvider.coins < cost) {
      // 할 수 있는 일(광고 보기·구독)을 시트로 알린다(5차 4단계).
      unawaited(showNotEnoughParrots(needed: cost, have: userProvider.coins));
      _setSttState(SttProcessState.idle);
      return;
    }

    try {
      // Step 2: 음성 인식 (STT)
      _captionsTried = true;
      _setSttState(SttProcessState.transcribing);

      // UseCase 호출 (내부에서 STT + 번역 처리)
      final result = await generateDraft(
        filePath: path,
        durationMs: durationMs,
        onProgress: (current, total, message) {
          _sttProgress = current;
          _sttTotal = total;
          if (_sttState != SttProcessState.translating) {
            _setSttState(SttProcessState.translating);
          } else {
            notifyListeners();
          }
        },
      );

      if (result.segments.isNotEmpty) {
        // UI에 세그먼트 채우기
        replaceAllSegments(result.segments);

        // 패롯은 서버(generateCaptions)가 자막을 만든 뒤 깎았다. 모자라면
        // 가진 만큼만 깎는다. 잔액은 사용자 문서 구독으로 반영된다.
        //
        // 해석이 비어 오면 그 자리에서 함께 말한다. 안 그러면
        // 패롯을 쓰고 '완료'를 본 뒤에야 저장이 막힌 것을 안다(5차 567).
        final charged = result.coinCost;
        final message = captionDraftToast(
          charged: charged,
          hasBlank: draftHasBlankFields(result.segments),
        );
        _tellAfterStt(message, label: '보기');
      }

      _setSttState(SttProcessState.done);
      // 잠시 후 idle로 복귀
      Future.delayed(const Duration(seconds: 2), () {
        if (_sttState == SttProcessState.done) {
          _setSttState(SttProcessState.idle);
        }
      });
    } catch (e) {
      _tellAfterStt(_sttFailureMessage(e), label: '열기');
      _setSttState(SttProcessState.error);
      Future.delayed(const Duration(seconds: 2), () {
        if (_sttState == SttProcessState.error) {
          _setSttState(SttProcessState.idle);
        }
      });
    }
  }

  String _sttFailureMessage(Object error) {
    if (isDiskFullError(error)) return diskFullMessage;

    if (error is OpenAIApiException) {
      return error.userMessage;
    }

    if (error is RemoteCaptionDraftException) {
      return error.message;
    }

    if (error is ArgumentError) {
      return error.message?.toString() ?? '자동 자막 설정을 확인해 주세요.';
    }

    return EditStrings.sttFailedMessage;
  }

  void _setSttState(SttProcessState state) {
    _sttState = state;
    notifyListeners();
  }

  void _fillSegmentsFromDraft(List<SegmentInput> segments) {
    ensureSegmentFormsLength(segments.length);

    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      setSegmentAt(
        i,
        start: seg.start,
        end: seg.end,
        original: seg.original,
        pron: seg.pron,
        ko: seg.ko,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // 저장 (Domain Validator + UseCase 위임)
  // ─────────────────────────────────────────────────────────────────

  /// 클립과 세그먼트 정보를 저장합니다.
  /// 지금 저장할 수 없는 까닭. 저장할 수 있으면 null.
  ///
  /// 전에는 아무것도 안 고른 새 클립 화면에서도 '저장'이 파랗게 켜져 있었다.
  /// 눌러야만 '영상 파일을 먼저 선택해 주세요' 토스트가 떴다(5차). 못 누르게
  /// 하고 무엇이 빠졌는지 버튼 아래에 적는다.
  ///
  /// 구간도 같이 본다. 영상을 고르고 제목까지 적으면 버튼이 켜지는데, 구간이
  /// 비어 있으면 눌러도 화면이 그대로여서 고장난 것처럼 보였다(5차).
  /// 저장을 막은 것이 구간이면 그 자리(0부터). 다른 까닭이면 null.
  int? get saveBlockedSegment {
    final durationMs = videoDurationMs;
    if (durationMs == null) return null;
    return _validator.validateSegments(_segmentInputs(), durationMs).segment;
  }

  String? get saveBlockedReason => ClipValidator.blockedReason(
        filePath: picked?.path ?? '',
        folder: collectionNameCtl.text,
        title: titleCtl.text,
        segments: _segmentInputs(),
        durationMs: int.tryParse(durationCtl.text.trim()),
      );

  /// 저장 버튼이 다시 판단해야 하는 입력칸들. 구간 칸은 Provider를 깨우지
  /// 않으므로 버튼 쪽에서 직접 듣는다.
  Listenable get saveWatchables => Listenable.merge([
        titleCtl,
        collectionNameCtl,
        tagsCtl,
        durationCtl,
        for (final f in segmentForms) ...[
          f.startCtl,
          f.endCtl,
          f.originalCtl,
          f.pronCtl,
          f.koCtl,
        ],
      ]);

  List<SegmentInput> _segmentInputs() => segmentForms
      .map((f) => SegmentInput(
            start: f.startCtl.text.trim(),
            end: f.endCtl.text.trim(),
            original: f.originalCtl.text.trim(),
            pron: f.pronCtl.text.trim(),
            ko: f.koCtl.text.trim(),
          ))
      .toList();

  /// [another]면 닫지 않고, 같은 영상으로 다음 클립을 만들 자리를 연다.
  Future<void> save({bool another = false}) async {
    final stagedPath = picked?.path;
    if (stagedPath == null || stagedPath.isEmpty) {
      showToast(ClipValidator.noFileMessage);
      return;
    }

    // 변환이 실패하면 예전엔 예외가 그대로 밖으로 나갔다. 안내하고 멈춘다.
    final String normalizedPath;
    try {
      normalizedPath = await audioToVideo.ensureMp4(stagedPath);
    } catch (e, st) {
      AppLogger.e('저장 전 영상 변환 실패', error: e, stackTrace: st);
      showToast(
          userErrorMessage(e, fallback: '영상을 준비하지 못했어요. 다른 파일로 다시 시도해 주세요.'));
      return;
    }

    // ClipFormData 생성
    final formData = _buildFormData(filePath: normalizedPath);

    // Domain Validator로 검증
    final validationResult = _validator.validateForm(formData);
    if (!validationResult.isValid) {
      showToast(validationResult.errorMessage!);
      return;
    }

    _setSaving(true);
    try {
      await _saveClip(
        formData: formData,
        mode: _mode,
        stagedFilePath: normalizedPath,
        keepStaged: another,
      );
      _keeper?.finish();
      final folder = normalizeFolderPath(formData.collectionName ?? '');
      showToast(!isEdit
          ? '저장 완료!'
          : folder != _folderBeforeEdit
              ? "'${folder.split('/').last}' 폴더로 옮겼어요."
              : '저장했어요.');
      _closeResult = true;
      if (another) {
        _startAnother();
      } else {
        _saveState = EditSaveState.success;
        _shouldClose = true;
        notifyListeners();
      }
    } catch (e, st) {
      AppLogger.e('클립 저장 실패', error: e, stackTrace: st);
      showToast(userErrorMessage(e, fallback: '저장하지 못했어요. 잠시 뒤 다시 시도해 주세요.'));
      _saveState = EditSaveState.error;
      notifyListeners();
    }
    // finally에서 _setSaving(false)를 부르고 있었다. 그건 무조건 idle을 넣기
    // 때문에 방금 넣은 success와 error를 바로 덮어썼다. 두 상태는 밖에서
    // 한 번도 보이지 않았다. 지금은 성공·실패 상태가 그대로 남는다.
    // isSaving은 saving일 때만 참이라 저장 버튼은 똑같이 다시 열린다.
    final next = nextPartStart;
    if (another && next != null && _saveState == EditSaveState.idle) {
      await pickPart(fromMs: next);
    }
  }

  /// 방금 저장한 영상으로 하나 더. 영상·폴더·태그는 두고 제목과 자막만 비운다.
  void _startAnother() {
    if (_disposed) return;
    _keeper?.dispose();
    final kept = _allTags;
    tags
      ..clear()
      ..addAll(kept);
    tagsCtl.clear();
    titleCtl.clear();
    // 같은 영상의 다음 부분을 고르면 거기 든 줄이 들어간다. 자막 파일을 클립마다
    // 다시 고르지 않아도 된다.
    holdLines();
    disposeSegmentForms();
    initSegmentForms();
    _anotherFingerprint = _formFingerprint();
    _saveState = EditSaveState.idle;
    _keepDraft();
    another.value++;
    notifyListeners();
  }

  @override
  Future<Iterable<String>> folderNamesIn(String storageMode) async =>
      (await clipProvider.fetchVisibleCollectionsFor(storageMode))
          .map((c) => c.name);

  /// 다른 클립에 붙여 둔 태그. 많이 붙인 것부터. 태그 칸에서 눌러 붙인다.
  List<String> usedTagNames = const [];

  /// 보관함과 같은 길로 읽는다. 이 폰을 같이 쓰는 다른 계정의 태그는 빠진다.
  Future<void> _loadUsedTags() async {
    try {
      final lists = await Future.wait(ClipStorageConstants.allStorageModes
          .map(clipProvider.fetchClipItemsByStorageMode));
      if (_disposed) return;
      usedTagNames = tagsByUse([
        for (final item in lists.expand((items) => items))
          item.tags.map((tag) => tag.name)
      ]);
      notifyListeners();
    } catch (e, st) {
      // 못 읽으면 눌러 붙일 것이 안 뜰 뿐, 적어서 넣을 수 있다.
      AppLogger.e('태그 불러오기 실패', error: e, stackTrace: st);
    }
  }

  /// 현재 UI 상태에서 ClipFormData를 빌드합니다.
  ClipFormData _buildFormData({String? filePath}) {
    final segments = _validator.written(_segmentInputs());

    final colName = collectionNameCtl.text.trim();

    return ClipFormData(
      collectionName: colName.isEmpty ? null : colName,
      clipTitle: titleCtl.text.trim(),
      durationMs: int.tryParse(durationCtl.text.trim()),
      segments: segments,
      tags: _allTags,
      filePath: filePath ?? picked?.path,
    );
  }

  /// 붙인 태그와, 칸에 적고 '추가'를 아직 안 누른 태그. 전에는 적어 둔 것이
  /// 말없이 빠진 채 저장됐다(손님 눈 목록 39 '라3').
  List<String> get _allTags => [
        ...tags,
        for (final tag in typedTags(tagsCtl.text))
          if (!hasTag(tags, tag)) tag,
      ];

  // ─────────────────────────────────────────────────────────────────
  // 편집 모드 로드 (UseCase 위임)
  // ─────────────────────────────────────────────────────────────────
  Future<void> _loadForEdit(int clipId) async {
    try {
      final result = await _loadClipForEdit(clipId);
      // 불러오는 사이 화면을 닫았으면 해제된 입력칸에 쓰지 않는다. 예전엔 그
      // 오류로 닫은 뒤에 '클립을 불러오지 못했어요'가 떴다(5차).
      if (_disposed) return;

      // 모드 설정
      _mode = result.mode;

      // UI에 데이터 채우기
      final form = result.formData;
      collectionNameCtl.text =
          form.collectionName ?? initialCollectionName ?? '';
      _folderBeforeEdit = normalizeFolderPath(form.collectionName ?? '');
      titleCtl.text = form.clipTitle;

      if (form.durationMs != null && form.durationMs! > 0) {
        durationCtl.text = form.durationMs.toString();
      }

      // 태그
      tags.clear();
      tags.addAll(form.tags);

      // 세그먼트
      //
      // EditSegmentMixin은 segmentForms와 겹침 판정용 스냅샷 목록을 짝으로
      // 관리한다. 여기서는 그 믹스인을 건너뛰고 segmentForms를 직접
      // clear/add 하고 있었다. 그래서 (1) 버린 폼의 컨트롤러가 해제되지 않고,
      // (2) 스냅샷은 초기 폼 한 개짜리로 남은 채 폼만 N개가 되어, 편집으로
      // 연 클립에서는 "겹침 방지 자동 조정"이 엉뚱한 구간을 기준으로 돌았다.
      // 믹스인이 제공하는 경로로 지나가게 한다.
      disposeSegmentForms();
      if (form.segments.isEmpty) {
        initSegmentForms();
      } else {
        _fillSegmentsFromDraft(form.segments);
      }

      // 기존 파일 경로가 있으면 Step 1에 표시
      if (form.filePath != null && form.filePath!.isNotEmpty) {
        await setExistingFile(form.filePath!);
      }

      // 다 채운 뒤의 모습을 적어 둔다. 나갈 때 이것과 같으면 묻지 않는다.
      if (!_disposed) _loadedFingerprint = _formFingerprint();
      _keepDraft();
    } catch (e, st) {
      if (_disposed) return;
      AppLogger.e('편집할 클립 불러오기 실패', error: e, stackTrace: st);
      showToast(userErrorMessage(e, fallback: '클립을 불러오지 못했어요.'));
    } finally {
      _isLoadingForEdit = false;
      notifyListeners();
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // 유틸리티
  // ─────────────────────────────────────────────────────────────────
  void _setSaving(bool saving) {
    _saveState = saving ? EditSaveState.saving : EditSaveState.idle;
    notifyListeners();
  }

  // ─────────────────────────────────────────────────────────────────
  // Dispose
  // ─────────────────────────────────────────────────────────────────
  /// 화면을 닫아 dispose된 뒤인지. 저장·불러오기가 끝나기 전에 닫으면 await 뒤
  /// 알림이 해제된 notifier에 가서 디버그에서 오류가 났다.
  bool _disposed = false;

  @override
  bool get editorClosed => _disposed;

  @override
  void notifyListeners() {
    if (_disposed) return;
    // 자동 자막·저장(올리기)·소리 파일 바꾸기는 몇 분 걸리기도 한다. 그동안
    // 화면이 꺼지지 않게 한다(손님 눈 목록 30 '주2').
    KeepScreenOn.set(this,
        isSttProcessing || isSaving || isVideoLoading || isReplacingVideo);
    super.notifyListeners();
  }

  /// 지금 고른 영상의 길이(ms). 아직 모르면 null.
  int? get videoDurationMs {
    final parsed = int.tryParse(durationCtl.text.trim());
    return parsed != null && parsed > 0 ? parsed : null;
  }

  @override
  void dispose() {
    if (isSttProcessing && !_disposed) {
      _left[clipId] = this;
      _leftOwner = userProvider.currentUser?.id;
      // 화면을 치우는 중에는 알림을 띄울 수 없다.
      scheduleMicrotask(() {
        if (_hasLeft && isSttProcessing) showToast(captionsKeepGoingMessage);
      });
      return;
    }
    // 알림을 눌러 화면이 닫히는 때처럼 묻지 않고 닫혔으면 만들던 것을 남긴다.
    // 그때는 고른 영상도 지우지 않는다. 안 쓰면 48시간 뒤 sweepOld가 치운다.
    // 영상만 고른 것은 남기지 않는다. 남기면 다음 '새 클립'이 안 쓰기로 한 영상을
    // 들고 열린다.
    if (hasOnlyVideo) discardDraft();
    final kept = _keeper?.dispose() ?? false;
    _disposed = true;
    KeepScreenOn.set(this, false);
    // 저장 중이면 finalize가 아직 스테이징 영상을 읽고 있다. 지우지 않는다.
    discardStagedOnClose(keepPicked: isSaving || kept);
    titleCtl.dispose();
    collectionNameCtl.dispose();
    durationCtl.dispose();
    tagsCtl.dispose();
    segmentToShow.dispose();
    another.dispose();
    for (final f in segmentForms) {
      f.dispose();
    }
    super.dispose();
  }
}

/// 자동 자막 시작 전에 보여 줄 값 안내.
///
/// 예전에는 '10초당 1패롯 소모'라는 **비율**만 적어서, 이 영상에 몇 개가
/// 드는지 세어 봐야 알 수 있었다(5차).
String sttCostLine(int? durationMs) => durationMs == null || durationMs <= 0
    ? '10초에 1패롯 들어요'
    : '이 영상은 ${captionParrotCost(durationMs)}패롯 들어요 · 10초에 1패롯';

/// 가진 패롯으로 모자랄 때 덧붙일 한 줄. 넉넉하면 null.
/// 글은 음성 만들기와 같은 곳(parrot_cost_text.dart)에서 가져온다.
String? sttShortOfParrotsLine({required int? durationMs, required int coins}) {
  if (durationMs == null || durationMs <= 0) return null;
  return parrotShortfallLine(cost: captionParrotCost(durationMs), coins: coins);
}

/// 자동 자막 가격. 10초에 1패롯, 올림. functions/src/pricing.ts의 captionCost와 같다.
int captionParrotCost(int durationMs) {
  final seconds = (durationMs / 1000).ceil();
  if (seconds <= 0) return 0;
  return (seconds + 9) ~/ 10;
}
