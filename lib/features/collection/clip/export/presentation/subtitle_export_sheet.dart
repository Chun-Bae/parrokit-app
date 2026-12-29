// '자막 넣어 내보내기' 화면(5차, 사용자 요청).
//
// 백업과 달리 앱 밖으로 가지고 나가는 길이다. 열면 바로 만들기 시작하고, 만드는
// 동안 무엇을 하는지와 얼마나 남았는지 보여 준다. 전에는 같은 말을 먼저 읽히고
// '만들기'를 한 번 더 누르게 했다. 드는 것이 없고 언제든 그만둘 수 있다(12-29).

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:share_plus/share_plus.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/data/subtitle_burn_service.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';

const String subtitleExportTitle = '자막 넣어 내보내기';
const String subtitleExportCancelLabel = '그만두기';
const String subtitleExportShareLabel = '공유하기';
const String subtitleExportRunningText = '원문과 해석을 넣은 영상을 만들고 있어요.';
const String subtitleExportKeepOpenText = '앱을 닫지 말아 주세요.';
const String subtitleExportDoneText = '다 됐어요.';

/// 안드로이드 공유 창에는 기기에 저장하는 칸이 없다(드라이브·메시지·Photos
/// 올리기 등뿐). 그래서 안드로이드엔 저장 단추를 따로 둔다(안드로이드 점검 46번,
/// 12-21).
const String subtitleExportSaveLabel = '기기에 저장';
const String subtitleExportSavedText = '영상을 저장했어요.';
const String subtitleExportFailedText = '만들지 못했어요.';

Future<void> showSubtitleExportSheet(
  BuildContext context, {
  required String videoPath,
  required List<Segment> segments,
  required String clipTitle,
  required Duration videoLength,
  SubtitleBurnService? service,
}) {
  return showAppSheet<void>(
    context: context,
    scrolls: true,
    builder: (_) => SubtitleExportSheet(
      videoPath: videoPath,
      segments: segments,
      clipTitle: clipTitle,
      videoLength: videoLength,
      service: service,
    ),
  ).whenComplete(() {
    // 안드로이드에서는 시스템이 비우지 않는 곳에 만든다. 공유는 사본으로 나가고
    // 저장도 끝났으니 창을 닫으면 치운다. 아이폰은 공유 받은 앱이 원본을 아직
    // 읽을 수 있어 다음에 만들 때 치운다.
    if (Platform.isAndroid) unawaited(SubtitleBurnService.clearWorkDir());
  });
}

class SubtitleExportSheet extends StatefulWidget {
  const SubtitleExportSheet({
    super.key,
    required this.videoPath,
    required this.segments,
    required this.clipTitle,
    required this.videoLength,
    this.service,
    this.canSaveToDevice,
    this.saveToDevice,
  });

  final String videoPath;
  final List<Segment> segments;
  final String clipTitle;
  final Duration videoLength;

  /// 테스트에서 가짜를 넣기 위한 자리.
  final SubtitleBurnService? service;

  /// 기기에 저장 단추를 둘지. 비우면 안드로이드에서만 둔다.
  final bool? canSaveToDevice;

  /// 저장 창을 띄워 [String] 경로의 파일을 저장한다. 저장한 곳을 돌려주고,
  /// 창을 그냥 닫으면 null. 비우면 시스템 저장 창을 쓴다. 테스트용 자리.
  final Future<String?> Function(String path)? saveToDevice;

  @override
  State<SubtitleExportSheet> createState() => SubtitleExportSheetState();
}

enum SubtitleExportStage { running, done, failed }

class SubtitleExportSheetState extends State<SubtitleExportSheet> {
  late final SubtitleBurnService service =
      widget.service ?? SubtitleBurnService();
  SubtitleExportStage stage = SubtitleExportStage.running;
  double progress = 0;
  String? timeLeft;
  String? resultPath;
  String? message;

  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  Future<void> start() async {
    setState(() {
      stage = SubtitleExportStage.running;
      progress = 0;
      timeLeft = null;
      message = null;
    });
    // 몇 분 걸리는데 기다리는 동안 손을 안 댄다. 화면이 꺼지면 아이폰은 만들기도
    // 멈춘다(손님 눈 목록 30 '주2').
    KeepScreenOn.set(this, true);
    final began = DateTime.now();
    final result = await service
        .burn(
          videoPath: widget.videoPath,
          segments: widget.segments,
          clipTitle: widget.clipTitle,
          videoLength: widget.videoLength,
          onProgress: (value) {
            if (!mounted) return;
            setState(() {
              progress = value;
              timeLeft = burnTimeLeft(DateTime.now().difference(began), value);
            });
          },
        )
        .whenComplete(() => KeepScreenOn.set(this, false));
    if (!mounted) return;
    if (result.canceled) return _close();
    setState(() {
      stage = result.isSuccess
          ? SubtitleExportStage.done
          : SubtitleExportStage.failed;
      resultPath = result.path;
      message = result.message;
    });
    // 보내려고 연 창이니 바로 고르게 한다. 안드로이드는 저장이 공유 창에 없어
    // 둘 가운데 고르게 둔다.
    if (result.isSuccess && !canSave) unawaited(share());
  }

