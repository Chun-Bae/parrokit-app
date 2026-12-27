// 신고가 들어오면 운영자에게 알리는 글(앱 심사 대응, 가이드라인 1.2).
//
// 읽는 쪽(Firestore·FCM)은 reportNotify.ts에 있고, 여기에는 판단과 글만
// 둔다. 그래야 Firebase 없이 시험할 수 있다(communityBlock.ts와 같은 결).
//
// 신고 문서 모양은 앱 community_report_repository.dart와 firestore.rules의
// reports가 정한다.
// - 글: {reporterId, targetType: "post", postId, targetAuthorId, reason,
//   createdAt}
// - 댓글: 글에 commentId를 더한다
// - 문장: {reporterId, targetType: "sentence", sentenceId, targetAuthorId,
//   reason, createdAt} (postId 없음)
// - 만들기 도우미 답: {reporterId, targetType: "ai", prompt, answer,
//   targetAuthorId: "", reason, createdAt}. 물은 말과 답은 알림에 싣지 않는다

/** 운영자에게 보내는 알림 하나. */
export type ReportAlert = {
  title: string;
  body: string;
  data: Record<string, string>;
};

// Map으로 둔다. 객체로 두면 "constructor" 같은 값이 프로토타입의 것을 집는다.
const TARGET_LABELS = new Map<string, string>([
  ["post", "글"],
  ["comment", "댓글"],
  ["sentence", "문장"],
  ["ai", "만들기 도우미 답"],
]);

// 앱의 ReportReason과 같은 말이다. 운영자가 앱에서 본 그 말로 읽게 한다.
const REASON_LABELS = new Map<string, string>([
  ["wrong", "틀린 내용"],
  ["spam", "스팸·홍보"],
  ["abuse", "욕설·비하·괴롭힘"],
  ["sexual", "음란하거나 불쾌한 내용"],
  ["other", "그 밖의 문제"],
]);

/**
 * `OPERATOR_UIDS` 값을 uid 목록으로 바꾼다.
 *
 * 쉼표로 나누고, 앞뒤 빈칸을 떼고, 빈 것과 겹친 것은 뺀다. 값이 없으면
 * 빈 목록이다(그때는 알리지 않고 로그만 남긴다).
 *
 * @param {string | undefined} raw 환경 변수 값
 * @return {string[]} 운영자 uid들
 */
export function parseOperatorUids(raw: string | undefined): string[] {
  if (typeof raw !== "string") return [];
  const seen = new Set<string>();
  for (const part of raw.split(",")) {
    const uid = part.trim();
    if (uid.length > 0) seen.add(uid);
  }
  return [...seen];
}

/**
 * 글자면 그대로, 아니면 빈 글. FCM data는 글자만 받는다.
 *
 * @param {unknown} value 신고 문서의 칸 값
 * @return {string} 글자
 */
function text(value: unknown): string {
  return typeof value === "string" ? value : "";
}

/**
 * 신고 하나로 운영자 알림을 만든다.
 *
 * 제목은 늘 같고, 본문은 '무엇 · 왜'만 적는다. 신고한 사람은 적지 않는다
 * (운영자는 콘솔에서 문서를 연다).
 *
 * @param {string} reportId 신고 문서 id
 * @param {Record<string, unknown>} report 신고 문서 내용
 * @return {ReportAlert} 보낼 알림
 */
export function buildReportAlert(
  reportId: string,
  report: Record<string, unknown>
): ReportAlert {
  const targetType = text(report.targetType);
  const reason = text(report.reason);
  const targetLabel = TARGET_LABELS.get(targetType) ?? "기타";
  const reasonLabel = REASON_LABELS.get(reason) ?? "사유 없음";
  return {
    title: "신고가 들어왔어요",
    body: `${targetLabel} · ${reasonLabel}`,
    data: {
      notificationType: "report",
      reportId: text(reportId),
      targetType,
      postId: text(report.postId),
      commentId: text(report.commentId),
      sentenceId: text(report.sentenceId),
      targetAuthorId: text(report.targetAuthorId),
      reason,
    },
  };
}
