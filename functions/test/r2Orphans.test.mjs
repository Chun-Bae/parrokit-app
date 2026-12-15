// 주인이 사라진 R2 파일을 치운다(6차 반복 68).
//
// 되돌릴 수 없는 삭제라, '모르는 때'가 전부 '건드리지 않는다'로 가는지를 본다.
//
// 실행: functions에서 `npm run test:orphans`
import {test} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFileSync} from "node:fs";

const require = createRequire(import.meta.url);
const {sweepTargets, uidOfKey, userObjectPrefixes, accountObjectPrefixes} =
  require("../lib/userObjects.js");
const {accountGone, MAX_UIDS_PER_RUN} = require("../lib/r2Orphans.js");

const source = readFileSync("src/r2Orphans.ts", "utf8");

// --- 무엇을 집나 ---

test("사람별로 묶는다", () => {
  const targets = sweepTargets([
    "users/a/clips/c1/video.mp4",
    "users/a/clips/c1/thumbnail.jpg",
    "users/b/clips/c2/video.mp4",
    "caption-inputs/a/r1/source.m4a",
    "users/a/content-studio/videos/g1.mp4",
  ]);
  assert.deepEqual([...targets.keys()].sort(), ["a", "b"]);
  assert.equal(targets.get("a").length, 4);
  assert.equal(targets.get("b").length, 1);
});

// 글 사진과 프로필 사진은 **담기지 않는다.** 담기지 않으므로 이 함수가
// 지울 수 없다. 남아 있는 글이 그 주소를 박아 두고 있다.
test("공개 글·프로필 사진은 담지 않는다", () => {
  const targets = sweepTargets([
    "users/a/posts/p1/photo.jpg",
    "users/a/profile_1763000000000.jpg",
    "users/a/clips/c1/video.mp4",
  ]);
  assert.equal(targets.get("a").length, 1);
  assert.deepEqual(targets.get("a"), ["users/a/clips/c1/video.mp4"]);
});

// 새 deleteAccount로 탈퇴하다 파일을 못 지운 사람(contentDeleted)은 글·댓글이
// 이미 없다. 그 사람만 글 사진·프로필 사진까지 담는다(A2).
test("글을 이미 지운 사람만 글·프로필 사진까지 담는다", () => {
  const keys = [
    "users/a/posts/p1/photo.jpg",
    "users/a/profile_1763000000000.jpg",
    "users/a/clips/c1/video.mp4",
    "users/b/posts/p2/photo.jpg",
    "users/b/profile_1763000000000.jpg",
    "users/b/clips/c2/video.mp4",
  ];
  const targets = sweepTargets(keys, new Set(["a"]));
  assert.equal(targets.get("a").length, 3);
  // b는 1.0.5로 떠났을 수 있다 - 글이 남아 사진을 박아 두고 있다.
  assert.deepEqual(targets.get("b"), ["users/b/clips/c2/video.mp4"]);
});

test("넓게 담아도 그 사람의 탈퇴 목록 밖은 담지 않는다", () => {
  const targets = sweepTargets(
    [
      "users/a/posts/p1/photo.jpg",
      "users/ab/posts/p1/photo.jpg",
      "caption-inputs/a/r1/source.m4a",
    ],
    new Set(["a"])
  );
  for (const key of targets.get("a")) {
    assert.ok(
      accountObjectPrefixes("a").some((prefix) => key.startsWith(prefix)),
      `${key}가 a의 탈퇴 목록 밖이다`
    );
  }
  assert.equal(targets.get("a").length, 2);
  assert.equal(targets.has("ab"), false, "ab는 넓게 담을 사람이 아니다");
});

test("모르는 모양은 담지 않는다", () => {
  const targets = sweepTargets([
    "clips/a/video.mp4",
    "users//clips/c1/video.mp4",
    "users/a",
    "",
    "something/else/entirely.mp4",
  ]);
  assert.equal(targets.size, 0);
});

test("uid를 키에서 읽는다", () => {
  assert.equal(uidOfKey("users/abc/clips/c1/video.mp4"), "abc");
  assert.equal(uidOfKey("caption-inputs/abc/r1/source.m4a"), "abc");
  assert.equal(uidOfKey("users//clips/x"), null);
  assert.equal(uidOfKey("posts/p1/photo.jpg"), null);
  assert.equal(uidOfKey("users/abc"), null);
});

// 탈퇴할 때 지우는 쪽과 **같은 목록**을 봐야 한다. 두 벌이 되면 한쪽만
// 고쳐 조용히 어긋난다.
test("탈퇴 때와 같은 접두사를 쓴다", () => {
  const prefixes = userObjectPrefixes("a");
  const targets = sweepTargets([
    "users/a/clips/c/v.mp4",
    "users/a/content-studio/videos/g.mp4",
    "caption-inputs/a/r/s.m4a",
  ]);
  for (const key of targets.get("a")) {
    assert.ok(
      prefixes.some((prefix) => key.startsWith(prefix)),
      `${key}가 탈퇴 때 지우는 접두사 밖이다`
    );
  }
});

