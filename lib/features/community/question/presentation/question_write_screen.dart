// ============================================================================
// lib/features/community/question/question_write_screen.dart
// ============================================================================
//
// [역할]
// 테두리가 없는(borderless) 깔끔하고 심플한 피드/트위터 스타일의 질문 작성 화면.
// 카테고리와 프로필 아바타를 제거하고 제목과 내용만을 직관적으로 작성할 수 있도록 간소화.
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
import 'package:parrokit/features/community/question/presentation/question_limits.dart';
import 'package:parrokit/features/community/shared/presentation/write_blocked_reason.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/community/shared/presentation/write_failed_message.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/core/content/practice_reward.dart'
    show practiceRewardShortInvite;
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/community/question/domain/question_about.dart';
import 'package:parrokit/features/community/question/domain/question_post_id.dart';
import 'package:parrokit/data/models/post.dart';

class QuestionWriteScreen extends StatefulWidget {
  const QuestionWriteScreen({super.key, this.about});

  /// 문장 상세에서 왔으면 그 문장. 제목과 내용에 미리 적어 둔다.
  final QuestionAbout? about;

  @override
  State<QuestionWriteScreen> createState() => _QuestionWriteScreenState();
}

class _QuestionWriteScreenState extends State<QuestionWriteScreen> {
  // ─────────────────────────────────────────────────────────────────
  // 상태 & 컨트롤러
  // ─────────────────────────────────────────────────────────────────
  late final TextEditingController _titleController =
      TextEditingController(text: widget.about?.title);
  late final TextEditingController _contentController =
      TextEditingController(text: widget.about?.content);

  /// 다시 눌러도 크래커가 두 번 깎이지 않게 같은 글 id를 다시 쓴다
  /// (6차 반복 55). 규칙은 [QuestionPostId]에 있고 시험도 거기 붙어 있다.
  final _postId = QuestionPostId();

  int _rewardCrackers = questionMinReward;
  int _deadlineDays = 3;
  bool _isSubmitting = false;

  /// 쓴 것이 있는지. 미리 적어 둔 그대로면 쓴 것이 아니다.
  bool get _hasDraft =>
      _titleController.text.trim() != (widget.about?.title ?? '').trim() ||
      _contentController.text.trim() != (widget.about?.content ?? '').trim();

  bool get _isValid => _blockedReason == null;

