// ============================================================================
// lib/features/content-studio/captioning/presentation/providers/mixins/edit_file_mixin.dart
// ============================================================================
//
// [역할]
// 파일 선택/제거 로직 mixin.
//
// [레이어]
// Presentation Layer > Provider > Mixin
// ============================================================================

import 'dart:async';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';

import 'package:parrokit/core/shared/utils/app_logger.dart';

import '../../../data/adapters/video_picker_files.dart';
import '../../../data/adapters/video_picker_gallery.dart';
import '../../../data/ports/video_picker_port.dart';
import '../../../data/services/audio_to_video.dart';
import '../../../data/services/file_staging_service.dart';
import '../../../data/services/video_cut_service.dart';
import '../../../data/services/video_meta_service.dart';
import '../../../data/usecases/extract_duration_usecase.dart';
import '../../../data/usecases/extract_thumbnail_usecase.dart';
import '../../../data/usecases/pick_video_usecase.dart';
import '../../../domain/models/video_part.dart';
import '../../../domain/validators/clip_validator.dart';

/// 파일 선택/제거 mixin.
mixin EditFileMixin on ChangeNotifier {
  // 의존성 (추상 getter - 메인 ViewModel에서 구현)
  FileStagingService get staging;
  AudioToVideoService get audioToVideo;
  ExtractThumbnailUseCase get extractThumb;
  ExtractDurationUseCase get extractDuration;
  PickVideoUseCase get pickVideo;
  TextEditingController get durationCtl;
  VideoCutService get videoCut => const VideoCutService();

  /// 알림은 provider의 [showToast]로 낸다(정리 잡 반복 489). 전에는 이 mixin만
  /// 전역 showToast를 바로 불러, 같은 provider 안에서 알리는 길이 둘이었다 -
  /// provider 쪽 알림은 테스트가 잡는데 이 mixin의 알림은 못 잡았다.
  void showToast(String msg);

  // ─────────────────────────────────────────────────────────────────
  // 상태
  // ─────────────────────────────────────────────────────────────────
  PlatformFile? _picked;
  PlatformFile? get picked => _picked;

  /// mp4 변환 전 원본 경로 (STT용).
  /// mp3 등 오디오 파일은 mp4로 변환하기 전 경로를 보존하여
  /// STT 시 이중 변환(mp3→mp4→wav) 없이 원본을 직접 사용합니다.
  String? _originalStagedPath;
  String? get originalStagedPath => _originalStagedPath;

  /// 쓸 부분을 묻는 화면. 화면이 정한다. 없으면 긴 영상은 못 넣는다.
  ChooseVideoPart? choosePart;

  /// 고른 영상(자르기 전). 고쳐 여는 클립처럼 여기서 고르지 않았으면 null.
  VideoSource? _source;

  /// 잘라 쓴 부분. 통째로 쓰면 null.
  VideoPart? _part;
  VideoPart? get usedPart => _part;

  /// 화면의 영상이 고른 영상의 어디서 시작하는지. 그림이 온전한 자리에서만 끊을
  /// 수 있어 [usedPart]의 시작보다 조금 앞일 수 있다. 통째로 쓰면 0.
  int _partFromMs = 0;
  int get partFromMs => _partFromMs;

  /// 영상을 새로 걸었을 때 불린다. 같은 영상에서 부분만 바꿨으면 [fromBefore]는
  /// 그 앞 부분의 시작이고, 다른 영상이면 null이다.
  void onPartOpened(int? fromBefore) {}

  /// 쓸 부분을 묻고 있는 새 영상. 묻는 사이 화면이 닫히면 치운다.
  String? _askingPath;

  bool get canChoosePart =>
      choosePart != null && (_source?.lengthMs ?? 0) >= VideoPart.minMs * 2;

  /// 같은 영상으로 하나 더 만들 때 이어서 볼 자리. 통째로 쓴 영상이면 null.
  int? get nextPartStart => _part?.endMs;

  Uint8List? _thumb;
  Uint8List? get thumb => _thumb;

  bool _isVideoLoading = false;
  bool get isVideoLoading => _isVideoLoading;

  /// 쓰던 영상을 그대로 두고 새 영상을 기다리는 중인지. 아이폰에서만 켜진다
  /// ([_showCopying]).
  bool _isReplacing = false;
  bool get isReplacingVideo => _isReplacing;

  List<double>? _waveformData;
  List<double>? get waveformData => _waveformData;

  bool _waveformLoading = false;
  bool get waveformLoading => _waveformLoading;

  String? _tempPcmPath;

  /// 파형 추출 요청 번호. 영상을 바꾸면 올라간다.
  /// 앞선 요청이 늦게 끝나도 결과를 버리기 위한 것이다.
  int _waveformRequestId = 0;

  // ─────────────────────────────────────────────────────────────────
  // 파일 선택
  // ─────────────────────────────────────────────────────────────────

  /// 로컬 파일 시스템에서 영상 파일을 선택하고 Staging 영역으로 복사합니다.
  Future<void> pickFromSandbox() => _pickSafely(() async {
        final picked = await pickVideo(PickSource.files);
        if (picked == null) return;
        final (rawPath, pf) = picked;
        if (await _leftWhilePicking(rawPath)) return;
        // 안드로이드 고르기 창은 모르는 확장자가 하나라도 있으면 아무 파일이나
        // 다 보여 준다. JSON을 골라도 말없이 빈 편집 화면이 열렸다(점검 12-24).
        if (!looksLikeMedia(pf.name)) {
          await staging.discardPickerCopy(rawPath);
          showToast('영상이나 음성 파일을 골라 주세요.');
          return;
        }
        await _take(rawPath, pf);
      });

  /// 갤러리(Phoots)에서 영상 파일을 선택하고 Staging 영역으로 복사합니다.
  Future<void> pickFromPhotos() => _pickSafely(() async {
        final picked = await pickVideo(PickSource.gallery);
        if (picked == null) return;
        final (rawPath, pf) = picked;
        if (await _leftWhilePicking(rawPath)) return;
        await _take(rawPath, pf);
      });

  /// 고른 영상을 들인다. 클립보다 길면 쓸 부분을 묻는다.
  ///
  /// 전에는 긴 영상을 물리치고 사진 앱에서 잘라 오라고 했다. 영상 하나에서 클립을
  /// 여러 개 만들려면 자르고 고르기를 클립마다 되풀이해야 했다(손님 눈 목록 49
  /// '즈3', 12-27).
  Future<void> _take(String rawPath, PlatformFile pf) async {
    final lengthMs = await _probeDurationMs(rawPath);
    final ask = choosePart;
    final tooLong = lengthMs != null && lengthMs > ClipValidator.maxDurationMs;
    if (ask == null || !tooLong) {
      if (await _refuseTooLong(rawPath, lengthMs)) return;
      final path = await _stage(rawPath, pf.name);
      await _open(_sourceOf(path, pf, lengthMs), null);
      return;
    }

    final path = await staging.adoptPickerCopy(rawPath, suggestedName: pf.name);
    final source = _sourceOf(path, pf, lengthMs);
    _askingPath = path;
    final part = editorClosed ? null : await ask(source, 0);
    _askingPath = null;
    if (part == null || editorClosed) {
      await staging.discard(path);
      return;
    }
    await _open(source, part);
  }

  static VideoSource _sourceOf(String path, PlatformFile pf, int? lengthMs) =>
      VideoSource(
        path: path,
        name: pf.name,
        size: pf.size,
        lengthMs: lengthMs,
        isAudio: pickableAudioExtensions
            .contains(path.substring(path.lastIndexOf('.') + 1).toLowerCase()),
      );

  /// 고른 영상에서 쓸 부분을 [fromMs]부터 다시 고른다.
  Future<void> pickPart({int? fromMs}) async {
    final source = _source;
    final ask = choosePart;
    if (source == null || ask == null) return;
    final part = await ask(source, fromMs ?? _part?.startMs ?? 0);
    if (part == null || editorClosed || _source != source) return;
    try {
      await _open(source, part);
    } catch (error) {
      AppLogger.w('[EditFile] 영상을 자르지 못했어요: $error');
      if (!editorClosed) {
        showToast(isDiskFullError(error) ? diskFullMessage : cutFailedMessage);
      }
    } finally {
      if (_isVideoLoading) {
        _isVideoLoading = false;
        notifyListeners();
      }
    }
  }

  static const String cutFailedMessage = '이 부분을 잘라 내지 못했어요. 다른 부분으로 해 보세요.';

  /// [source]의 [part]를 화면에 건다. 앞서 쓰던 파일은 다 바뀐 뒤에 치운다.
  Future<void> _open(VideoSource source, VideoPart? part) async {
    final whole = part == null || part.covers(source.lengthMs ?? 0);
    final before = _stagedPaths;
    var path = source.path;
    var fromMs = 0;
    var opened = false;
    try {
      if (!whole) {
        _isVideoLoading = true;
        notifyListeners();
        (:path, :fromMs) =
            await videoCut.cut(source, part, durationOf: _probeDurationMs);
      }
      opened = await _afterPick(
        path: path,
        name: source.name,
        size: whole ? source.size : await File(path).length(),
        lengthMs: whole ? source.lengthMs : null,
      );
      if (!opened) return;
      final fromBefore = _source == source ? _partFromMs : null;
      _source = source;
      _part = whole ? null : part;
      _partFromMs = fromMs;
      onPartOpened(fromBefore);
      notifyListeners();
    } finally {
      final now = _stagedPaths;
      await _discardStaged(
          (opened ? before : {path, source.path}).difference(now));
    }
  }

  /// 지금 쓰는 임시 파일들.
  Set<String> get _stagedPaths => {
        for (final path in [_picked?.path, _originalStagedPath, _source?.path])
          if (path != null) path,
      };

  Future<void> _discardStaged(Iterable<String> paths) async {
    for (final path in paths) {
      if (staging.isInStaging(path)) await staging.discard(path);
    }
  }

  /// 넣을 수 있는 길이를 넘으면 그 자리에서 알리고 버린다.
  ///
  /// 전에는 10분짜리를 골라도 그대로 열리고, 구간과 제목을 다 적은 뒤 '저장'을
  /// 눌러야 '5분 이하 영상만 넣을 수 있어요'가 떴다. 적은 것이 모두
  /// 헛일이었다(손님 눈 목록 29 '무2', 12-26). 옮기기 전에 봐서 고르던 영상도
  /// 그대로 남는다.
  Future<bool> _refuseTooLong(String rawPath, int? lengthMs) async {
    if (lengthMs == null || lengthMs <= ClipValidator.maxDurationMs) {
      return false;
    }
    await staging.discardPickerCopy(rawPath);
    if (!editorClosed) showToast(tooLongToPick(rawPath));
    return true;
  }

  /// 앱에는 자르는 곳이 없으니, 긴 영상을 고른 사람에게 어떻게 하면 되는지까지
  /// 말한다. 한 시간짜리를 고르면 안 된다는 말만 나와 거기서 끝이었다(손님 눈
  /// 목록 38 '페2', 12-26). 사진 앱은 음성을 못 자르니 음성에는 붙이지 않는다.
  static String tooLongToPick(String path) => [
        ClipValidator.tooLongMessage(),
        if (!pickableAudioExtensions
            .contains(path.substring(path.lastIndexOf('.') + 1).toLowerCase()))
          '사진 앱에서 쓸 부분만 잘라 주세요.',
      ].join(' ');

  /// 편집 화면을 닫은 뒤인지. 닫은 뒤에 온 영상은 버린다.
  bool get editorClosed => false;

  /// 사본을 만드는 동안 화면을 닫았으면 그 사본을 버린다. 전에는 닫은 화면에
  /// 값을 적으려다 넘어져, 다른 화면에서 '영상을 가져오지 못했어요'가 떴다.
  Future<bool> _leftWhilePicking(String rawPath) async {
    if (!editorClosed) return false;
    await staging.discardPickerCopy(rawPath);
    return true;
  }

  /// 영상을 가져오다 실패했을 때 하는 말. 고르기 플러그인은 까닭을 알려 주지
  /// 않아서(`unknown_path`) 가장 흔한 까닭을 함께 적는다.
  static const String pickFailedMessage =
      '영상을 가져오지 못했어요. 폰 저장 공간이 모자라면 이럴 수 있어요.';

  /// 고르다 실패해도 말없이 넘어가지 않고, 쓰다 만 사본을 치운다(손님 눈 목록 4
  /// '어', 2026-12-24 에뮬레이터).
  ///
  /// 폰이 거의 찼을 때 영상을 고르면 고르기 플러그인이 임시 사본을 쓰다 멈추고,
  /// 반쯤 쓴 사본이 남아 저장 공간이 0이 됐다. 화면에는 아무 말도 없었고, 1~2초
  /// 뒤 Firestore가 제 캐시를 못 써서 앱이 통째로 꺼졌다. 남은 사본부터 지워
  /// 공간을 돌려놓고 까닭을 알린다.
  ///
  /// 새 영상을 기다리는 사이에는 또 고르지 않는다. 고르기 플러그인은 한 번에
  /// 하나만 받아서 둘 가운데 하나를 오류로 끝내고, 여기서 사본을 치우면 받고 있던
  /// 영상까지 사라졌다(12-29).
  Future<void> _pickSafely(Future<void> Function() pick) async {
    if (_isReplacing) {
      showToast('새 영상을 불러오는 중이에요. 끝나면 또 바꿀 수 있어요.');
      return;
    }
    final back = _showCopying();
    try {
      await pick();
    } catch (error) {
      AppLogger.w('[EditFile] 영상을 가져오지 못했어요: $error');
      await clearPickerLeftovers();
      if (editorClosed) return;
      showToast(isDiskFullError(error) ? diskFullMessage : pickFailedMessage);
    } finally {
      back.dispose();
      if (_isVideoLoading || _isReplacing) {
        _isVideoLoading = false;
        _isReplacing = false;
        notifyListeners();
      }
    }
  }

  /// 고른 뒤 사본을 만드는 동안 '불러오는 중'을 보인다.
  ///
  /// 폰은 고른 영상을 통째로 한 벌 베껴 앱에 넘긴다. 한 시간짜리면 한참 걸리는데
  /// 그동안 화면이 영상 고르기 그대로라, 안 골라진 줄 알고 또
  /// 눌렀다(손님 눈 목록 38 '페2', 12-26 에뮬레이터 179MB에 30초).
  ///
  /// 고르기 창에서 앱으로 돌아온 때에 켠다. 고르기 창은 반만 덮기도 해서 미리
  /// 켜면 고르지도 않은 영상을 불러온다고 보인다.
  ///
  /// 아이폰의 고르기 창은 앱 안에 떠서 돌아왔다는 신호가 없다. 그래서 처음부터
  /// 켜 둔다. 바꾸는 중이면 그만두고 돌아올 수도 있으니 쓰던 화면을 지키고 그 위에
  /// 알린다. 전에는 바꿀 때 아무 표시가 없었다(12-29).
  AppLifecycleListener _showCopying() {
    void show() {
      if (_isVideoLoading || editorClosed) return;
      _isVideoLoading = true;
      notifyListeners();
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (_picked == null) {
        show();
      } else {
        _isReplacing = true;
        notifyListeners();
      }
    }
    return AppLifecycleListener(onResume: show);
  }

  /// 고르기 플러그인이 임시 폴더에 남긴 것을 모두 지운다. 테스트에서 바꿔
  /// 끼울 수 있게 따로 뺐다.
  Future<void> clearPickerLeftovers() async {
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } catch (_) {/* 못 지워도 알림은 낸다 */}
  }

  /// 고른 파일을 스테이징으로 옮기고, 고르기 플러그인이 임시 폴더에 둔 사본은
  /// 지운다(안드로이드 점검 100번 — 고를 때마다 영상 크기 두 배가 쌓였다).
  Future<String> _stage(String rawPath, String name) async {
    final stagedPath =
        await staging.stageFromPath(rawPath, suggestedName: name);
    await staging.discardPickerCopy(rawPath);
    return stagedPath;
  }

  /// 편집 화면을 닫을 때 부른다. 저장하지 않은 스테이징 영상을 지운다.
  ///
  /// 저장하면 `finalize`가 옮기며 지우지만, 저장 없이 '나가기'로 닫으면 지울
  /// 곳이 없어 남았다(`sweepOld`는 부르는 곳이 없다). 초안은 앱이 다시 열 수
  /// 없으니(점검 52번) 남겨도 쓸 데가 없다(안드로이드 점검 100번, 12-21).
  ///
  /// [keepPicked]면 다시 열 클립의 영상은 두고, 자르기 전 긴 영상만 지운다.
  void discardStagedOnClose({bool keepPicked = false}) {
    if (!keepPicked) {
      _waveformRequestId++;
      _cleanupTempPcm();
    }
    final asking = _askingPath;
    final kept = {_picked?.path, _originalStagedPath};
    unawaited(_discardStaged([
      if (asking != null) asking,
      for (final path in _stagedPaths)
        if (!keepPicked || !kept.contains(path)) path,
    ]));
  }

  /// 화면에 걸었으면 true. 못 열면 까닭을 알리고, 쓰던 것은 그대로 둔다.
  Future<bool> _afterPick({
    required String path,
    required String name,
    required int size,
    int? lengthMs,
  }) async {
    if (editorClosed) return false;
    _isVideoLoading = true;
    notifyListeners();

    String effectivePath = path;
    try {
      effectivePath = await audioToVideo.ensureMp4(path);
    } catch (e, st) {
      _isVideoLoading = false;
      notifyListeners();
      AppLogger.e('오디오를 영상으로 변환 실패', error: e, stackTrace: st);
      showToast(
          userErrorMessage(e, fallback: '오디오 파일을 열지 못했어요. 다른 파일로 다시 시도해 주세요.'));
      return false;
    }

    // 원본 경로 보존 (STT에서 이중 변환 방지용)
    _originalStagedPath = path;
    _picked = PlatformFile(name: name, size: size, path: effectivePath);
    _thumb = null;

    await _setThumb(effectivePath);
    // 고를 때 잰 길이를 쓴다. 음성을 영상으로 바꿨으면 다시 잰다.
    final ms = (effectivePath == path ? lengthMs : null) ??
        await _probeDurationMs(effectivePath);
    if (ms != null) {
      durationCtl.text = ms.toString();
    }
    _isVideoLoading = false;
    notifyListeners();

    // 비디오 로딩 후 파형 추출 (1회 수행)
    _extractWaveform(effectivePath);
    return true;
  }

  Future<void> setExistingFile(String relPath) async {
    _isVideoLoading = true;
    notifyListeners();

    final docsDir = await getApplicationDocumentsDirectory();
    final absPath =
        relPath.startsWith('/') ? relPath : '${docsDir.path}/$relPath';

    final file = File(absPath);
    if (!await file.exists()) {
      _isVideoLoading = false;
      notifyListeners();
      showToast('영상 파일이 없어요. 다시 골라 주세요.');
      return;
    }

    final stat = await file.stat();
    final name = absPath.split('/').last;

    _picked = PlatformFile(name: name, size: stat.size, path: absPath);
    _source = null;
    _part = null;
    _partFromMs = 0;
    _thumb = null;

    await _setThumb(absPath);
    _isVideoLoading = false;
    notifyListeners();

    // 편집 모드 로드 후 파형 추출 (1회 수행)
    _extractWaveform(absPath);
  }

  /// 만들던 클립을 다시 열 때 그 영상을 다시 건다. 그새 치워졌으면 글만 남기고
  /// 영상은 다시 고르게 둔다.
  Future<void> reopenFile(
    String path, {
    String? name,
    String? originalPath,
    int partFromMs = 0,
  }) async {
    if (!await File(path).exists()) return;
    await setExistingFile(path);
    _partFromMs = partFromMs;
    final file = _picked;
    if (file != null && name != null) {
      _picked = PlatformFile(name: name, size: file.size, path: file.path);
    }
    _originalStagedPath = originalPath;
    notifyListeners();
  }

  void removePicked() {
    final staged = _stagedPaths;
    _picked = null;
    _source = null;
    _part = null;
    _partFromMs = 0;
    _thumb = null;
    _originalStagedPath = null;
    _waveformData = null;
    _waveformLoading = false;
    // 아직 돌고 있는 파형 추출이 있으면 그 결과를 버리게 한다. 번호를 올리지
    // 않으면 영상을 지운 뒤에 지운 영상의 파형이 뒤늦게 올라온다.
    _waveformRequestId++;
    _cleanupTempPcm();

    unawaited(_discardStaged(staged));
    notifyListeners();
  }

  Future<void> _setThumb(String path) async {
    final bytes = await extractThumb(path);
    _thumb = bytes;
    notifyListeners();
  }

  Future<int?> _probeDurationMs(String path) async {
    return await extractDuration(path);
  }

  // ── 오디오 파형 추출 ──────────────────────────────────────────────────────

  /// 영상에서 오디오 파형을 뽑는다.
  ///
  /// 호출한 쪽이 await 하지 않는다. 영상을 빠르게 두 번 고르면 ffmpeg 작업이
  /// 겹치는데, 전에는 둘 다 `aw_tmp_audio.pcm` 한 경로에 쓰고 늦게 끝난 쪽이
  /// _waveformData를 덮었다. 그래서 두 번째 영상 밑에 첫 번째 영상의 파형이
  /// 걸리는 일이 있었다.
  ///
  /// 요청마다 번호와 파일 이름을 따로 준다. 자기보다 새 요청이 생겼으면
  /// 결과를 버리고, 자기가 만든 임시 파일은 어떤 경로로 끝나든 자기가 지운다.
  Future<void> _extractWaveform(String videoPath) async {
    final requestId = ++_waveformRequestId;

    _waveformLoading = true;
    _waveformData = null;
    notifyListeners();

    AppLogger.i('[Captioning][Waveform] 파형 추출 시작 path=$videoPath');

    final tmpDir = await getTemporaryDirectory();
    final pcmOut = '${tmpDir.path}/aw_tmp_audio_$requestId.pcm';
    final outFile = File(pcmOut);
    _tempPcmPath = pcmOut;

    try {
      await _deleteQuietly(outFile);

      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        videoPath,
        '-vn',
        '-ac',
        '1',
        '-ar',
        '8000',
        '-f',
        's16le',
        // 넣을 수 있는 길이만큼. 180초만 뽑아서, 3분이 넘는 영상은 앞 3분의
        // 소리가 영상 끝까지 늘어나 파형과 소리가 어긋났다(손님 눈 목록 29
        // '무2', 12-26).
        '-t',
        '${ClipValidator.maxDurationMs ~/ 1000}',
        pcmOut,
      ]);
      final rc = await session.getReturnCode();

      if (requestId != _waveformRequestId) return;

      if (!ReturnCode.isSuccess(rc) || !await outFile.exists()) {
        final logs = await session.getAllLogsAsString();
        AppLogger.w('[Captioning][Waveform] ffmpeg PCM 추출 실패 logs=$logs');
        _waveformLoading = false;
        notifyListeners();
        return;
      }

      AppLogger.d('[Captioning][Waveform] PCM 추출 성공 out=$pcmOut');

      final bytes = await outFile.readAsBytes();
      final data = padWaveform(
          waveformFromPcm(bytes), int.tryParse(durationCtl.text.trim()));

      if (requestId != _waveformRequestId) return;

      AppLogger.i('[Captioning][Waveform] 파형 계산 완료 samples=${data.length}');

      _waveformData = data;
      _waveformLoading = false;
      notifyListeners();
    } catch (e) {
      AppLogger.e('[Captioning][Waveform] 파형 추출 예외', error: e);
      if (requestId != _waveformRequestId) return;
      _waveformLoading = false;
      notifyListeners();
    } finally {
      // 5분 분량이면 5MB쯤 된다. 다 읽었으면 들고 있을 이유가 없다.
      await _deleteQuietly(outFile);
      if (_tempPcmPath == pcmOut) _tempPcmPath = null;
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (e) {
      AppLogger.w('[Captioning][Waveform] 임시 PCM 파일 삭제 실패', error: e);
    }
  }

  Future<void> _cleanupTempPcm() async {
    final path = _tempPcmPath;
    if (path == null) return;
    _tempPcmPath = null;
    await _deleteQuietly(File(path));
  }

  // Mixin 초기화 헬퍼
  (PickVideoUseCase, ExtractThumbnailUseCase, ExtractDurationUseCase)
      initFileDeps() {
    return (
      PickVideoUseCase(
          files: VideoPickerFiles(), gallery: VideoPickerGallery()),
      ExtractThumbnailUseCase(VideoMetaServiceImpl()),
      ExtractDurationUseCase(VideoMetaServiceImpl()),
    );
  }
}

