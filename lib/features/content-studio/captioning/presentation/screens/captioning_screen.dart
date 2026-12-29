// ============================================================================
// lib/features/content-studio/captioning/presentation/screens/captioning_screen.dart
// ============================================================================
//
// [역할]
// 캡션링 화면. Provider에서 상태와 로직을 가져옴.
// 모든 섹션을 단일 스크롤 페이지에 표시.
//
// [레이어]
// Presentation Layer > Screen
// ============================================================================

import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_layout.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';

import '../../data/adapters/asr_engine.dart';
import '../../data/usecases/generate_draft_usecase.dart';
import '../providers/captioning_provider.dart';
import '../widgets/exit_confirm_sheet.dart';
import '../widgets/stt_confirm_dialog.dart';
import '../../../hub/presentation/content_studio_app_bar.dart';
import '../../../hub/presentation/studio_hub_provider.dart';
import '../sections/sections.dart';
import 'video_part_screen.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';

/// 클립 에디터 화면.
class CaptioningScreen extends StatelessWidget {
  const CaptioningScreen({
    super.key,
    this.clipId,
    this.initialCollectionName,
    this.initialSegment,
    this.onClose,
    this.showAppBar = true,
    @visibleForTesting this.generateDraftByEngine,
  });

  /// 테스트에서 가짜 자동 자막을 넣기 위한 자리. 진짜는 Firebase를 잡는다.
  final Map<AsrEngine, GenerateDraftUseCase>? generateDraftByEngine;

  final int? clipId;
  final String? initialCollectionName;

  /// 처음 보여 줄 구간의 자리(0부터). 안 주면 첫 구간.
  final int? initialSegment;
  final Future<void> Function(Object? result)? onClose;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final userProvider = context.read<UserProvider>();
        // 음성·영상 만들기에서 파일을 들고 왔으면 그 파일로 새로 만든다.
        final fresh =
            context.read<StudioHubProvider?>()?.pendingCaptionFilePath == null;
        final left = fresh
            ? CaptioningProvider.takeLeft(clipId, userProvider.currentUser?.id)
            : null;
        return left ??
            CaptioningProvider(
              clipProvider: context.read<ClipProvider>(),
              userProvider: userProvider,
              clipId: clipId,
              initialCollectionName: initialCollectionName,
              initialSegment: initialSegment,
              generateDraftByEngine: generateDraftByEngine,
              restoreKept: fresh,
            );
      },
      child: _CaptioningBody(
        onClose: onClose,
        showAppBar: showAppBar,
      ),
    );
  }
}

class _CaptioningBody extends StatefulWidget {
  const _CaptioningBody({
    required this.onClose,
    required this.showAppBar,
  });

  final Future<void> Function(Object? result)? onClose;
  final bool showAppBar;

  @override
  State<_CaptioningBody> createState() => _CaptioningBodyState();
}

class _CaptioningBodyState extends State<_CaptioningBody> {
  bool _hasHandledClose = false;

