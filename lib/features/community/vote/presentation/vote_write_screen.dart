// ============================================================================
// lib/features/community/presentation/vote_write_screen.dart
// ============================================================================
//
// [역할]
// 테두리가 없는(borderless) 깔끔하고 심플한 피드/트위터 스타일의 투표 작성 화면.
// 제목, 설명, 그리고 추가/삭제 가능한 투표 대상 옵션 항목 입력창 제공.
// 커뮤니티 대표 색상인 AppTokens.primary를 일관되게 활용하여 제작.
//
// [레이어]
// Presentation Layer > Screens
// ============================================================================

import 'dart:async';
import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/named_when_filled.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/write_blocked_reason.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shared/presentation/write_failed_message.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/request_id.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/vote_option.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/data/models/post.dart';

class VoteWriteScreen extends StatefulWidget {
  const VoteWriteScreen({super.key});

  @override
  State<VoteWriteScreen> createState() => _VoteWriteScreenState();
}

class _VoteWriteScreenState extends State<VoteWriteScreen> {
  // ─────────────────────────────────────────────────────────────────
  // 상태 & 컨트롤러
  // ─────────────────────────────────────────────────────────────────
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();

  // 투표 대상 옵션 필드 리스트 (기본 2개 생성)
  final List<TextEditingController> _optionControllers = [
    TextEditingController(),
    TextEditingController(),
  ];
  final List<FocusNode> _optionFocus = [FocusNode(), FocusNode()];

  // 만료일 선택 (기본 3일)
  int _selectedExpirationDays = 3;

  /// 이 투표의 id. 답을 못 받아 다시 올려도 같은 투표가 두 개가 되지 않는다.
  String _postId = newLedgerRequestId('v');

  /// 올려도 되는지 서버에 묻는 중. 처음 올리는 사람은 몇 초 걸릴 수 있다.
  bool _isChecking = false;

  /// 무엇이든 적었으면 나갈 때 묻는다.
  bool get _hasDraft =>
      _titleController.text.trim().isNotEmpty ||
      _contentController.text.trim().isNotEmpty ||
      _optionControllers.any((c) => c.text.trim().isNotEmpty);

  bool get _isValid => _blockedReason == null;

