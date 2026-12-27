import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shared/data/community_report_repository.dart';
import 'package:parrokit/features/community/shell/data/debug_fake_community.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';

/// 글·댓글 옵션 시트의 '신고'. 사유를 고르면 reports에 남긴다. 예전에는 누르자마자
/// "신고가 접수되었습니다." 토스트만 띄우고 아무것도 남기지 않았다(5차).
/// [commentId]가 없으면 글 신고다. [repository]는 테스트에서 바꿔 끼운다.
CommunityOptionAction buildCommunityReportAction({
  required BuildContext context,
  required String postId,
  String? commentId,
  required String targetAuthorId,
  CommunityReportRepository? repository,
}) {
  return _reportAction(
    context: context,
    // 개발 빌드 전용 가짜 글은 서버에 쓰지 않는다.
    fake: isFakePost(postId),
    submit: (reporterId, reason) =>
        (repository ?? CommunityReportRepository()).submit(
      reporterId: reporterId,
      postId: postId,
      commentId: commentId,
      targetAuthorId: targetAuthorId,
      reason: reason,
    ),
  );
}

/// 둘러보기 공유 문장의 '신고'(2026-12-15, 애플 1.2). 글·댓글 신고와 같은
/// 사유 창을 쓰고 같은 reports에 남긴다.
///
/// 문장 상세는 시트라서 토스트가 시트 뒤에 가린다. [notify]로 시트 안에 알린다.
CommunityOptionAction buildSharedSentenceReportAction({
  required BuildContext context,
  required String sentenceId,
  required String targetAuthorId,
  void Function(String message)? notify,
  CommunityReportRepository? repository,
}) {
  return _reportAction(
    context: context,
    notify: notify,
    submit: (reporterId, reason) =>
        (repository ?? CommunityReportRepository()).submitSentence(
      reporterId: reporterId,
      sentenceId: sentenceId,
      targetAuthorId: targetAuthorId,
      reason: reason,
    ),
  );
}

/// 만들기 도우미의 답 신고(2026-12-26, 손님 눈 목록 34 '시2').
///
/// Google Play는 AI가 만든 글을 앱 안에서 신고할 수 있어야 한다고 한다. 전에는
/// 답이 틀리거나 불쾌해도 알릴 길이 없었다. 도우미는 시트라서 [notify]로 시트
/// 안에 알린다.
Future<void> reportAiAnswer({
  required BuildContext context,
  required String question,
  required String answer,
  required void Function(String message) notify,
  CommunityReportRepository? repository,
}) async =>
    _reportAction(
      context: context,
      notify: notify,
      reasons: ReportReason.forAi,
      note: '물어본 말과 이 답을 운영자에게 보내요.',
      submit: (reporterId, reason) =>
          (repository ?? CommunityReportRepository()).submitAiAnswer(
        reporterId: reporterId,
        question: question,
        answer: answer,
        reason: reason,
      ),
    ).onTap();

/// 신고 줄 하나. 사유를 묻고, 로그인을 보고, 남기고, 알린다.
///
/// 글·댓글과 공유 문장이 이 차례를 같이 쓴다. 한쪽만 로그인 확인을 빠뜨리면
/// 빈 이름으로 쓰다 규칙에 막혀 '신고하지 못했어요'만 뜬다.
CommunityOptionAction _reportAction({
  required BuildContext context,
  required Future<void> Function(String reporterId, ReportReason reason) submit,
  bool fake = false,
  void Function(String message)? notify,
  List<ReportReason> reasons = ReportReason.forPeople,
  String? note,
}) {
  final say = notify ?? showToast;
  return CommunityOptionAction(
    label: '신고',
    onTap: () async {
      final reason = await showReportReasonDialog(context, reasons, note);
      if (reason == null || !context.mounted) return;
      final reporterId = context.read<UserProvider?>()?.currentUser?.id;
      if (reporterId == null || reporterId.isEmpty) {
        say(communityLoginRequiredText);
        return;
      }
      if (fake) {
        say(reportReceivedMessage);
        return;
      }
      try {
        await submit(reporterId, reason).timeout(_reportWait);
        say(reportReceivedMessage);
      } on TimeoutException {
        // 인터넷이 없으면 신고는 기기에 쌓였다가 이어질 때 간다. 전에는 그때까지
        // 아무 말도 없었다(손님 눈 목록 31 '후2').
        say(reportQueuedMessage);
      } catch (e, st) {
        AppLogger.e('신고 저장 실패', error: e, stackTrace: st);
        say(userErrorMessage(e, fallback: '신고하지 못했어요. 잠시 뒤 다시 시도해 주세요.'));
      }
    },
  );
}

/// 신고가 서버에 닿기를 기다리는 시간.
const Duration _reportWait = Duration(seconds: 5);

/// 신고했는데 인터넷이 안 될 때. 다시 누르지 않아도 이어지면 간다.
const String reportQueuedMessage = '지금은 인터넷이 안 돼요. 이어지면 신고를 보낼게요.';

/// 신고를 남겼을 때.
const String reportReceivedMessage = '신고가 접수되었어요. 운영자가 확인할게요.';

/// 신고 사유 고르기. 취소하면 null.
///
/// [note]는 신고에 무엇이 함께 가는지 알릴 때만 적는다.
Future<ReportReason?> showReportReasonDialog(
  BuildContext context, [
  List<ReportReason> reasons = ReportReason.forPeople,
  String? note,
]) =>
    showDialog<ReportReason>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('신고 사유'),
        children: [
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(note, style: Theme.of(context).textTheme.bodySmall),
            ),
          for (final reason in reasons)
            SimpleDialogOption(
              key: ValueKey('report-reason-${reason.code}'),
              onPressed: () => Navigator.pop(dialogContext, reason),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(reason.label),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('취소'),
            ),
          ),
        ],
      ),
    );
