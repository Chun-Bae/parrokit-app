// ============================================================================
// lib/features/player/presentation/clip_player_screen.dart
// ============================================================================
//
// [역할]
// 클립 플레이어 화면 (MVVM 패턴).
// ViewModel에서 상태와 로직을 관리하고, View는 UI만 담당.
//
// [레이어]
// Presentation Layer - View
//
// [구성 요소]
// - ClipPlayerViewModel: 상태 및 로직 관리
// - SegmentTimeline, SegmentList, CircleIconButton 등: UI 위젯
// ============================================================================

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart'
    show sentenceMaxLength;
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart' show clipToLength;
import 'package:parrokit/core/content/pasted_text.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart'
    show showSentenceDetails;
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart'
    show addSentenceFlow;
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/shared/theme/system_bars_style.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/features/collection/clip/export/presentation/subtitle_export_sheet.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/player/native_player.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';

import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/collection/clip/player/domain/player_state.dart';

import 'clip_player_view_model.dart';
import 'pause_each_line_hint.dart';
import 'widgets/circle_icon_button.dart';
import 'widgets/segment_timeline.dart';
import 'widgets/toggle_pill.dart';
import 'widgets/segment_list.dart';
import 'widgets/speed_menu.dart';
import 'widgets/fullscreen_back_guard.dart';
import 'widgets/fullscreen_insets.dart';
import 'line_sentences.dart';
import 'widgets/line_words_sheet.dart';
import 'widgets/portrait_player_layout.dart';
import 'widgets/subtitle_overlay.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/utils/shared_text.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_downloads.dart';
import 'package:parrokit/features/collection/clip/clip_opening.dart';
import 'package:parrokit/features/collection/clip/missing_video_text.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';

/// 클립 플레이어 화면.
///
/// [ClipPlayerViewModel]을 ChangeNotifierProvider로 주입하고,
/// [_ClipPlayerView]에서 UI를 렌더링.
class ClipPlayerScreen extends StatelessWidget {
  const ClipPlayerScreen({
    super.key,
    required this.clipId,
    this.initialIndex,
  });

  final int clipId;

  /// 여기부터 열 줄. null이면 보던 자리에서 잇는다.
  final int? initialIndex;

  @override
  Widget build(BuildContext context) {
    // 새 플레이어는 이제 늘 쓴다(사용자 결정 2026-11-16). 스위치는 없앴다.
    final useNative = nativePlayerSupported;
    final borrowed = useNative
        ? context.read<ClipPlaybackHolder>().engineFor(
              clipId: clipId,
              title: '',
            )
        : null;
    return ChangeNotifierProvider(
      create: (ctx) => ClipPlayerViewModel(
        clipId: clipId,
        clipProvider: ctx.read<ClipProvider>(),
        // 나가면 소리를 여기로 넘기고, 다시 들어오면 돌려받는다(5차).
        background: ctx.read<BackgroundPlaybackProvider>(),
        initialIndex: initialIndex,
        // 새 플레이어를 켰으면 앱이 들고 있는 그것으로 돈다. 화면을 나가도
        // 계속 돌고, 다시 들어오면 그 자리에서 이어 본다(5차 4단계).
        engine: borrowed?.engine,
        engineAlreadyLoaded: borrowed?.loaded ?? false,
      ),
      child: _ClipPlayerView(clipId: clipId),
    );
  }
}

/// 플레이어 View (ViewModel 구독).
class _ClipPlayerView extends StatefulWidget {
  const _ClipPlayerView({required this.clipId});

  final int clipId;

  @override
  State<_ClipPlayerView> createState() => _ClipPlayerViewState();
}