  bool _closed = false;

  /// 창을 한 번만 닫는다. 그만두면 누른 쪽과 만들기가 끝난 쪽이 둘 다 닫으려 해서,
  /// 창이 내려가는 사이에 뒤의 클립 화면까지 닫힐 수 있었다(12-29).
  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  /// 그만두라고 눌렀는지. dispose가 또 멈추라고 하지 않게 들고 있는다.
  bool stopped = false;

  Future<void> cancel() async {
    stopped = true;
    await service.cancel();
    _close();
  }

  Future<void> share() async {
    final path = resultPath;
    if (path == null) return;
    try {
      // 클립 제목을 글로 붙이면 아이폰은 영상이 아니라 '글과 문서'로 여긴다. 영상
      // 그림이 안 보이고, 파일에 저장하면 글 파일이 하나 더 생긴다. 제목은 파일
      // 이름에 있다(12-29).
      final shared = await SharePlus.instance.share(ShareParams(
        files: [XFile(path, mimeType: 'video/mp4')],
        sharePositionOrigin: shareOriginOf(context),
      ));
      // 보냈으면 이 창에 더 할 일이 없다. 안드로이드는 창을 닫으면 만든 영상을
      // 지우니, 저장도 할 수 있게 둔다.
      if (shared.status == ShareResultStatus.success && !canSave) _close();
    } catch (e) {
      if (mounted) {
        showToast(userErrorMessage(e, fallback: actionFailedMessage));
      }
    }
  }

  bool get canSave => widget.canSaveToDevice ?? Platform.isAndroid;

  /// 안드로이드 저장 창(SAF)으로 영상을 내보낸다. 백업과 같은 길이다.
  Future<void> save() async {
    final path = resultPath;
    if (path == null) return;
    try {
      final saver = widget.saveToDevice ??
          (String source) => FlutterFileDialog.saveFile(
                params: SaveFileDialogParams(
                  sourceFilePath: source,
                  fileName: source.split(Platform.pathSeparator).last,
                  mimeTypesFilter: const ['video/mp4'],
                ),
              );
      final saved = await saver(path);
      // 저장 창을 그냥 닫으면 null이 온다. 알리지 않는다.
      if (saved != null && mounted) showToast(subtitleExportSavedText);
    } catch (e) {
      if (mounted) showToast(userErrorMessage(e, fallback: saveFailedMessage));
    }
  }

  String get bodyText => switch (stage) {
        SubtitleExportStage.running =>
          '$subtitleExportRunningText $subtitleExportKeepOpenText',
        SubtitleExportStage.done => subtitleExportDoneText,
        SubtitleExportStage.failed => message ?? subtitleExportFailedText,
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 만드는 동안에는 '그만두기'로만 닫는다. 잘못 밀어 몇 분을 버리지 않게.
    return PopScope(
      canPop: stage != SubtitleExportStage.running,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(subtitleExportTitle, style: context.texts.titleLarge),
              const SizedBox(height: 6),
              Text(
                bodyText,
                key: const ValueKey('subtitle-export-body'),
                style: context.texts.bodyReading
                    .copyWith(color: cs.onSurfaceVariant),
              ),
              if (stage == SubtitleExportStage.running) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  key: const ValueKey('subtitle-export-progress'),
                  value: progress == 0 ? null : progress,
                  minHeight: 8,
                ),
                const SizedBox(height: 6),
                Text(
                    [
                      '${(progress * 100).round()}%',
                      if (timeLeft != null) timeLeft!,
                    ].join(' · '),
                    style: context.texts.labelSmall
                        .copyWith(color: cs.onSurfaceVariant)),
              ],
              const SizedBox(height: 20),
              if (stage == SubtitleExportStage.running)
                OutlinedButton(
                  key: const ValueKey('subtitle-export-cancel'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: cancel,
                  child: const Text(subtitleExportCancelLabel),
                )
              else if (stage == SubtitleExportStage.done)
                FilledButton(
                  key: const ValueKey('subtitle-export-share'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: share,
                  child: const Text(subtitleExportShareLabel),
                )
              else if (stage == SubtitleExportStage.failed)
                FilledButton(
                  key: const ValueKey('subtitle-export-retry'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: start,
                  child: const Text('다시 시도'),
                ),
              if (stage == SubtitleExportStage.done && canSave) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('subtitle-export-save'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: save,
                  child: const Text(subtitleExportSaveLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    // 창을 닫으면 굽던 것도 멈춘다. 만든 파일은 다음에 만들 때 치운다.
    if (stage == SubtitleExportStage.running && !stopped) {
      unawaited(service.cancel());
    }
    KeepScreenOn.set(this, false);
    super.dispose();
  }
}

/// 영상 파일이 있는지 미리 본다. 없으면 시트를 띄우지 않는다.
Future<bool> videoExists(String path) => File(path).exists();