/// 파형 한 점이 맡는 길이(ms). 8kHz에서 160샘플이다.
const int waveformPointMs = 20;

/// 소리가 영상보다 먼저 끝나면 남은 자리를 조용하게 채운다.
///
/// 화면은 점들을 영상 길이에 고르게 편다. 짧은 채로 두면 소리가 뒤로 늘어나
/// 파형과 실제 소리가 어긋난다. 길이를 모르면 그대로 둔다.
List<double> padWaveform(List<double> data, int? durationMs) {
  final missing = (durationMs ?? 0) ~/ waveformPointMs - data.length;
  if (data.isEmpty || missing <= 0) return data;
  return [...data, ...List.filled(missing, 0.0)];
}

/// 16비트 PCM(리틀 엔디언, 모노)을 화면 파형 값(0~1)으로 바꾼다.
///
/// 160샘플(8kHz에서 20ms)마다 제곱 평균 하나를 내고, 가장 큰 값으로 나눠 맞춘다.
/// 소리가 전혀 없으면 모두 0. 마지막 홀수 바이트는 버린다.
///
/// 전에는 mixin 안의 private static이라 테스트로 부를 수 없었다(정리 잡 반복 235).
/// 셈은 그대로다.
List<double> waveformFromPcm(Uint8List bytes) {
  final sampleCount = bytes.length ~/ 2;
  if (sampleCount == 0) return [];

  final byteData = ByteData.sublistView(bytes);
  const int samplesPerPoint = 8 * waveformPointMs;
  final int pointCount = (sampleCount / samplesPerPoint).ceil();
  final result = <double>[];

  for (int i = 0; i < pointCount; i++) {
    final start = i * samplesPerPoint;
    if (start >= sampleCount) break;
    final end = (start + samplesPerPoint).clamp(0, sampleCount);

    double sumSq = 0;
    for (int j = start; j < end; j++) {
      final sample = byteData.getInt16(j * 2, Endian.little).toDouble();
      sumSq += sample * sample;
    }
    final rms = (end > start) ? (sumSq / (end - start)) : 0.0;
    result.add(rms);
  }

  if (result.isEmpty) return [];

  final maxVal = result.reduce((a, b) => a > b ? a : b);
  if (maxVal <= 0) return result.map((_) => 0.0).toList();
  return result.map((v) => (v / maxVal).clamp(0.0, 1.0)).toList();
}