  /// 올릴 수 없는 까닭. 게시판·질문과 같은 말을 쓴다(5차).
  String? get _blockedReason => writeBlockedReason(
        hasTitle: _titleController.text.trim().isNotEmpty,
        hasContent: _contentController.text.trim().isNotEmpty,
        optionCount: _optionControllers.length,
        filledOptionCount:
            _optionControllers.where((c) => c.text.trim().isNotEmpty).length,
        hasSameOptions:
            hasSameVoteOptions(_optionControllers.map((c) => c.text)),
      );

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_updateState);
    _contentController.addListener(_updateState);
    for (final controller in _optionControllers) {
      controller.addListener(_updateState);
    }
    _keeper = WriteDraftKeeper(
      kind: votePostType,
      accountId: context.read<UserProvider?>()?.currentUser?.id ?? '',
      read: _readDraft,
      restore: _restoreDraft,
    );
  }

  late final WriteDraftKeeper _keeper;

  Map<String, Object?>? _readDraft() => _hasDraft
      ? {
          'title': _titleController.text,
          'content': _contentController.text,
          'options': [for (final option in _optionControllers) option.text],
          'days': _selectedExpirationDays,
          'postId': _postId,
        }
      : null;

  void _restoreDraft(Map<String, dynamic> draft) {
    if (!mounted) return;
    final options = List<String>.from(draft['options'] as List);
    while (_optionControllers.length < options.length) {
      _addOption();
    }
    for (final (i, text) in options.indexed) {
      _optionControllers[i].text = text;
    }
    _titleController.text = draft['title'] as String;
    _contentController.text = draft['content'] as String;
    _postId = draft['postId'] as String? ?? _postId;
    setState(() => _selectedExpirationDays = draft['days'] as int);
  }

  void _updateState() {
    setState(() {});
  }

  void _addOption() {
    if (_optionControllers.length >= maxVoteOptions) {
      showToast(voteTooManyOptionsMessage(maxVoteOptions));
      return;
    }

    final newController = TextEditingController();
    newController.addListener(_updateState);
    setState(() {
      _optionControllers.add(newController);
      _optionFocus.add(FocusNode());
    });
  }

  void _showExpirationPicker(BuildContext context) {
    int tempSelectedDays = _selectedExpirationDays; // 스크롤 중 임시 저장
    // 자판을 내리고 연다. 그대로 두면 고르고 나서 자판이 다시 올라왔다.
    // `FocusScope.unfocus`는 칸을 기억해 두었다가 돌아오면 되살린다.
    FocusManager.instance.primaryFocus?.unfocus();

    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext context) => Container(
        height: 250,
        padding: const EdgeInsets.only(top: 6.0),
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        color: CupertinoColors.systemBackground.resolveFrom(context),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              // 상단 완료/취소 툴바
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    child: const Text('취소',
                        style:
                            TextStyle(color: CupertinoColors.destructiveRed)),
                    onPressed: () => Navigator.pop(context),
                  ),
                  CupertinoButton(
                    child: const Text('완료',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () {
                      setState(() {
                        _selectedExpirationDays = tempSelectedDays;
                      });
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              // 숫자 휠 피커 (1일 ~ 30일)
              Expanded(
                child: CupertinoPicker(
                  magnification: 1.22,
                  squeeze: 1.2,
                  useMagnifier: true,
                  itemExtent: 32.0,
                  scrollController: FixedExtentScrollController(
                    initialItem: tempSelectedDays - 1, // 1~30일을 index 0~29로
                  ),
                  onSelectedItemChanged: (int selectedItem) {
                    tempSelectedDays = selectedItem + 1;
                  },
                  children: List<Widget>.generate(30, (int index) {
                    return Center(
                      child: Text(
                        '${index + 1}일',
                        style: context.texts.headlineSmall,
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _removeOption(int index) {
    if (_optionControllers.length <= 2) return;

    final controller = _optionControllers[index];
    controller.removeListener(_updateState);
    controller.dispose();
    setState(() {
      _optionControllers.removeAt(index);
      final focus = _optionFocus.removeAt(index);
      // 이 틀이 그려져 칸이 없어진 뒤에 놓는다.
      WidgetsBinding.instance.addPostFrameCallback((_) => focus.dispose());
    });
  }

  Future<void> _submitVote() async {
    if (!_isValid || _isChecking) return;

    final communityProvider = context.read<CommunityProvider>();
    final user = writerOrExplain(context);
    if (user == null) return;

    // 포커스 해제 (키보드 내림)
    FocusScope.of(context).unfocus();

    // 거를 말과 커뮤니티 약속 동의(애플 1.2). 투표 항목도 남에게 보인다.
    setState(() => _isChecking = true);
    final allowed = await passCommunityWriteGate(
      context,
      uid: user.id,
      texts: [
        _titleController.text,
        _contentController.text,
        for (final option in _optionControllers) option.text,
      ],
      onBlocked: (message) => showWriteFailedMessage(context, message),
    );
    if (!mounted) return;
    setState(() => _isChecking = false);
    if (!allowed) return;

    // 입력된 옵션들을 VoteOption 객체 배열로 변환
    final List<VoteOption> voteOptions = [];
    for (int i = 0; i < _optionControllers.length; i++) {
      final text = _optionControllers[i].text.trim();
      voteOptions.add(VoteOption(
        id: i.toString(),
        text: text,
        count: 0,
      ));
    }

    // 만료일 계산
    final voteEndTime =
        serverNow().toUtc().add(Duration(days: _selectedExpirationDays));

    final success = await communityProvider.addPost(
      _titleController.text.trim(),
      _contentController.text.trim(),
      '투표', // category
      postType: votePostType,
      authorId: user.id,
      authorNickname: user.displayName ?? commentUnknownNickname,
      authorAvatarUrl: null, // 임시 프사 지원 시 수정 가능
      voteOptions: voteOptions,
      voteEndTime: voteEndTime,
      postId: _postId,
    );

    // 올리는 사이 화면이 닫혔어도, 올라간 투표는 다시 채우지 않는다.
    if (success) _keeper.finish();
    if (success && mounted) {
      unawaited(
          context.read<CommunityNotificationProvider?>()?.askAfterWrite());
      Navigator.pop(context);
    } else if (mounted) {
      showWriteFailedMessage(
          context, communityProvider.errorMessage ?? '투표를 올리지 못했어요.');
    }
  }

  @override
  void dispose() {
    _keeper.dispose();
    _titleController.removeListener(_updateState);
    _contentController.removeListener(_updateState);
    _titleController.dispose();
    _contentController.dispose();

    for (final focus in _optionFocus) {
      focus.dispose();
    }
    for (final controller in _optionControllers) {
      controller.removeListener(_updateState);
      controller.dispose();
    }
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isLoading =
        _isChecking || context.watch<CommunityProvider>().isLoading;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isLight = !isDark;
    final blue600 = context.tokens.primary;
    final dividerColor =
        colorScheme.outlineVariant.withValues(alpha: isDark ? 0.48 : 0.72);
    final optionCardColor = colorScheme.onSecondary;
    final addOptionBg = isDark
        ? context.tokens.surfaceContainer
        : colorScheme.surfaceContainerLow;
    final periodChipBg = isDark
        ? context.tokens.surfaceContainer
        : colorScheme.surfaceContainerHigh;
    final addOptionBorder =
        colorScheme.outlineVariant.withValues(alpha: isDark ? 0.60 : 0.72);

    return DraftPopScope(
      hasDraft: _hasDraft,
      onDiscard: _keeper.finish,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: AppBar(
          backgroundColor: colorScheme.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            '투표 만들기',
            style: context.texts.titleMedium
                .copyWith(color: colorScheme.onSurface),
          ),
          leading: IconButton(
            tooltip: '닫기',
            onPressed: () => Navigator.maybePop(context),
            icon: Icon(Icons.close_rounded,
                size: 28, color: colorScheme.onSurface),
          ),
          actions: [
            Padding(
              padding:
                  const EdgeInsets.only(right: 16.0, top: 10.0, bottom: 10.0),
              child: ElevatedButton(
                onPressed: isLoading
                    ? null
                    : _isValid
                        ? _submitVote
                        : () => showToast(_blockedReason ?? ''),
                style: ElevatedButton.styleFrom(
                  // 눌러서 까닭을 들을 수 있게 열어 뒀지만, 아직 올릴 수 없다는
                  // 것은 색으로 그대로 보여 준다(5차).
                  backgroundColor:
                      _isValid ? blue600 : blue600.withValues(alpha: 0.4),
                  disabledBackgroundColor: blue600.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xl)),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        '투표 올리기',
                        style: context.texts.bodyMedium
                            .copyWith(color: Colors.white),
                      ),
              ),
            )
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Thin top divider
              Container(color: dividerColor, height: 1),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title Input Field (Borderless)
                      EnterMovesOn(
                          child: namedWhenFilled(
                              '제목',
                              _titleController,
                              TextField(
                                controller: _titleController,
                                maxLines: null,
                                keyboardType: TextInputType.text,
                                // 자판의 '다음'으로 바로 본문에 간다.
                                textInputAction: TextInputAction.next,
                                inputFormatters: wrappedLineFormatters,
                                decoration: InputDecoration(
                                  hintText: voteTitleHint,
                                  // 진한 회색이라 이미 적힌 글처럼 보였다(12-26). 게시판·
                                  // 질문 쓰기와 같은 색으로 둔다.
                                  hintStyle: context.texts.headlineSmall
                                      .copyWith(
                                          color: context.tokens.textDisabled),
                                  filled: true,
                                  fillColor: Colors.transparent,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                style: context.texts.headlineSmall
                                    .copyWith(color: colorScheme.onSurface),
                              ))),
                      const SizedBox(height: 16),

                      // Content Input Field (Borderless)
                      namedWhenFilled(
                          '내용',
                          _contentController,
                          TextField(
                            controller: _contentController,
                            // 한 줄 높이면 그 줄을 정확히 눌러야 했다(12-29).
                            minLines: 2,
                            maxLines: null,
                            keyboardType: TextInputType.multiline,
                            decoration: InputDecoration(
                              hintText: '무엇을 묻는 투표인지 적어 주세요',
                              hintStyle: context.texts.titleMedium.copyWith(
                                  color: context.tokens.textDisabled,
                                  height: 1.5),
                              filled: true,
                              fillColor: Colors.transparent,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            style: context.texts.titleMedium.copyWith(
                                color: colorScheme.onSurface, height: 1.5),
                          )),
                      const SizedBox(height: 24),

                      Divider(color: dividerColor, height: 1, thickness: 1),
                      const SizedBox(height: 24),

                      // ── 투표 마감 설정 ──
                      //
                      // 앱은 투표가 끝나는 때를 어디서나 '마감'이라 부른다 -
                      // 카드의 'N일 뒤 마감', 거르개 '마감', 알림 '투표가
                      // 마감됐어요'(479). 질문 쓰기도 '마감 기한'이다.
                      // 만드는 화면만 '투표 진행 기간 · N일 동안'이었다(5차 496).
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '마감 기한',
                            style: context.texts.bodyLarge
                                .copyWith(color: colorScheme.onSurface),
                          ),
                          Semantics(
                              container: true,
                              button: true,
                              label: '마감 기한',
                              child: GestureDetector(
                                onTap: () => _showExpirationPicker(context),
                                child: Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: periodChipBg,
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        '$_selectedExpirationDays일 뒤',
                                        style: context.texts.bodyMedium
                                            .copyWith(
                                                color: colorScheme.onSurface),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.keyboard_arrow_down_rounded,
                                          size: 20,
                                          color: colorScheme.onSurfaceVariant),
                                    ],
                                  ),
                                ),
                              )),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Vote Options Section
                      Text(
                        '투표 대상 항목',
                        style: context.texts.bodyLarge
                            .copyWith(color: colorScheme.onSurface),
                      ),
                      const SizedBox(height: 16),

                      // Dynamic Options Inputs
                      ...List.generate(_optionControllers.length, (index) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 4),
                            decoration: BoxDecoration(
                              color: optionCardColor,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: colorScheme.outlineVariant
                                    .withValues(alpha: 0.45),
                                width: 1,
                              ),
                              boxShadow: isLight
                                  ? [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.04),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '${index + 1}',
                                  style: context.texts.bodyMedium
                                      .copyWith(color: blue600),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: EnterMovesOn(
                                      last: index ==
                                          _optionControllers.length - 1,
                                      child: namedWhenFilled(
                                          '항목 ${index + 1}',
                                          _optionControllers[index],
                                          TextField(
                                            controller:
                                                _optionControllers[index],
                                            focusNode: _optionFocus[index],
                                            maxLines: null,
                                            keyboardType: TextInputType.text,
                                            textInputAction: index ==
                                                    _optionControllers.length -
                                                        1
                                                ? TextInputAction.done
                                                : TextInputAction.next,
                                            inputFormatters:
                                                wrappedLineFormatters,
                                            decoration: InputDecoration(
                                              hintText: '항목 ${index + 1}',
                                              hintStyle: context.texts.bodyLarge
                                                  .copyWith(
                                                      color: context
                                                          .tokens.textDisabled),
                                              filled: true,
                                              fillColor: Colors.transparent,
                                              border: InputBorder.none,
                                              enabledBorder: InputBorder.none,
                                              focusedBorder: InputBorder.none,
                                              isDense: true,
                                            ),
                                            style: context.texts.bodyLarge
                                                .copyWith(
                                                    color:
                                                        colorScheme.onSurface),
                                          ))),
                                ),
                                // 꼭 있어야 하는 수 아래로는 뺄 수 없다.
                                if (_optionControllers.length > minVoteOptions)
                                  // 자판의 '다음'이 이 단추에 멈추지 않게 건너뛴다.
                                  ExcludeFocusTraversal(
                                      child: IconButton(
                                    tooltip: '항목 ${index + 1} 빼기',
                                    icon: Icon(
                                        Icons.remove_circle_outline_rounded,
                                        color: context.tokens.danger,
                                        size: 20),
                                    onPressed: () => _removeOption(index),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  )),
                              ],
                            ),
                          ),
                        );
                      }),

                      // Add Option Button
                      // 더 넣을 수 있는지도 같은 상수로 본다(6차 반복 86).
                      // 손으로 5를 적어 두면, 한도를 내릴 때 단추는 그대로
                      // 보여 눌렀을 때야 '너무 많아요'가 뜬다.
                      if (_optionControllers.length < maxVoteOptions)
                        Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Semantics(
                              container: true,
                              button: true,
                              child: InkWell(
                                // 더한 칸에 바로 적을 수 있게 자판을 옮긴다.
                                onTap: () {
                                  _addOption();
                                  _optionFocus.last.requestFocus();
                                },
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                child: Container(
                                  height: 48,
                                  width: double.infinity,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: addOptionBg,
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.md),
                                    border: Border.all(color: addOptionBorder),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_circle_outline_rounded,
                                          size: 18, color: blue600),
                                      const SizedBox(width: 8),
                                      Text(
                                        '항목 추가하기',
                                        style: context.texts.bodyMedium
                                            .copyWith(color: blue600),
                                      ),
                                    ],
                                  ),
                                ),
                              )),
                        ),
                    ],
                  ),
                ),
              ),

              // 아직 못 올리면 무엇이 빠졌는지 적는다. 꺼진 '투표 올리기'만 보고는
              // 알 수 없고, 눌렀을 때 뜨는 토스트는 2.5초면 사라진다(5차). 글쓰기·
              // 질문처럼 아래에 둔다. 위에 두었더니 다 채우는 순간 줄이 없어지며
              // 적던 칸이 위로 움직였다(12-29).
              if (_blockedReason case final reason?)
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: dividerColor)),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Text(
                    reason,
                    key: const ValueKey('vote-blocked-reason'),
                    style: context.texts.labelMedium
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