class _ClipPlayerViewState extends State<_ClipPlayerView>
    with WidgetsBindingObserver
    implements EarphoneTarget {
  late final LineSentences _sentences;

  @override
  bool get earphonePlaying =>
      mounted && context.read<ClipPlayerViewModel>().isPlaying;

  /// 편집처럼 위에 다른 화면이 덮여 있으면 멈추기만 하고 새로 틀지 않는다.
  @override
  void earphoneToggle() {
    if (!mounted) return;
    if (!earphonePlaying && ModalRoute.of(context)?.isCurrent != true) return;
    final vm = context.read<ClipPlayerViewModel>();
    unawaited(!earphonePlaying && EarphoneButtons.appAway
        ? vm.continueWhileAway()
        : vm.playPause());
  }

  @override
  void earphoneSkip(int step) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (EarphoneButtons.appAway) return;
    final vm = context.read<ClipPlayerViewModel>();
    unawaited(step < 0 ? vm.prevSegment() : vm.nextSegment());
  }

  @override
  void initState() {
    super.initState();
    final user = context.read<UserProvider?>()?.currentUser;
    _sentences = LineSentences(
        accountId: user?.id ?? guestAccountId, author: user?.displayName ?? '');
    WidgetsBinding.instance.addObserver(this);
    sharedTextWindowOpen.addListener(_onSharedTextWindow);
    // 앱을 내려도 스스로 이어 가는 플레이어(아이폰)는 이어폰 단추도 스스로 받는다.
    if (!context.read<ClipPlayerViewModel>().engine.keepsPlayingInBackground) {
      EarphoneButtons.add(this);
    }

    // 최근 본 클립 기록
    Future.microtask(() {
      if (!mounted) return;
      context.read<ClipActivityProvider>().logRecent(widget.clipId);
    });
  }

  /// 고치기 화면을 듣던 구간부터 열고, 저장했으면 다시 읽는다.
  Future<void> _edit(ClipPlayerViewModel vm) async {
    final changed = await context.push<bool>(
        AppRoutes.clipsEditPathOf(widget.clipId, segment: vm.segIndex));
    if (changed == true && mounted) await vm.reloadAfterEdit();
  }

  void _onSharedTextWindow() => unawaited(context
      .read<ClipPlayerViewModel>()
      .setCovered(sharedTextWindowOpen.value));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final vm = context.read<ClipPlayerViewModel>();
    vm.handleAppLifecycleChange(state);
  }

  @override
  void dispose() {
    _sentences.dispose();
    EarphoneButtons.remove(this);
    sharedTextWindowOpen.removeListener(_onSharedTextWindow);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ClipPlayerViewModel>();
    final t = Theme.of(context);
    final cs = t.colorScheme;

    // 테마 색상 (항상 light 모드로 고정)
    const isLight = true;
    final bg = cs.surface;
    final fg = cs.onSurface;

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    // 로딩 상태
    if (vm.isLoading) {
      return Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: fg,
          // 받는 동안 다른 클립을 연 것이 아닌지 알 수 있게 이름부터 보인다.
          title: ValueListenableBuilder(
            valueListenable: clipDownloads,
            builder: (_, downloads, __) {
              final title = downloads[vm.clipId]?.title ?? '';
              return Text(title.isEmpty ? '재생' : title);
            },
          ),
        ),
        body: ClipOpening(clipId: vm.clipId),
      );
    }

    // 클립 없음
    if (vm.errorMessage != null) {
      return Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: fg,
          title: const Text('재생'),
        ),
        body: Center(
          child: SingleChildScrollView(
            // 인터넷이 돌아오면 저절로 다시 연다.
            child: vm.needsInternet
                ? LoadFailedState(offline: true, onRetry: vm.retry)
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(vm.errorMessage!, textAlign: TextAlign.center),
                        if (vm.videoMissing) ...[
                          const SizedBox(height: 16),
                          FilledButton(
                            key: const ValueKey('player-pick-video-again'),
                            onPressed: () => _edit(vm),
                            child: const Text('영상 다시 고르기'),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ),
      );
    }

    if (vm.clip == null || vm.segments.isEmpty) {
      return Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: fg,
          title: Text(vm.clip?.title ?? '재생'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                vm.clip == null
                    ? clipNotFoundMessage
                    : clipHasNoSegmentsMessage,
                textAlign: TextAlign.center,
              ),
              if (vm.clip != null) ...[
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('player-add-segments'),
                  onPressed: () => _edit(vm),
                  child: const Text('자막 넣기'),
                ),
              ],
            ]),
          ),
        ),
      );
    }

    // 전체 화면에서 뒤로는 전체 화면만 닫는다(안드로이드 점검 44번).
    return FullscreenBackGuard(
      fullscreen: vm.isFullscreen,
      onExitFullscreen: vm.toggleFullscreen,
      child: Scaffold(
        backgroundColor: vm.isFullscreen ? Colors.black : bg,
        appBar: vm.isFullscreen
            ? null
            : AppBar(
                backgroundColor: bg,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                foregroundColor: fg,
                title: Text(vm.appBarTitle),
                // 플레이어에서 바로 고친다(5차). 예전엔 목록에서 밀어야만 '편집'이
                // 보여서, 보다가 고칠 데를 찾으면 나갔다가 다시 찾아야 했다.
                actions: [
                  if (vm.clip != null && vm.segments.isNotEmpty)
                    IconButton(
                      key: const ValueKey('player-export-subtitles'),
                      tooltip: subtitleExportTitle,
                      // 문장 공유와 같은 그림. 전에는 반짝이가 든 영상 그림이라
                      // 영상을 보내는 단추로 안 보였다(손님 눈 목록 36 '히2').
                      icon: const Icon(Icons.ios_share_rounded),
                      onPressed: () async {
                        vm.engine.pause();
                        final path = await vm.resolvedSourcePath();
                        if (!context.mounted) return;
                        if (!await videoExists(path)) {
                          if (!context.mounted) return;
                          // 서버에만 있고 아직 안 받은 클립이면 그렇게 알린다.
                          showToast(missingVideoHint(vm.clip?.storageMode ??
                              ClipStorageConstants.storageModeLocal));
                          return;
                        }
                        if (!context.mounted) return;
                        await showSubtitleExportSheet(
                          context,
                          videoPath: path,
                          segments: vm.segments,
                          clipTitle: vm.clip!.title,
                          videoLength:
                              Duration(milliseconds: vm.clip!.durationMs),
                        );
                      },
                    ),
                  if (vm.clip != null)
                    IconButton(
                      key: const ValueKey('player-edit'),
                      tooltip: '편집',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () {
                        vm.engine.pause();
                        _edit(vm);
                      },
                    ),
                ],
              ),
        body: vm.isFullscreen
            ? _buildFullscreenBody(context, vm, isLight)
            : isLandscape
                ? _buildLandscapeBody(context, vm, bg, fg, isLight)
                : _buildPortraitBody(context, vm, bg, fg, isLight),
      ),
    );
  }

  /// 클립에는 언어 칸이 없다. 줄 전체를 보고 어느 언어에 담을지 고른다.
  static String _languageOf(ClipPlayerViewModel vm, int index) =>
      guessLanguages([for (final s in vm.segments) s.original],
          language: AppConfig.homeLanguage)[index];

  /// 자막 줄을 내 문장으로 담는다. 여러 줄을 이어서 담을 수 있게 영상은 멈추지
  /// 않는다. 이미 담은 줄이면 그 문장을 연다 - 여기서 바로 빼면 쌓은 연습 기록이
  /// 끊긴다.
  Future<void> _saveSentence(ClipPlayerViewModel vm, int index) async {
    final segment = vm.segments[index];
    final language = _languageOf(vm, index);
    final accountId = _sentences.accountId;
    if (_sentences.savedOf(segment) case final sentence?) {
      vm.engine.pause();
      return showSentenceDetails(context,
          sentence: sentence, accountId: accountId);
    }
    if (LineSentences.tooLong(segment)) {
      vm.engine.pause();
      await addSentenceFlow(
        context,
        accountId: accountId,
        language: language,
        initialText:
            clipToLength(tidyPastedText(segment.original), sentenceMaxLength),
        initialTranslation: segment.trans.trim(),
        initialCut: true,
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await _sentences.save(segment, language: language);
      if (saved == null) return;
      showUndoToast(
        messenger,
        sentenceAddedMessage(
            added: true, language: language, current: AppConfig.homeLanguage),
        onUndo: () => MySentenceStore.remove(accountId, saved.id),
      );
    } catch (_) {
      showToast(sentenceSaveFailedMessage);
    }
  }

  /// 자막 줄에서 모르는 단어를 골라 내 단어로 담는다. 고르는 동안 영상을 멈춘다.
  Future<void> _saveWord(ClipPlayerViewModel vm, int index) async {
    vm.engine.pause();
    final segment = vm.segments[index];
    final language = _languageOf(vm, index);
    await showAppSheet<void>(
      context: context,
      builder: (_) => LineWordsSheet(
        accountId:
            context.read<UserProvider?>()?.currentUser?.id ?? guestAccountId,
        language: language,
        text: segment.original.trim(),
        translation: segment.trans.trim(),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Fullscreen Body
  // ─────────────────────────────────────────────────────────────────

  Widget _buildFullscreenBody(
    BuildContext context,
    ClipPlayerViewModel vm,
    bool isLight,
  ) {
    // 바탕이 검으니 상태 줄·아래 내비게이션 줄도 밝은 아이콘으로(81번 — 셸의
    // 밝은 테마 값이 남아 검은 영상 위 상태 줄 아이콘이 검었다).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          appSystemBarsStyle(Brightness.dark, navigationBarColor: Colors.black),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          vm.showOverlayTemporarily();
          vm.playPause();
        },
        child: Builder(builder: (context) {
          final rotated = shouldRotateFullscreenVideo(
              screen: MediaQuery.sizeOf(context),
              videoAspect: vm.engine.aspectRatio);
          // 셸 Scaffold가 아래 여백을 지워 이 안의 MediaQuery는 0이다 — 창의
          // 여백을 직접 읽는다.
          final inset = fullscreenRotatedInsets(
              MediaQueryData.fromView(View.of(context)).padding,
              rotated: rotated);
          return RotatedBox(
            quarterTurns: rotated ? 1 : 0,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 비디오
                Positioned.fill(
                  child: vm.isBackground
                      ? Container(color: Colors.black)
                      : Builder(builder: (context) {
                          final engine = vm.engine;
                          if (!engine.isReady) {
                            return Container(color: Colors.black);
                          }
                          return FullscreenVideoFrame(
                              videoSize: engine.size, child: engine.surface());
                        }),
                ),

                // 자막
                if (vm.showSubtitles)
                  SubtitleOverlay(
                    ja: vm.currentSegment.original,
                    pron: vm.currentSegment.pron,
                    ko: vm.currentSegment.trans,
                    bottomInset: inset.bottom,
                    videoAspect: vm.engine.aspectRatio,
                  ),

                // 풀스크린 토글. 전에는 맞은편 구석에 '전체 화면 닫기'(X)도 있었다.
                // 둘이 같은 일을 했다(12-28).
                Positioned(
                  right: 12 + inset.right,
                  bottom: 12 + inset.bottom,
                  child: AnimatedOpacity(
                    opacity: vm.overlayVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 250),
                    child: IgnorePointer(
                      ignoring: !vm.overlayVisible,
                      child: IconButton(
                        tooltip: '전체 화면 끝내기',
                        icon: const Icon(Icons.fullscreen_exit),
                        color: Colors.white,
                        onPressed: vm.toggleFullscreen,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Landscape Body
  // ─────────────────────────────────────────────────────────────────

  Widget _buildLandscapeBody(
    BuildContext context,
    ClipPlayerViewModel vm,
    Color bg,
    Color fg,
    bool isLight,
  ) {
    final cs = Theme.of(context).colorScheme;
    final engine = vm.engine;
    // 가로에선 아래 조작 줄(구간·반복·자막·속도)이 화면 끝에 붙어 제스처 막대가
    // 그 위로 지나갔다(안드로이드 점검 105번, 12-21). 셸 Scaffold가 아래 여백을
    // 지워 이 안의 MediaQuery는 0이라 창 여백을 직접 읽는다(81번과 같은 까닭).
    final bottomInset =
        MediaQueryData.fromView(View.of(context)).padding.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 왼쪽: 영상 + 타임라인 + 컨트롤
          Expanded(
            child: Column(
              children: [
                // Video
                Flexible(
                  flex: 3,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio:
                          engine.aspectRatio == 0 ? 16 / 9 : engine.aspectRatio,
                      child: _buildVideoStack(context, vm, isLight),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Timeline
                if (engine.isReady)
                  IgnorePointer(
                    ignoring: vm.isBackground,
                    child: SegmentTimeline(
                      engine: engine,
                      start: Duration(milliseconds: vm.currentSegment.startMs),
                      end: Duration(milliseconds: vm.currentSegment.endMs),
                      onSeek: vm.seekTo,
                      segmentScope: vm.scope == PlayScope.segment,
                    ),
                  ),
                const SizedBox(height: 8),

                // Controls
                _buildControls(context, vm, isLight),
              ],
            ),
          ),

          // 오른쪽: 세그먼트 리스트
          Container(
            width: 400,
            decoration: BoxDecoration(
              color: bg,
              border: Border(
                left: BorderSide(
                  color: cs.outline.withValues(alpha: 0.2),
                ),
              ),
            ),
            child: IgnorePointer(
              ignoring: vm.isBackground,
              child: Opacity(
                opacity: vm.isBackground ? 0.4 : 1.0,
                child: ListenableBuilder(
                  listenable: _sentences,
                  builder: (_, __) => SegmentList(
                    segments: vm.segments,
                    currentIndex: vm.segIndex,
                    onTapItem: (i) => vm.jumpToSegment(i, autoplay: true),
                    onSaveWord: (i) => _saveWord(vm, i),
                    onSaveSentence: (i) => _saveSentence(vm, i),
                    isSavedSentence: (s) => _sentences.savedOf(s) != null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Portrait Body
  // ─────────────────────────────────────────────────────────────────

  Widget _buildPortraitBody(
    BuildContext context,
    ClipPlayerViewModel vm,
    Color bg,
    Color fg,
    bool isLight,
  ) {
    final engine = vm.engine;
    final ar = engine.aspectRatio;
    final displayAr = ar == 0 ? 16.0 / 9.0 : ar;
    final isPortraitVideo = displayAr < 1.0;

    final segmentList = IgnorePointer(
      ignoring: vm.isBackground,
      child: Opacity(
        opacity: vm.isBackground ? 0.4 : 1.0,
        child: ListenableBuilder(
          listenable: _sentences,
          builder: (_, __) => SegmentList(
            segments: vm.segments,
            currentIndex: vm.segIndex,
            onTapItem: (i) => vm.jumpToSegment(i, autoplay: true),
            onSaveWord: (i) => _saveWord(vm, i),
            onSaveSentence: (i) => _saveSentence(vm, i),
            isSavedSentence: (s) => _sentences.savedOf(s) != null,
          ),
        ),
      ),
    );

    final top = <Widget>[
      // Video + Subs
      // 세로 영상은 16:9 높이 박스 안에 중앙 배치(pillarbox),
      // 가로 영상은 원래 비율 그대로 표시.
      if (isPortraitVideo)
        AspectRatio(
          aspectRatio: 16.0 / 9.0,
          child: ColoredBox(
            color: Colors.black,
            child: Center(
              child: AspectRatio(
                aspectRatio: displayAr,
                child: _buildVideoStack(context, vm, isLight),
              ),
            ),
          ),
        )
      else
        AspectRatio(
          aspectRatio: displayAr,
          child: _buildVideoStack(context, vm, isLight),
        ),

      // Timeline
      if (engine.isReady)
        IgnorePointer(
          ignoring: vm.isBackground,
          child: SegmentTimeline(
            engine: engine,
            start: Duration(milliseconds: vm.currentSegment.startMs),
            end: Duration(milliseconds: vm.currentSegment.endMs),
            onSeek: vm.seekTo,
            segmentScope: vm.scope == PlayScope.segment,
          ),
        ),
      const SizedBox(height: 8),

      // Controls
      _buildControls(context, vm, isLight),
      const SizedBox(height: 8),
    ];

    // 짧은 창(분할 화면 등)에선 화면 전체를 민다(안드로이드 점검 66번).
    return PortraitPlayerLayout(top: top, list: segmentList);
  }

  // ─────────────────────────────────────────────────────────────────
  // Shared Widgets
  // ─────────────────────────────────────────────────────────────────

  Widget _buildVideoStack(
    BuildContext context,
    ClipPlayerViewModel vm,
    bool isLight,
  ) {
    final engine = vm.engine;

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          // 화면 읽기(TalkBack·VoiceOver)가 이름 없이 '버튼'으로만 읽었다
          // (안드로이드 점검 67번, 12-21).
          child: Semantics(
            label: '영상',
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                vm.showOverlayTemporarily();
                vm.playPause();
              },
              child: vm.isBackground
                  ? Container(color: Colors.black)
                  // 그림이 없는 파일은 뒤가 비쳐 흰 바탕에 흰 자막이 됐다('코2').
                  : ColoredBox(
                      color: Colors.black,
                      child: engine.isReady ? engine.surface() : null,
                    ),
            ),
          ),
        ),

        // 자막
        if (vm.showSubtitles)
          SubtitleOverlay(
            ja: vm.currentSegment.original,
            pron: vm.currentSegment.pron,
            ko: vm.currentSegment.trans,
          ),

        // 풀스크린 토글. 자막이 영상 아래쪽에 깔리므로 위쪽에 둔다. 전에는
        // 오른쪽 아래라서 긴 자막의 마지막 글자 위에 아이콘이 겹쳤다.
        Positioned(
          right: 4,
          top: 4,
          child: AnimatedOpacity(
            opacity: vm.overlayVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 250),
            child: IgnorePointer(
              ignoring: !vm.overlayVisible,
              child: IconButton(
                tooltip: vm.isFullscreen ? '전체 화면 끝내기' : '전체 화면',
                icon: Icon(
                  vm.isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                color: Colors.white,
                onPressed: vm.toggleFullscreen,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildControls(
    BuildContext context,
    ClipPlayerViewModel vm,
    bool isLight,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          // 재생 컨트롤
          Row(mainAxisSize: MainAxisSize.min, children: [
            IgnorePointer(
              ignoring: vm.isBackground,
              child: Opacity(
                opacity: vm.isBackground ? 0.4 : 1.0,
                child: CircleIconButton(
                  icon: Icons.skip_previous_rounded,
                  onTap: vm.prevSegment,
                  tooltip: '이전 구간',
                  isLight: isLight,
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleIconButton(
              icon: (vm.isBackground ? vm.bgPlaying : vm.isPlaying)
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              onTap: vm.playPause,
              tooltip: (vm.isBackground ? vm.bgPlaying : vm.isPlaying)
                  ? '일시정지'
                  : '재생',
              emphasized: true,
              isLight: isLight,
              bg: Colors.transparent,
            ),
            const SizedBox(width: 8),
            IgnorePointer(
              ignoring: vm.isBackground,
              child: Opacity(
                opacity: vm.isBackground ? 0.4 : 1.0,
                child: CircleIconButton(
                  icon: Icons.skip_next_rounded,
                  onTap: vm.nextSegment,
                  tooltip: '다음 구간',
                  isLight: isLight,
                ),
              ),
            ),
          ]),

          // 토글 버튼들. 예전엔 가로 한 줄 스크롤이라 '백그라운드'가 잘리고
          // 속도 버튼은 화면 밖이라 있는 줄도 몰랐다(5차). 넘치면 다음 줄로.
          Wrap(
            key: const ValueKey('player-toggles'),
            spacing: 8,
            runSpacing: 8,
            children: [
              // 구간/전체: 예전에는 알약 하나가 글자('구간'/'전체재생')와 켜짐
              // 색(전체일 때만)을 따로 바꿔 지금 무엇인지 헷갈렸다. 두 칸으로
              // 나눠 지금 고른 쪽만 칠한다.
              IgnorePointer(
                ignoring: vm.isBackground,
                child: Opacity(
                  opacity: vm.isBackground ? 0.4 : 1.0,
                  child: _ScopeSwitch(
                    full: vm.scope == PlayScope.full,
                    onChanged: (full) {
                      if (full != (vm.scope == PlayScope.full)) {
                        vm.toggleScope();
                      }
                    },
                    isLight: isLight,
                  ),
                ),
              ),
              // 한 줄씩 멈춤은 전체 재생에서만 뜻이 있다(구간 재생은 줄 끝에서
              // 반복하거나 멈춘다). 구간일 때는 흐리게 두되, 눌러도 아무 일이
              // 없으면 왜 안 되는지 알 길이 없어 까닭을 말해 준다(5차).
              IgnorePointer(
                ignoring: vm.isBackground,
                child: Opacity(
                  opacity:
                      vm.isBackground || vm.scope != PlayScope.full ? 0.4 : 1.0,
                  child: Builder(builder: (context) {
                    final blockedReason = pauseEachLineDisabledReason(vm.scope);
                    return TogglePill(
                      key: const ValueKey('pause-each-line'),
                      icon: Icons.pause_circle_outline_rounded,
                      label: '한 줄씩 멈춤',
                      active: blockedReason == null && vm.pauseEachLine,
                      onTap: blockedReason == null
                          ? vm.togglePauseEachLine
                          : () => showToast(blockedReason),
                      isLight: isLight,
                    );
                  }),
                ),
              ),
              IgnorePointer(
                ignoring: vm.isBackground,
                child: Opacity(
                  opacity: vm.isBackground ? 0.4 : 1.0,
                  child: TogglePill(
                    icon: Icons.repeat_rounded,
                    label: '반복',
                    active: vm.loopSegment,
                    onTap: vm.toggleLoop,
                    isLight: isLight,
                  ),
                ),
              ),
              IgnorePointer(
                ignoring: vm.isBackground,
                child: Opacity(
                  opacity: vm.isBackground ? 0.4 : 1.0,
                  child: TogglePill(
                    icon: Icons.subtitles_rounded,
                    label: '자막',
                    active: vm.showSubtitles,
                    onTap: vm.toggleSubtitles,
                    isLight: isLight,
                  ),
                ),
              ),
              IgnorePointer(
                ignoring: vm.isBackground,
                child: Opacity(
                  opacity: vm.isBackground ? 0.4 : 1.0,
                  child: SpeedMenu(
                    value: vm.playbackRate,
                    onSelected: vm.setPlaybackRate,
                    isLight: isLight,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 구간 | 전체 두 칸. 고른 쪽만 칠한다. 모양은 옆 알약 버튼(TogglePill)에 맞춘다.
class _ScopeSwitch extends StatelessWidget {
  const _ScopeSwitch({
    required this.full,
    required this.onChanged,
    required this.isLight,
  });

  final bool full;
  final ValueChanged<bool> onChanged;
  final bool isLight;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final trackColor =
        isLight ? cs.surface.withValues(alpha: 0.9) : Colors.white12;

    Widget cell(String label, bool value) {
      final selected = full == value;
      final fg = selected
          ? (isLight ? context.tokens.primary : Colors.white)
          : (isLight ? cs.onSurface : Colors.white70);
      return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.full),
          onTap: () => onChanged(value),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              color: selected
                  ? (isLight
                      ? cs.primary.withValues(alpha: 0.14)
                      : Colors.white24)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            child: Text(label,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: fg, fontWeight: FontWeight.w700)),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('play-scope-switch'),
      // 흰 바탕에서 고르지 않은 '구간' 칸이 떠 보이지 않게 옅은 테두리로 묶는다.
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(
            color: isLight ? cs.outlineVariant : Colors.white24, width: 0.8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        cell('구간', false),
        cell('전체', true),
      ]),
    );
  }
}
