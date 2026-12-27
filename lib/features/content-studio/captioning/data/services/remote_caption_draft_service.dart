import 'package:parrokit/core/shared/utils/write_whole_file.dart';
import 'package:parrokit/core/infrastructure/services/work_files.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/features/content-studio/shared/server_charge.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
// ============================================================================
// lib/features/content-studio/captioning/data/services/remote_caption_draft_service.dart
// ============================================================================
//
// [역할]
// 자동 자막 생성을 R2 업로드 + Cloud Functions 경유로 요청합니다.
//
// [레이어]
// Data Layer > Services
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/request_id.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/clip_form_data.dart';
import '../adapters/asr_engine.dart';
import '../ports/caption_draft_port.dart';

/// 서버 기반 자동 자막 생성 실패.
class RemoteCaptionDraftException implements Exception {
  const RemoteCaptionDraftException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Firebase Functions 기반 자동 자막 초안 생성 서비스.
class RemoteCaptionDraftService implements CaptionDraftGenerator {
  RemoteCaptionDraftService({
    required this.engine,
    FirebaseAuth? auth,
    UserFileStorage? storage,
    FirebaseFunctions? functions,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _storage = storage ?? UserFileStorage.instance,
        _functions = functions ?? FirebaseFunctions.instance;

  /// 길이 한도는 ClipValidator 한 곳에서 정한다(5차 434).
  static const int maxCaptionDurationMs = ClipValidator.maxDurationMs;

  /// 서버가 받는 파일 크기(`MAX_CAPTION_FILE_BYTES`).
  static const int maxUploadBytes = 30 * 1024 * 1024;

  final AsrEngine engine;
  final FirebaseAuth _auth;
  final UserFileStorage _storage;
  final FirebaseFunctions _functions;

  /// 아직 끝나지 않은 자막 청에 붙은 요청 id. 서버가 장부 키(`caption_{id}`)로 쓴다.
  ///
  /// TTS와 같은 까닭으로 들고 있다(6차 반복 56). 서버는 **만들기 전에** 값 전체를
  /// 깎고 같은 키가 또 오면 다시 깎지 않는데, 전에는 부를 때마다 새 uuid를 만들어
  /// 그 장치를 꺼 버렸다. 같은 파일을 다시 누르면 패롯이 또 깎인다.
  ///
  /// 시간 초과가 9분이라 TTS보다 드물지만, 같은 꼴이라 같이 고친다.
  final Map<String, String> _pendingRequestIds = {};

  /// 위의 id를 기기에도 적어 두는 자리. 서버는 만들기 **전에** 깎는데, 만드는
  /// 동안 앱을 나갔다가 폰이 앱을 꺼 버리면 메모리의 id가 사라졌다. 고르던
  /// 영상은 다시 열리므로 다시 누르면 같은 자막에 패롯이 또 깎였다(손님 눈
  /// 목록 30 '주2', 12-26). 한 번에 하나만 만드니 마지막 것 하나만 적는다.
  static String _pendingPrefsKey(String uid) =>
      'parrokit.caption.pending_request.v1.$uid';

  /// 서버가 스스로 돌려주는 까닭들. 연결이 끊겨서는 나오지 않는다.
  static const _serverRefused = {
    'invalid-argument',
    'failed-precondition',
    'resource-exhausted',
    'permission-denied',
    'unauthenticated',
  };

  Future<String> _requestIdFor(String uid, String pendingKey) async {
    final known = _pendingRequestIds[pendingKey];
    if (known != null) return known;
    var id = newLedgerRequestId('cap');
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingPrefsKey(uid));
      final saved = raw == null ? null : jsonDecode(raw);
      if (saved is Map && saved['of'] == pendingKey && saved['id'] is String) {
        id = saved['id'] as String;
      } else {
        await prefs.setString(
            _pendingPrefsKey(uid), jsonEncode({'of': pendingKey, 'id': id}));
      }
    } catch (error) {
      // 적어 두지 못하면 전처럼 앱이 살아 있는 동안만 기억한다.
      AppLogger.w('[Captioning] 요청 id를 적어 두지 못했어요: $error');
    }
    return _pendingRequestIds[pendingKey] = id;
  }

