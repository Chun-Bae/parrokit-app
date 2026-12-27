// 신고가 들어오면 운영자에게 알리는 글(가이드라인 1.2).
//
// 전에는 신고가 reports에 남기만 하고 아무도 몰랐다. 여기서는 받을 사람을
// 고르는 것과 알림 글만 본다(보내는 쪽은 reportNotify.ts).
//
// 실행: functions에서 `npm run build && node --test test/reportAlert.test.mjs`
import {test} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";

const require = createRequire(import.meta.url);
const {parseOperatorUids, buildReportAlert} = require("../lib/reportAlert.js");

// --- 받을 사람 ---

test("값이 없으면 아무에게도 안 보낸다", () => {
  for (const raw of [undefined, null, "", "  ", ",", " , ,"]) {
    assert.deepEqual(parseOperatorUids(raw), [], String(raw));
  }
});

test("쉼표로 나누고 빈칸을 떼고 겹친 것은 뺀다", () => {
  assert.deepEqual(parseOperatorUids(" a, b ,a,, c "), ["a", "b", "c"]);
  assert.deepEqual(parseOperatorUids("naver:x-1"), ["naver:x-1"]);
});

// --- 알림 글 ---

test("글 신고", () => {
  const alert = buildReportAlert("r1", {
    reporterId: "me",
    targetType: "post",
    postId: "p1",
    targetAuthorId: "bad",
    reason: "spam",
  });
  assert.equal(alert.title, "신고가 들어왔어요");
  assert.equal(alert.body, "글 · 스팸·홍보");
  assert.deepEqual(alert.data, {
    notificationType: "report",
    reportId: "r1",
    targetType: "post",
    postId: "p1",
    commentId: "",
    sentenceId: "",
    targetAuthorId: "bad",
    reason: "spam",
  });
});

test("만들기 도우미 답 신고는 대화 내용을 알림에 싣지 않는다", () => {
  const alert = buildReportAlert("r9", {
    targetType: "ai",
    targetAuthorId: "",
    prompt: "비밀 물음",
    answer: "비밀 답",
    reason: "wrong",
  });
  assert.equal(alert.body, "만들기 도우미 답 · 틀린 내용");
  assert.ok(!JSON.stringify(alert).includes("비밀"));
});

test("댓글 신고", () => {
  const alert = buildReportAlert("r2", {
    targetType: "comment",
    postId: "p1",
    commentId: "c1",
    targetAuthorId: "bad",
    reason: "abuse",
  });
  assert.equal(alert.body, "댓글 · 욕설·비하·괴롭힘");
  assert.equal(alert.data.commentId, "c1");
});

test("문장 신고(글 id 없음)", () => {
  const alert = buildReportAlert("r3", {
    targetType: "sentence",
    sentenceId: "s1",
    targetAuthorId: "bad",
    reason: "sexual",
  });
  assert.equal(alert.body, "문장 · 음란하거나 불쾌한 내용");
  assert.equal(alert.data.sentenceId, "s1");
  assert.equal(alert.data.postId, "");
});

test("모르는 종류·사유도 알린다", () => {
  const alert = buildReportAlert("r4", {targetType: "user", reason: "boring"});
  assert.equal(alert.body, "기타 · 사유 없음");
  // 프로토타입 이름이 라벨로 새지 않는다.
  assert.equal(
    buildReportAlert("r5", {targetType: "constructor", reason: "toString"}).body,
    "기타 · 사유 없음"
  );
  assert.equal(buildReportAlert("r6", {reason: "other"}).body, "기타 · 그 밖의 문제");
});

test("data는 모두 글자다(FCM은 글자만 받는다)", () => {
  const alert = buildReportAlert("r7", {
    targetType: 3,
    postId: {id: "p"},
    commentId: null,
    targetAuthorId: ["x"],
    reason: undefined,
  });
  for (const [key, value] of Object.entries(alert.data)) {
    assert.equal(typeof value, "string", key);
  }
  assert.equal(alert.data.postId, "");
});