  String? get _blockedReason =>
      writeBlockedReason(
        hasTitle: _titleController.text.trim().isNotEmpty,
        hasContent: _contentController.text.trim().isNotEmpty,
      ) ??
      questionLengthReason(
        title: _titleController.text.trim(),
        content: _contentController.text.trim(),
      );

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_updateState);
    _contentController.addListener(_updateState);
    _keeper = WriteDraftKeeper(
      // 문장을 들고 온 질문은 따로 남긴다. 같이 두면 쓰다 만 다른 질문이 이 문장을
      // 덮거나, 이 질문이 그것을 지운다.
      kind:
          widget.about == null ? questionPostType : '${questionPostType}_about',
      accountId: context.read<UserProvider?>()?.currentUser?.id ?? '',
      read: _readDraft,
      restore: _restoreDraft,
      canRestore: (draft) => !_hasDraft && draft['about'] == widget.about?.text,
    );
  }

  late final WriteDraftKeeper _keeper;

  Map<String, Object?>? _readDraft() => _hasDraft
      ? {
          'title': _titleController.text,
          'content': _contentController.text,
          'reward': _rewardCrackers,
          'days': _deadlineDays,
          'postId': _postId.current,
          if (widget.about case final about?) 'about': about.text,
        }
      : null;

  void _restoreDraft(Map<String, dynamic> draft) {
    if (!mounted) return;
    _titleController.text = draft['title'] as String;
    _contentController.text = draft['content'] as String;
    setState(() {
      _rewardCrackers = draft['reward'] as int;
      _deadlineDays = draft['days'] as int;
    });
    final postId = draft['postId'] as String?;
    if (postId != null) {
      _postId.restore(
        postId,
        title: _titleController.text.trim(),
        content: _contentController.text.trim(),
        rewardCrackers: _rewardCrackers,
      );
    }
  }

  void _updateState() {
    setState(() {});
  }

  Future<void> _submitQuestion() async {
    if (!_isValid || _isSubmitting) return;

    final user = writerOrExplain(context);
    if (user == null) return;

    if (user.crackers < _rewardCrackers) {
      showToast('크래커가 모자라요. (가진 크래커 ${user.crackers}개)');
      return;
    }

    setState(() => _isSubmitting = true);

    // 거를 말과 커뮤니티 약속 동의(애플 1.2). 묻는 동안 단추는 꺼 둔다.
    final allowed = await passCommunityWriteGate(
      context,
      uid: user.id,
      texts: [_titleController.text, _contentController.text],
      onBlocked: (message) => showWriteFailedMessage(context, message),
    );
    if (!mounted) return;
    if (!allowed) {
      setState(() => _isSubmitting = false);
      return;
    }

    final commProvider = context.read<CommunityProvider>();
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    final success = await commProvider.addQuestion(
      title: title,
      content: content,
      postId: _postId.of(
        title: title,
        content: content,
        rewardCrackers: _rewardCrackers,
      ),
      category: 'Q&A', // 기본 카테고리
      authorId: user.id,
      authorNickname: user.displayName ?? commentUnknownNickname,
      authorAvatarUrl: user.photoUrl,
      rewardCrackers: _rewardCrackers,
      expireAt: serverNow().add(Duration(days: _deadlineDays)),
    );

    // 올리는 사이 화면이 닫혔어도, 올라간 질문은 다시 채우지 않는다.
    if (success) _keeper.finish();
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      // 올라갔으니 다음 질문은 새 id로 간다.
      _postId.clear();
      // 잔액은 **서버가 이미 깎았다**(functions/src/questions.ts). 여기서
      // 또 쓰면 서버 호출 전에 읽은 옛 값으로 사용자 문서를 통째로
      // 덮어써, 그 사이 들어온 연습 보상·광고 보상이 날아간다(5차 568).
      // 화면은 사용자 문서 구독(watchUserById)으로 곧 따라온다.
      unawaited(
          context.read<CommunityNotificationProvider?>()?.askAfterWrite());
      Navigator.pop(context);
    } else {
      showWriteFailedMessage(
          context, commProvider.errorMessage ?? '질문을 올리지 못했어요.');
    }
  }

  @override
  void dispose() {
    _keeper.dispose();
    _titleController.removeListener(_updateState);
    _contentController.removeListener(_updateState);
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = AppTokens.of(context);
    final accentBlue = tokens.primary;
    final valueTextStyle =
        context.texts.titleMedium.copyWith(color: context.tokens.textPrimary);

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
            '질문하기',
            style: context.texts.titleMedium
                .copyWith(color: colorScheme.onSurface),
          ),
          leading: IconButton(
            tooltip: '닫기',
            onPressed: () => Navigator.maybePop(context),
            icon: Icon(
              Icons.close_rounded,
              size: 28,
              color: context.tokens.textPrimary,
            ),
          ),
          actions: [
            Padding(
              padding:
                  const EdgeInsets.only(right: 16.0, top: 10.0, bottom: 10.0),
              child: ElevatedButton(
                // 꺼진 단추를 눌러도 아무 일이 없으면 무엇이 빠졌는지
                // 알 수 없다(5차). 눌리면 까닭을 말해 준다.
                onPressed: _isSubmitting
                    ? null
                    : _isValid
                        ? _submitQuestion
                        : () => showToast(_blockedReason ?? ''),
                style: ElevatedButton.styleFrom(
                  // 눌러서 까닭을 들을 수 있게 열어 뒀지만, 아직 올릴 수 없다는
                  // 것은 색으로 그대로 보여 준다(5차).
                  backgroundColor:
                      _isValid ? accentBlue : accentBlue.withValues(alpha: 0.4),
                  disabledBackgroundColor: accentBlue.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xl)),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                child: _isSubmitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: colorScheme.onPrimary, strokeWidth: 2),
                      )
                    : Text(
                        '질문하기',
                        style: context.texts.bodyMedium
                            .copyWith(color: colorScheme.onPrimary),
                      ),
              ),
            )
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Thin top divider
              Container(color: tokens.divider, height: 1),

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
                                  hintText: writeTitleHint,
                                  filled: true,
                                  fillColor: Colors.transparent,
                                  hintStyle: context.texts.headlineSmall
                                      .copyWith(color: tokens.textDisabled),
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
                            minLines: 3,
                            maxLines: null,
                            keyboardType: TextInputType.multiline,
                            decoration: InputDecoration(
                              hintText:
                                  '무엇이 궁금한가요? 단어 뜻, 문맥에 맞는 의미, 억양 차이처럼 무엇이든 물어보세요.',
                              filled: true,
                              fillColor: Colors.transparent,
                              hintStyle: context.texts.titleMedium.copyWith(
                                  color: tokens.textDisabled, height: 1.5),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            style: context.texts.titleMedium.copyWith(
                                color: colorScheme.onSurface, height: 1.5),
                          )),
                      const SizedBox(height: 24),

                      // --- Q&A Settings Box ---
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: tokens.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: tokens.divider),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(children: [
                                  Text('보상 크래커',
                                      style: context.texts.titleMedium.copyWith(
                                          color: colorScheme.onSurface)),
                                  const SizedBox(width: 6),
                                  const CurrencyIcon(Currency.cracker,
                                      size: 20),
                                ]),
                                Text(_comma(_rewardCrackers),
                                    style: valueTextStyle),
                              ],
                            ),
                            Slider(
                              value: _rewardCrackers.toDouble(),
                              min: questionMinReward.toDouble(),
                              max: questionMaxReward.toDouble(),
                              divisions: questionRewardDivisions,
                              // 화면 읽기가 '0%'라고만 읽었다(므2).
                              semanticFormatterCallback: (value) =>
                                  '보상 크래커 ${_comma(value.round())}개',
                              activeColor: accentBlue,
                              inactiveColor: accentBlue.withValues(alpha: 0.2),
                              onChanged: (val) =>
                                  // 슬라이더는 1700을 1699.9999…로 준다. 잘라 내면
                                  // 1699가 되어, 100 단위만 받는 서버가 거절했다
                                  // (손님 눈 목록 30 '푸2').
                                  setState(() => _rewardCrackers = val.round()),
                            ),
                            // 보상이 언제 빠지고 어디로 가는지, 지금 얼마 있는지 몰랐다(5차).
                            // 모자라면 올리기 전에 미리 알린다(예전엔 누른 뒤 토스트).
                            Builder(builder: (context) {
                              final owned = context
                                      .watch<UserProvider>()
                                      .currentUser
                                      ?.crackers ??
                                  0;
                              final short = owned < _rewardCrackers;
                              return Text(
                                rewardNote(owned, _rewardCrackers),
                                key: const ValueKey('reward-note'),
                                style: context.texts.bodySmall.copyWith(
                                    color: short
                                        ? colorScheme.error
                                        : colorScheme.onSurfaceVariant),
                              );
                            }),
                            Divider(height: 32, color: tokens.divider),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('마감 기한 ⏳',
                                    style: context.texts.titleMedium.copyWith(
                                        color: colorScheme.onSurface)),
                                // 앱은 'N일 뒤'로 적는다(복습·투표 카드·
                                // 프로필). 여기만 '후'였다(5차 496).
                                Text('$_deadlineDays일 뒤',
                                    style: valueTextStyle),
                              ],
                            ),
                            Slider(
                              value: _deadlineDays.toDouble(),
                              min: questionMinDeadlineDays.toDouble(),
                              max: questionMaxDeadlineDays.toDouble(),
                              divisions: questionDeadlineDivisions,
                              semanticFormatterCallback: (value) =>
                                  '마감 기한 ${value.round()}일 뒤',
                              activeColor: accentBlue,
                              inactiveColor: accentBlue.withValues(alpha: 0.2),
                              onChanged: (val) =>
                                  setState(() => _deadlineDays = val.round()),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),

              // Bottom Attachment Toolbar
              Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: tokens.divider)),
                  color: tokens.surface,
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Row(
                  children: [
                    // 이미지·음성·링크·태그 버튼은 뺐다(5차). 넷 다 동작이 없어
                    // 흐린 아이콘만 있었다(원칙 5). 글자 수만 남긴다.
                    // 아직 못 올리면 무엇이 빠졌는지 여기 적는다. 꺼진 단추만
                    // 보고는 알 수 없었다(5차).
                    if (_blockedReason case final reason?)
                      Expanded(
                        child: Text(
                          reason,
                          key: const ValueKey('question-blocked-reason'),
                          style: context.texts.labelMedium
                              .copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      )
                    else
                      const Spacer(),
                    // 아이콘이 빠져 빈 줄이 되지 않게 글자 수는 0자부터 늘 보인다.
                    Text(
                      '${_contentController.text.length}자',
                      style: context.texts.labelMedium.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.75)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 질문 보상 크래커 안내. 올리면 바로 빠지고 채택한 답변에 간다(functions/questions.ts).
/// 아무도 채택하지 않으면 마감 뒤 서버가 돌려준다(`onExpiredQuestionRefund`). 앱
/// 어디에도 그 말이 없어, 답이 안 달리면 크래커를 날리는 줄 알 수밖에 없었다(손님 눈
/// 목록 42 '머3', 12-27).
@visibleForTesting
String rewardNote(int owned, int reward) {
  final ownedText = _comma(owned);
  if (owned < reward) {
    // 처음 온 사람은 크래커를 어디서 얻는지 모른다(손님 눈 목록 30 '푸2').
    return '보유 $ownedText · ${_comma(reward - owned)}개 모자라요. '
        '$practiceRewardShortInvite.';
  }
  return '보유 $ownedText · 올리면 바로 빠지고, 채택한 답변에 가요. '
      '채택이 없으면 마감 뒤 돌려받아요.';
}

String _comma(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