  Future<void> _forgetRequestId(String uid, String pendingKey) async {
    final id = _pendingRequestIds.remove(pendingKey);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingPrefsKey(uid));
      if (raw == null || id == null || !raw.contains(id)) return;
      await prefs.remove(_pendingPrefsKey(uid));
    } catch (error) {
      AppLogger.w('[Captioning] 적어 둔 요청 id를 못 지웠어요: $error');
    }
  }

  @override
  Future<DraftResult> generate({
    required String filePath,
    required int durationMs,
    void Function(int current, int total, String message)? onProgress,
  }) async {
    if (durationMs <= 0 || durationMs > maxCaptionDurationMs) {
      throw ArgumentError(ClipValidator.tooLongMessage());
    }

    final user = _auth.currentUser;
    if (user == null) {
      throw ArgumentError('로그인이 필요해요.');
    }

    final normalizedPath =
        filePath.startsWith('file://') ? filePath.substring(7) : filePath;
    final uploadPath = await _ensureWav(normalizedPath);
    final file = File(uploadPath);
    final shouldDeleteUploadFile = uploadPath != normalizedPath;

    if (!await file.exists()) {
      throw ArgumentError('자동 자막 파일을 찾을 수 없습니다.');
    }

    // 같은 파일을 다시 누르면 같은 id를 보낸다. 끝나면 지운다.
    final pendingKey = '$normalizedPath|$durationMs';
    final requestId = await _requestIdFor(user.uid, pendingKey);
    final extension = p.extension(uploadPath).toLowerCase();
    final storagePath =
        'caption-inputs/${user.uid}/$requestId/source${extension.isEmpty ? '.bin' : extension}';
    final contentType = lookupMimeType(uploadPath) ?? 'audio/wav';

    try {
      onProgress?.call(0, 1, '파일 업로드 중');
      await _storage.uploadFile(
        file,
        path: storagePath,
        contentType: contentType,
      );
      onProgress?.call(1, 1, EditStrings.sttRunningLabel);
      final callable = _functions.httpsCallable(
        'generateCaptions',
        options: HttpsCallableOptions(timeout: const Duration(minutes: 9)),
      );
      final result = await callable.call<Map<String, dynamic>>({
        'storagePath': storagePath,
        'engine': 'whisper',
        'durationMs': durationMs,
        // 패롯은 서버가 자막을 만든 뒤 깎는다. 모자라면 가진 만큼만 깎는다.
        serverChargeField: true,
        requestIdField: requestId,
      });

      final segments = _parseSegments(result.data['segments']);
      final coinCost = (result.data[chargedParrotsField] as num?)?.toInt() ?? 0;
      // 서버가 받아들였고 자막도 받았다. 같은 id를 다시 쓸 일은 없다.
      await _forgetRequestId(user.uid, pendingKey);
      return DraftResult(segments: segments, coinCost: coinCost);
    } on FirebaseFunctionsException catch (e) {
      // 서버가 못 한다고 답했으면 안 깎았거나 돌려준 뒤다. 끊긴 것만 남긴다.
      if (_serverRefused.contains(e.code)) {
        await _forgetRequestId(user.uid, pendingKey);
      }
      throw RemoteCaptionDraftException(_messageForFunctionsError(e));
    } on UserFileStorageException catch (e) {
      throw RemoteCaptionDraftException(e.message);
    } finally {
      if (shouldDeleteUploadFile) {
        await file.delete().catchError((_) => file);
      }
    }
  }

  Future<String> _ensureWav(String path) async {
    final extension = p.extension(path).toLowerCase();
    // 녹음기가 만든 큰 wav는 5분이 안 돼도 서버가 받는 크기를 넘는다. 전에는 다
    // 올린 뒤에야 거절됐다. 그런 것은 다른 소리처럼 작게 바꿔 보낸다.
    if (extension == '.wav') {
      final file = File(path);
      // 없는 파일은 부른 쪽이 까닭을 말한다.
      if (!await file.exists() || await file.length() <= maxUploadBytes) {
        return path;
      }
    }

    final tempDirectory = await workDirectory();
    final wavPath =
        '${tempDirectory.path}/stt_${DateTime.now().millisecondsSinceEpoch}.wav';
    final command =
        '-hide_banner -loglevel error -y -i "${path.replaceAll('"', r'\"')}" '
        '-map 0:a:0 -map_metadata -1 -af "volume=2" -ac 1 -ar 16000 '
        '-sample_fmt s16 -c:a pcm_s16le "$wavPath"';

    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();

    if (returnCode != null &&
        returnCode.isValueSuccess() &&
        await File(wavPath).exists()) {
      return wavPath;
    }

    final logs = await session.getAllLogsAsString();
    AppLogger.e(
      '[Captioning][RemoteDraft] WAV 변환 실패 rc=${returnCode?.getValue()}\n$logs',
    );
    await deleteFileQuietly(File(wavPath));
    if (isDiskFullError(logs ?? '')) {
      throw const RemoteCaptionDraftException(diskFullMessage);
    }
    throw ArgumentError('자동 자막용 오디오 변환에 실패했습니다.');
  }

  String _messageForFunctionsError(FirebaseFunctionsException error) {
    final reason = koreanReason(error.message);
    // 우리 말이 실린 internal은 서버가 만들다 실패해 패롯을 돌려준 뒤다. 답을 못
    // 받은 internal은 말이 없으니 여기로 오지 않는다(손님 눈 목록 37 '메2').
    if (reason != null && error.code == 'internal') {
      return EditStrings.sttRefundedMessage;
    }
    if (reason != null) return reason;

    return switch (error.code) {
      // 아래 네 가지는 모두 서버 쪽 사정이다. 사용자가 고칠 수 없으니
      // 무엇을 확인하라고 시키지 않는다(5차 428).
      'resource-exhausted' => EditStrings.sttServerProblemMessage,
      'unauthenticated' => '로그인이 필요해요.',
      'permission-denied' => EditStrings.sttServerProblemMessage,
      'invalid-argument' => EditStrings.sttBadInputMessage,
      'failed-precondition' => EditStrings.sttServerProblemMessage,
      _ => EditStrings.sttFailedMessage,
    };
  }

  List<SegmentInput> _parseSegments(dynamic source) {
    if (source is! List) return const [];

    return source.whereType<Map>().map((item) {
      return SegmentInput(
        start: (item['start'] ?? '').toString(),
        end: (item['end'] ?? '').toString(),
        original: (item['original'] ?? '').toString(),
        pron: (item['pron'] ?? '').toString(),
        ko: (item['ko'] ?? '').toString(),
      );
    }).toList(growable: false);
  }
}
