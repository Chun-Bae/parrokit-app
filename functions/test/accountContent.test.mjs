// 탈퇴할 때 users/{uid} 밖의 것까지 지운다(A2). Firestore 에뮬레이터 위에서 돈다.
//
// 탈퇴 창은 "모든 데이터가 지워진다"고 말한다. 전에는 공개 글, 남의 글에 단
// 댓글, 투표 기록, 신고, 문장, 단어가 그대로 남았다. 여기서는 그것들이
// 지워지는지, **남의 것은 건드리지 않는지**, 두 번 불러도 같은지를 본다.
//
// 실행: functions에서 `npm run test:accountcontent`
import {test, beforeEach} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFileSync} from "node:fs";

const require = createRequire(import.meta.url);
const admin = require("firebase-admin");
admin.initializeApp({projectId: "demo-parrokit"});
const db = admin.firestore();
const {
  deleteUserContent,
  removeUserComments,
  isMissingIndex,
  DELETED_COMMENT_CONTENT,
  DELETED_COMMENT_STATUS,
  OWNED_COLLECTIONS,
} = require("../lib/accountContent.js");

const ME = "uid-me";
const OTHER = "uid-other";

beforeEach(async () => {
  const response = await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-parrokit/databases/(default)/documents`,
    {method: "DELETE"}
  );
  assert.ok(response.ok);
});

const exists = async (path) => (await db.doc(path).get()).exists;
const data = async (path) => (await db.doc(path).get()).data();

let clock = 0;
const comment = (authorId, fields = {}) => ({
  authorId,
  authorNickname: authorId === ME ? "나" : "남",
  authorAvatarUrl: authorId === ME ? "https://pub.example/users/uid-me/profile_1.jpg" : null,
  content: `${authorId}의 댓글`,
  parentId: null,
  postType: "board",
  likeCount: 0,
  status: "active",
  isAccepted: false,
  // 갈래별 쿼리가 createdAt으로 줄을 세운다. 같은 값이면 순서가 흔들린다.
  createdAt: new Date(Date.UTC(2026, 11, 1) + clock++ * 1000).toISOString(),
  ...fields,
});

/**
 * 탈퇴하는 사람(ME)과 남(OTHER)이 섞인 커뮤니티.
 *
 * - posts/mine: 내 글. 남의 댓글과 남의 투표가 달려 있다
 * - posts/theirs: 남의 글. 내 댓글 넷과 남의 댓글 둘, 내 투표가 있다
 *   - c-plain: 답글 없는 내 댓글 → 지운다
 *   - c-replied: 남이 답글(c-reply)을 단 내 댓글 → 비운다
 *   - c-my-reply: 남의 댓글(c-their)에 단 내 답글 → 지운다
 *   - c-accepted: 채택된 내 답변 → 비운다
 * - posts/gone: 이미 지워진 글(문서 없음)에 남은 내 투표
 */
async function seed() {
  const batch = db.batch();
  batch.set(db.doc("posts/mine"), {authorId: ME, postType: "vote", commentCount: 1});
  batch.set(db.doc("posts/mine/comments/c-on-mine"), comment(OTHER));
  batch.set(db.doc(`posts/mine/voters/${OTHER}`), {userId: OTHER, selectedOption: 0});

  batch.set(db.doc("posts/theirs"), {
    authorId: OTHER,
    postType: "board",
    commentCount: 6,
    voteOptions: [{text: "가", count: 1}, {text: "나", count: 1}],
  });
  batch.set(db.doc("posts/theirs/comments/c-plain"), comment(ME));
  batch.set(db.doc("posts/theirs/comments/c-replied"), comment(ME, {likeCount: 3}));
  batch.set(
    db.doc("posts/theirs/comments/c-reply"),
    comment(OTHER, {parentId: "c-replied", replyToNickname: "나"})
  );
  batch.set(db.doc("posts/theirs/comments/c-their"), comment(OTHER));
  batch.set(
    db.doc("posts/theirs/comments/c-my-reply"),
    comment(ME, {parentId: "c-their"})
  );
  batch.set(
    db.doc("posts/theirs/comments/c-accepted"),
    comment(ME, {isAccepted: true, postType: "question"})
  );
  batch.set(db.doc(`posts/theirs/voters/${ME}`), {userId: ME, selectedOption: 1});
  batch.set(db.doc(`posts/theirs/voters/${OTHER}`), {userId: OTHER, selectedOption: 0});
  batch.set(db.doc(`users/${ME}/voted_posts/theirs`), {postId: "theirs", selectedOption: 1});
  batch.set(db.doc(`posts/gone/voters/${ME}`), {userId: ME, selectedOption: 0});
  batch.set(db.doc(`users/${ME}/voted_posts/gone`), {postId: "gone", selectedOption: 0});

  batch.set(db.doc("reports/r-mine"), {reporterId: ME, targetAuthorId: OTHER});
  batch.set(db.doc("reports/r-theirs"), {reporterId: OTHER, targetAuthorId: ME});

  batch.set(db.doc("sentences/s-mine"), {ownerId: ME, authorId: ME, visibility: "public"});
  batch.set(db.doc("sentences/s-mine-private"), {ownerId: ME, authorId: ME, visibility: "private"});
  // 남이 내 공개 문장을 가져간 사본. 그 사람의 학습 기록이다.
  batch.set(db.doc("sentences/s-their-copy"), {ownerId: OTHER, authorId: ME, visibility: "private"});
  batch.set(db.doc("words/w-mine"), {ownerId: ME, word: "apple"});
  batch.set(db.doc("words/w-theirs"), {ownerId: OTHER, word: "pear"});

  batch.set(db.doc(`chatbot-usage/${ME}_2026-12-01`), {uid: ME, count: 3});
  batch.set(db.doc(`chatbot-usage/${OTHER}_2026-12-01`), {uid: OTHER, count: 1});
  batch.set(db.doc(`sentence-assist-usage/${ME}_2026-12-01`), {uid: ME, count: 2});
  batch.set(db.doc("content-studio-videos/g1"), {uid: ME, prompt: "내 프롬프트"});
  batch.set(db.doc("content-studio-videos/g2"), {uid: OTHER, prompt: "남의 프롬프트"});
  await batch.commit();
}

test("내 글과 그 아래(남의 댓글·투표자 포함)를 지운다", async () => {
  await seed();
  await deleteUserContent(db, ME);

  assert.equal(await exists("posts/mine"), false);
  assert.equal(await exists("posts/mine/comments/c-on-mine"), false);
  assert.equal(await exists(`posts/mine/voters/${OTHER}`), false);
  assert.equal(await exists("posts/theirs"), true, "남의 글은 그대로");
});

test("남의 글에 단 댓글은 지우고, 남이 답글을 달았거나 채택된 것은 비운다", async () => {
  await seed();
  const result = await deleteUserContent(db, ME);

  assert.equal(await exists("posts/theirs/comments/c-plain"), false);
  assert.equal(await exists("posts/theirs/comments/c-my-reply"), false);
  assert.equal(result.commentsDeleted, 2);
  assert.equal(result.commentsBlanked, 2);

  for (const id of ["c-replied", "c-accepted"]) {
    const blanked = await data(`posts/theirs/comments/${id}`);
    assert.ok(blanked, `${id}가 사라졌다 - 남의 답글이 화면에서 버려진다`);
    assert.equal(blanked.status, DELETED_COMMENT_STATUS);
    assert.equal(blanked.content, DELETED_COMMENT_CONTENT);
    assert.equal(blanked.authorId, "", "나를 가리키는 것이 남았다");
    assert.equal(blanked.authorNickname, "");
    assert.equal(blanked.authorAvatarUrl, null);
  }
  const accepted = await data("posts/theirs/comments/c-accepted");
  assert.equal(accepted.isAccepted, true, "질문은 채택 완료로 남는다");
  assert.equal((await data("posts/theirs/comments/c-replied")).likeCount, 3);

  // 남의 댓글은 그대로다.
  assert.equal((await data("posts/theirs/comments/c-reply")).content, `${OTHER}의 댓글`);
  assert.equal((await data("posts/theirs/comments/c-their")).authorId, OTHER);
});

// 지운 만큼만 내린다. 비운 것은 앱이 지운 댓글처럼 수에 남는다.
test("지운 댓글 수만큼 commentCount를 내린다", async () => {
  await seed();
  await deleteUserContent(db, ME);
  assert.equal((await data("posts/theirs")).commentCount, 4);
});

test("남의 글에 한 내 투표 기록을 지우고, 표 수는 그대로 둔다", async () => {
  await seed();
  const result = await deleteUserContent(db, ME);

  assert.equal(await exists(`posts/theirs/voters/${ME}`), false);
  assert.equal(await exists(`posts/gone/voters/${ME}`), false, "지워진 글에 남은 것도");
  assert.equal(await exists(`posts/theirs/voters/${OTHER}`), true);
  assert.equal(result.votes, 2);
  assert.deepEqual(
    (await data("posts/theirs")).voteOptions.map((option) => option.count),
    [1, 1]
  );
});

test("내가 한 신고, 내 문장·단어, 사용량, 영상 기록을 지우고 남의 것은 둔다", async () => {
  await seed();
  await deleteUserContent(db, ME);

  for (const path of [
    "reports/r-mine",
    "sentences/s-mine",
    "sentences/s-mine-private",
    "words/w-mine",
    `chatbot-usage/${ME}_2026-12-01`,
    `sentence-assist-usage/${ME}_2026-12-01`,
    "content-studio-videos/g1",
  ]) {
    assert.equal(await exists(path), false, `${path}가 남았다`);
  }
  for (const path of [
    "reports/r-theirs",
    "sentences/s-their-copy",
    "words/w-theirs",
    `chatbot-usage/${OTHER}_2026-12-01`,
    "content-studio-videos/g2",
  ]) {
    assert.equal(await exists(path), true, `${path}가 사라졌다 - 남의 것이다`);
  }
});

// 앱이 60초에 접고 다시 누르면 같은 일을 또 한다. 수를 두 번 내리면 안 된다.
test("두 번 불러도 같다", async () => {
  await seed();
  await deleteUserContent(db, ME);
  const again = await deleteUserContent(db, ME);

  assert.equal(again.posts, 0);
  assert.equal(again.commentsDeleted, 0);
  assert.equal(again.commentsBlanked, 0);
  assert.equal((await data("posts/theirs")).commentCount, 4);
});

test("겹쳐 불러도 수를 두 번 내리지 않는다", async () => {
  await seed();
  await Promise.all([deleteUserContent(db, ME), deleteUserContent(db, ME)]);
  assert.equal((await data("posts/theirs")).commentCount, 4);
});

// 쪽으로 나눠 읽는다. 한 쪽이 꽉 차도 다음 쪽을 놓치지 않는다.
test("쪽을 넘겨 가며 전부 지운다", async () => {
  const batch = db.batch();
  for (let i = 0; i < 7; i++) {
    batch.set(db.doc(`words/w${i}`), {ownerId: ME, word: `w${i}`});
    batch.set(db.doc(`posts/p${i}`), {authorId: ME, postType: "board"});
    batch.set(db.doc(`posts/p${i}/comments/c`), comment(OTHER));
    batch.set(db.doc(`posts/theirs/comments/m${i}`), comment(ME));
    batch.set(db.doc(`users/${ME}/voted_posts/v${i}`), {postId: `v${i}`});
    batch.set(db.doc(`posts/v${i}/voters/${ME}`), {userId: ME});
  }
  batch.set(db.doc("posts/theirs"), {authorId: OTHER, commentCount: 7});
  await batch.commit();

  const result = await deleteUserContent(db, ME, {pageSize: 2});
  assert.equal(result.posts, 7);
  assert.equal(result.commentsDeleted, 7);
  assert.equal(result.votes, 7);
  assert.equal(result.owned.words, 7);
  assert.equal((await db.collection("words").get()).size, 0);
  assert.equal((await db.collection("posts").where("authorId", "==", ME).get()).size, 0);
  assert.equal((await db.collectionGroup("voters").get()).size, 0);
  assert.equal((await data("posts/theirs")).commentCount, 0);
});

// 비운 댓글은 authorId가 비어 다음 쪽 쿼리에 다시 걸리지 않는다.
test("비운 댓글이 많아도 끝난다", async () => {
  const batch = db.batch();
  batch.set(db.doc("posts/theirs"), {authorId: OTHER, commentCount: 10});
  for (let i = 0; i < 5; i++) {
    batch.set(db.doc(`posts/theirs/comments/m${i}`), comment(ME));
    batch.set(
      db.doc(`posts/theirs/comments/r${i}`),
      comment(OTHER, {parentId: `m${i}`})
    );
  }
  await batch.commit();

  const result = await removeUserComments(db, ME, 2);
  assert.equal(result.blanked, 5);
  assert.equal(result.deleted, 0);
  assert.equal((await data("posts/theirs")).commentCount, 10);
});

// 내 답글만 달린 내 댓글은 남길 까닭이 없다. 둘 다 지운다.
test("내 답글만 달린 내 댓글은 지운다", async () => {
  const batch = db.batch();
  batch.set(db.doc("posts/theirs"), {authorId: OTHER, commentCount: 2});
  batch.set(db.doc("posts/theirs/comments/m"), comment(ME));
  batch.set(db.doc("posts/theirs/comments/m-self"), comment(ME, {parentId: "m"}));
  await batch.commit();

  const result = await removeUserComments(db, ME);
  assert.equal(result.deleted, 2);
  assert.equal(await exists("posts/theirs/comments/m"), false);
  assert.equal((await data("posts/theirs")).commentCount, 0);
});

// 수가 이미 어긋나 0이면 음수로 내리지 않는다. 글이 없으면 댓글만 지운다
// (앱은 글을 지울 때 댓글을 남긴다).
test("수가 0이거나 글이 없어도 넘어지지 않는다", async () => {
  const batch = db.batch();
  batch.set(db.doc("posts/zero"), {authorId: OTHER, commentCount: 0});
  batch.set(db.doc("posts/zero/comments/m"), comment(ME));
  batch.set(db.doc("posts/deleted/comments/m"), comment(ME));
  await batch.commit();

  const result = await removeUserComments(db, ME);
  assert.equal(result.deleted, 2);
  assert.equal((await data("posts/zero")).commentCount, 0);
  assert.equal(await exists("posts/deleted"), false, "없는 글을 만들면 안 된다");
});

// 색인을 배포하기 전에는 활동 목록의 복합 색인으로 갈래마다 찾는다.
// 에뮬레이터는 색인을 따지지 않으므로 그 길을 직접 부른다.
test("갈래별로 찾아도 내 댓글을 전부 찾는다", async () => {
  const batch = db.batch();
  batch.set(db.doc("posts/b"), {authorId: OTHER, commentCount: 1});
  batch.set(db.doc("posts/q"), {authorId: OTHER, commentCount: 1});
  batch.set(db.doc("posts/v"), {authorId: OTHER, commentCount: 1});
  batch.set(db.doc("posts/b/comments/m"), comment(ME, {postType: "board"}));
  batch.set(db.doc("posts/q/comments/m"), comment(ME, {postType: "question"}));
  batch.set(db.doc("posts/v/comments/m"), comment(ME, {postType: "vote"}));
  for (let i = 0; i < 3; i++) {
    batch.set(db.doc(`posts/b/comments/x${i}`), comment(ME, {postType: "board"}));
  }
  await batch.commit();

  const result = await removeUserComments(db, ME, 2, true);
  assert.equal(result.deleted, 6);
  assert.equal(
    (await db.collectionGroup("comments").where("authorId", "==", ME).get()).size,
    0
  );
});

test("색인이 없다는 거절만 알아본다", () => {
  assert.equal(
    isMissingIndex({code: 9, message: "9 FAILED_PRECONDITION: The query requires a COLLECTION_GROUP_ASC index"}),
    true
  );
  assert.equal(isMissingIndex({code: 9, message: "transaction too old"}), false);
  assert.equal(isMissingIndex({code: 7, message: "index"}), false);
  assert.equal(isMissingIndex(null), false);
  assert.equal(isMissingIndex(new Error("index")), false);
});

// 앱이 지운 댓글과 탈퇴로 비운 댓글이 같아 보여야 한다.
test("비운 댓글의 글과 status가 앱과 같다", () => {
  const app = readFileSync("../lib/data/models/comment.dart", "utf8");
  assert.ok(
    app.includes(`deletedCommentContent = '${DELETED_COMMENT_CONTENT}'`),
    "앱의 deletedCommentContent와 다르다"
  );
  assert.ok(
    app.includes(`deletedCommentStatus = '${DELETED_COMMENT_STATUS}'`),
    "앱의 deletedCommentStatus와 다르다"
  );
});

// 앱이 주인을 적는 칸 이름과 같아야 쿼리에 걸린다. 어긋나면 조용히 남는다.
test("주인 칸 이름이 앱·규칙과 같다", () => {
  const owner = readFileSync("../lib/core/content/cloud_owner_field.dart", "utf8");
  assert.match(owner, /ownerIdField = 'ownerId'/);
  const report = readFileSync(
    "../lib/features/community/shared/data/community_report_repository.dart",
    "utf8"
  );
  assert.match(report, /'reporterId': reporterId/);
  const byName = Object.fromEntries(
    OWNED_COLLECTIONS.map(({collection, field}) => [collection, field])
  );
  assert.equal(byName.sentences, "ownerId");
  assert.equal(byName.words, "ownerId");
  assert.equal(byName.reports, "reporterId");
});