// --- 누구 것을 지워도 되나 ---

const store = (exists) => ({
  collection: () => ({doc: () => ({get: async () => ({exists})})}),
});
const authWith = (user) => ({
  getUser: async () => {
    if (user) return user;
    const error = new Error("no user");
    error.code = "auth/user-not-found";
    throw error;
  },
});

test("문서가 살아 있으면 건드리지 않는다", async () => {
  assert.equal(await accountGone(store(true), authWith(null), "a"), false);
});

test("Auth 계정이 살아 있으면 건드리지 않는다", async () => {
  assert.equal(await accountGone(store(false), authWith({uid: "a"}), "a"), false);
});

test("둘 다 없을 때만 지워도 된다고 본다", async () => {
  assert.equal(await accountGone(store(false), authWith(null), "a"), true);
});

// 권한·네트워크 오류를 '없다'로 보면 살아 있는 사람의 파일이 날아간다.
test("user-not-found가 아닌 오류는 던진다", async () => {
  const auth = {
    getUser: async () => {
      const error = new Error("권한 없음");
      error.code = "auth/insufficient-permission";
      throw error;
    },
  };
  await assert.rejects(() => accountGone(store(false), auth, "a"));
});

test("문서 읽기가 터지면 던진다", async () => {
  const db = {
    collection: () => ({
      doc: () => ({
        get: async () => {
          throw new Error("읽기 실패");
        },
      }),
    }),
  };
  await assert.rejects(() => accountGone(db, authWith(null), "a"));
});

// --- 함수가 그 판단을 실제로 지키나 ---

test("주인을 확인 못 하면 건너뛴다", () => {
  const call = source.indexOf("gone = await accountGone(db, auth, uid)");
  assert.ok(call > 0, "accountGone을 부르지 않는다");
  // accountGone이 던졌을 때의 catch 블록만 떼어 본다.
  const catchAt = source.indexOf("} catch (error) {", call);
  const after = source.indexOf("if (!gone) continue;", catchAt);
  assert.ok(catchAt > call && after > catchAt);
  const block = source.slice(catchAt, after);
  // 다음 사람으로 넘어간다.
  assert.match(block, /continue;/);
  // 모르는 것을 '떠났다'로 바꿔 놓으면 안 된다.
  assert.ok(
    !/gone\s*=/.test(block),
    "주인을 확인 못 했는데 떠난 것으로 두면 산 사람 파일이 날아간다"
  );
  assert.ok(!/r2Delete/.test(block), "확인 못 한 채로 지우면 안 된다");
});

test("떠나지 않은 사람은 넘어간다", () => {
  assert.match(source, /if \(!gone\) continue;/);
  const at = source.indexOf("if (!gone) continue;");
  const deleteAt = source.indexOf("r2DeleteKeys(uidKeys)");
  assert.ok(deleteAt > at, "지우기가 '떠났나' 검사보다 앞에 있다");
});

test("다 지운 사람만 r2_orphans 기록을 치운다", () => {
  assert.match(source, /if \(result\.failed\.length === 0\) cleared\.push\(uid\)/);
  assert.match(source, /for \(const uid of cleared\)/);
  const at = source.indexOf('collection("r2_orphans").doc(uid).delete()');
  assert.ok(at > source.indexOf("for (const uid of cleared)"));
});

// 넓게 치울 사람은 새 탈퇴가 남긴 표시로만 고른다. 표시를 못 읽으면 좁게 —
// 모르는 쪽은 '건드리지 않는다'로 둔다.
test("contentDeleted 표시로만 넓게 치우고, 못 읽으면 좁게 치운다", () => {
  assert.match(source, /where\("contentDeleted", "==", true\)/);
  assert.match(source, /sweepTargets\(keys, await contentDeletedUids\(db\)\)/);
  const fn = source.slice(
    source.indexOf("async function contentDeletedUids"),
    source.indexOf("export const cleanupOrphanUserObjects")
  );
  const catchAt = fn.indexOf("} catch (error) {");
  assert.ok(catchAt > 0, "읽기 실패를 잡지 않는다");
  assert.match(fn.slice(catchAt), /return new Set\(\);/);
});

test("한 번에 보는 사람 수에 상한이 있다", () => {
  assert.ok(MAX_UIDS_PER_RUN > 0 && MAX_UIDS_PER_RUN <= 1000);
  assert.match(source, /if \(checked >= MAX_UIDS_PER_RUN\)/);
});

test("R2 시크릿과 넉넉한 시간을 건다", () => {
  assert.match(source, /secrets: r2Secrets/);
  assert.match(source, /timeoutSeconds: 540/);
  // 자막 원본 청소(04:00)와 겹치지 않는다.
  assert.match(source, /schedule: "every day 04:30"/);
});