  /// 폴더·제목·태그·저장을 보일지. 한 번 보이면 영상을 빼도 거두지 않는다.
  bool _showForm = false;
  final _scroll = ScrollController();
  CaptioningProvider? _vm;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vm = context.read<CaptioningProvider>();
    if (vm == _vm) return;
    if (vm.isSttProcessing) {
      // 만드는 중에 나갔다 돌아왔다.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !vm.isSttProcessing) return;
        showSttConfirmDialog(context, vm: vm);
      });
    }
    _vm?.another.removeListener(_toTop);
    _vm = vm
      ..another.addListener(_toTop)
      ..choosePart = (source, fromMs) async {
        if (!mounted) return null;
        final now = vm.usedPart;
        return openVideoPart(context, source, fromMs,
            now: now?.startMs == fromMs ? now : null);
      };
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _vm?.another.removeListener(_toTop);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CaptioningProvider>();
    final userProvider = context.watch<UserProvider>();
    final showAppBar = widget.showAppBar;
    final isEdit = vm.clipId != null;

    // 새 클립은 영상부터 고른다. 전에는 폴더·제목·태그와 꺼진 저장이 처음부터
    // 다 보여 무엇부터 할지 몰랐다(12-29). 영상을 베끼는 동안에는 기다리며 적을
    // 수 있게 보이고, 고르지 않고 돌아오면 다시 거둔다.
    if (vm.picked != null || isEdit || !vm.isUntouchedNew) {
      _showForm = true;
    }
    final showForm = _showForm || vm.isVideoLoading;

    final hubProvider = context.watch<StudioHubProvider?>();
    hubProvider?.setWorkCheck(
      'caption',
      () => mounted && vm.asksBeforeLeaving,
      onDiscard: vm.discardDraft,
    );

    // 저장 후 닫기 - 한 번만 처리
    if (vm.shouldClose && !_hasHandledClose) {
      _hasHandledClose = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          _close(context, vm.closeResult);
        }
      });
    }

    if (hubProvider?.pendingCaptionFilePath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && hubProvider != null) {
          hubProvider.consumePendingCaptionFile((path) {
            vm.setExistingFile(path);
          });
        }
      });
    }

    // 만들기 화면(허브) 안에 든 때는 뒤로를 허브가 받는다. 전에는 여기서도
    // 받아, 이 탭을 한 번이라도 본 뒤 뒤로를 누르면 두 번 나갔다 - 보관함에서
    // 들어온 사람이 홈까지 나갔고, 다른 탭에 적던 것이 있어 뜬 '나갈까요?' 창은
    // 뜨자마자 닫혔다(12-28).
    final insideHub = hubProvider != null;

    return PopScope(
      canPop: insideHub,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || insideHub) return;
        await _showExitConfirmation(context, vm);
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: showAppBar
            ? ContentStudioAppBar(
                title: isEdit ? '클립 편집' : '새 클립',
                // 자동 자막을 누르면 뜨는 창이 남은 패롯을 보여 준다.
                coins: isEdit ? null : userProvider.coins,
                action: isEdit ? _saveEditButton(vm) : null,
                onBack: () => _showExitConfirmation(context, vm),
                backgroundColor: Theme.of(context).colorScheme.surface,
              )
            : null,
        body: SafeArea(
          top: !showAppBar,
          child: Stack(
            children: [
              ListView(
                controller: _scroll,
                padding: EdgeInsets.only(
                    bottom: 16 + (insideHub ? kStudioSwitchBarSpace : 0)),
                children: [
                  FileSection(vm: vm),
                  if (showForm) ...[
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: MetadataInputsSection(vm: vm),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (showForm && !isEdit)
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        8,
                        16,
                        16 + MediaQuery.of(context).padding.bottom,
                      ),
                      // 제목·폴더·구간 입력칸은 Provider를 깨우지 않으므로
                      // 버튼만 따로 듣는다. 글자를 칠 때마다 화면 전체를 다시
                      // 그리지 않는다.
                      child: ListenableBuilder(
                        listenable: vm.saveWatchables,
                        builder: (context, _) {
                          // 자막을 만드는 중에도 단추가 꺼진다. 그때는 그
                          // 까닭을 적는다(5차 318).
                          final blocked = vm.isSttProcessing
                              ? ClipValidator.sttRunningMessage
                              : vm.saveBlockedReason;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ElevatedButton(
                                onPressed: (vm.isSaving ||
                                        vm.isSttProcessing ||
                                        blocked != null)
                                    ? null
                                    : vm.save,
                                child: vm.isSaving
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Text('저장'),
                              ),
                              if (blocked == null && !vm.isSaving) ...[
                                const SizedBox(height: 4),
                                TextButton(
                                  key: const ValueKey('save-and-another'),
                                  onPressed: () => vm.save(another: true),
                                  child: const Text('저장하고 이 영상으로 하나 더'),
                                ),
                              ],
                              if (blocked != null && !vm.isSaving) ...[
                                const SizedBox(height: 8),
                                _BlockedReason(
                                  blocked,
                                  segment: blocked.contains('구간')
                                      ? vm.saveBlockedSegment
                                      : null,
                                  onShow: (i) => vm.segmentToShow.value = i,
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
              if (vm.isSaving)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.25),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
              if (vm.isLoadingForEdit)
                Positioned.fill(
                  child: Container(
                    color: Theme.of(context).colorScheme.surface,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            '클립 정보를 불러오고 있어요',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 고치러 들어온 클립의 저장. 전에는 맨 아래에 있어서 자막 한 글자를 고쳐도
  /// 폴더와 태그를 지나 끝까지 내려가야 했다(12-29 아이폰). 바꾼 것이 없으면
  /// 꺼져 있다.
  Widget _saveEditButton(CaptioningProvider vm) => ListenableBuilder(
        listenable: vm.saveWatchables,
        builder: (context, _) => TextButton(
          onPressed: vm.isSaving || vm.isLoadingForEdit || vm.isUnchangedEdit
              ? null
              : () => _saveEdit(vm),
          child: const Text('저장'),
        ),
      );

  Future<void> _saveEdit(CaptioningProvider vm) async {
    if (vm.isSttProcessing) {
      await showSttConfirmDialog(context, vm: vm);
      return;
    }
    // 치던 시각 칸을 떠나야 앞뒤 구간과 겹치지 않게 맞춰진다.
    FocusManager.instance.primaryFocus?.unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final blocked = vm.saveBlockedReason;
    if (blocked == null) {
      await vm.save();
      return;
    }
    vm.showToast(blocked);
    if (blocked.contains('구간')) {
      vm.segmentToShow.value = vm.saveBlockedSegment;
    } else if (vm.picked == null) {
      _toTop();
    } else {
      await _toForm();
    }
  }

  /// 제목과 폴더 칸이 있는 맨 아래로.
  Future<void> _toForm() async {
    if (!_scroll.hasClients) return;
    await _scroll.animateTo(_scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic);
    // 아직 안 그린 칸의 높이는 어림값이라 모자랄 수 있다.
    if (mounted && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  }

  Future<void> _showExitConfirmation(
      BuildContext context, CaptioningProvider vm) async {
    // 아무것도 안 적었으면 잃을 것이 없으니 묻지 않고 닫는다.
    // 편집으로 열어 구경만 한 때도 마찬가지다(5차 523).
    if (!vm.asksBeforeLeaving) {
      await _close(context, vm.closeResult);
      return;
    }
    final result = await showExitConfirmSheet(context);
    if (result == true && context.mounted) {
      vm.discardDraft();
      await _close(context, vm.closeResult);
    }
  }

  Future<void> _close(BuildContext context, Object? result) async {
    final onClose = widget.onClose;
    if (onClose != null) {
      await onClose(result);
      return;
    }

    if (context.mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }
}

/// 저장이 막힌 까닭. 고칠 구간이 있으면 눌러서 그 구간을 연다.
class _BlockedReason extends StatelessWidget {
  const _BlockedReason(this.text, {this.segment, required this.onShow});

  final String text;
  final int? segment;
  final ValueChanged<int> onShow;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final segment = this.segment;
    final label = Text(
      text,
      key: const ValueKey('save-blocked-reason'),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: segment == null ? cs.onSurfaceVariant : cs.primary,
          ),
    );
    if (segment == null) return label;
    return TextButton(onPressed: () => onShow(segment), child: label);
  }
}
