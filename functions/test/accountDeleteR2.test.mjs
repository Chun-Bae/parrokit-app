// 탈퇴하면 R2 파일도 지운다(6차). 글 사진·프로필 사진까지(A2).
//
// R2 공개 주소는 영구적이다(pub-….r2.dev). 전에는 Firestore 문서와 Auth
// 계정만 지워서, 주소를 아는 사람은 탈퇴한 사람의 영상·음성을 계속 받을
// 수 있었다. 탈퇴 창은 "모든 데이터가 지워진다"고 말한다.
//
// 실행: functions에서 `npm run test:accountdelete`
import {test} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFileSync} from "node:fs";

const require = createRequire(import.meta.url);
const {accountObjectPrefixes, userObjectPrefixes} =
  require("../lib/accountDelete.js");

const source = readFileSync("src/accountDelete.ts", "utf8");

const covers = (prefixes, key) =>
  prefixes.some((prefix) => key.startsWith(prefix));

// 글·댓글을 먼저 지우므로(accountContent.ts) 사진을 가리킬 것이 남지 않는다.
// 그래서 탈퇴는 그 사람 몫을 전부 지운다.
test("탈퇴는 클립·생성 영상·자막 원본·글 사진·프로필 사진을 모두 집는다", () => {
  const prefixes = accountObjectPrefixes("uid-1");
  for (const key of [
    "users/uid-1/clips/c1/video.mp4",
    "users/uid-1/content-studio/videos/g1.mp4",
    "caption-inputs/uid-1/r1/source.m4a",
    "users/uid-1/posts/p1/photo.jpg",
    "users/uid-1/profile_1763000000000.jpg",
  ]) {
    assert.ok(covers(prefixes, key), `${key}를 안 지운다`);
  }
});

// 고아 청소가 쓰는 좁은 목록은 탈퇴 목록 안에 있어야 한다. 밖에 있으면
// 탈퇴 때 안 지운 것을 청소가 지우거나, 그 반대가 된다.
test("고아 청소의 목록은 탈퇴 목록 안에 있다", () => {
  const wide = accountObjectPrefixes("uid-1");
  for (const prefix of userObjectPrefixes("uid-1")) {
    assert.ok(covers(wide, prefix), `${prefix}가 탈퇴 목록 밖이다`);
  }
});

// 접두사가 전부 /로 끝나야 한다. `users/uid-1`로 끝나면 `users/uid-10/`의
// 파일까지 긁는다.
test("접두사는 슬래시로 끝난다", () => {
  for (const prefix of [
    ...accountObjectPrefixes("uid-1"),
    ...userObjectPrefixes("uid-1"),
  ]) {
    assert.ok(prefix.endsWith("/"), `${prefix}가 /로 끝나지 않는다`);
    assert.ok(prefix.includes("uid-1"), `${prefix}에 uid가 없다`);
  }
});

test("이름이 겹치는 다른 사람의 파일은 집지 않는다", () => {
  const prefixes = accountObjectPrefixes("uid-1");
  assert.ok(!covers(prefixes, "users/uid-10/clips/c1/video.mp4"));
  assert.ok(!covers(prefixes, "users/uid-10/profile_1.jpg"));
  assert.ok(!covers(prefixes, "caption-inputs/uid-10/r1/source.m4a"));
  assert.ok(!covers(prefixes, "users/uid-2/posts/p1/photo.jpg"));
});

// `users/a/clips`라는 uid는 `users/a/clips/`가 되어 a의 파일을 집는다.
test("이상한 uid는 아무것도 집지 않는다", () => {
  assert.deepEqual(accountObjectPrefixes(""), []);
  assert.deepEqual(accountObjectPrefixes("a/clips"), []);
});

// 고아 청소는 1.0.5로 탈퇴한 사람도 만난다. 그 사람의 글은 남아 있어
// 사진 주소를 박아 두고 있다(post.authorAvatarUrl, 글 본문 사진).
// 좁은 목록에 글 사진·프로필 사진이 들어가면 남의 화면에서 사진이 깨진다.
test("고아 청소의 좁은 목록은 공개 글·프로필 사진을 건드리지 않는다", () => {
  const prefixes = userObjectPrefixes("uid-1");
  assert.ok(
    !prefixes.includes("users/uid-1/"),
    "users/{uid}/ 를 통째로 지우면 남아 있는 글의 사진이 깨진다"
  );
  for (const prefix of prefixes) {
    assert.ok(!prefix.includes("/posts/"), `${prefix}가 글 사진을 집는다`);
    assert.ok(!prefix.includes("profile"), `${prefix}가 프로필 사진을 집는다`);
  }
});

test("uid가 섞이지 않는다", () => {
  for (const prefix of [
    ...accountObjectPrefixes("uid-1"),
    ...userObjectPrefixes("uid-1"),
  ]) {
    assert.ok(!prefix.includes("uid-2"));
  }
  assert.notDeepEqual(
    accountObjectPrefixes("uid-1"),
    accountObjectPrefixes("uid-2")
  );
});

// 글 사진은 글을 지운 **뒤에** 지워야 한다. 거꾸로면 중간에 끊겼을 때
// 사진이 깨진 글이 남의 화면에 남는다. 투표한 글 목록은 users/{uid} 아래에
// 있으므로 그 문서보다 먼저 남의 글을 치워야 한다.
test("글·댓글 → 사람 문서 → 프로필 → 파일 → Auth 순으로 지운다", () => {
  const order = [
    "deleteUserContent(db, uid",
    "db.recursiveDelete(userRef",
    'collection("profiles").doc(uid).delete()',
    "r2DeletePrefix(prefix)",
    "admin.auth().deleteUser(uid)",
  ].map((needle) => {
    const at = source.indexOf(needle);
    assert.ok(at > 0, `${needle}가 없다`);
    return at;
  });
  for (let i = 1; i < order.length; i++) {
    assert.ok(order[i - 1] < order[i], `${i}번째 단계의 순서가 어긋났다`);
  }
});

// 탈퇴 목록(전부)으로 지운다. 좁은 목록으로 돌면 글 사진·프로필 사진이 남는다.
test("탈퇴는 넓은 목록으로 지운다", () => {
  assert.match(source, /for \(const prefix of accountObjectPrefixes\(uid\)\)/);
  assert.ok(!/for \(const prefix of userObjectPrefixes\(uid\)\)/.test(source));
});

// 초당 50으로 묶으면 문서 1만 개에 200초가 든다. 300초 안에 끝나야 한다.
test("지우기 속도를 낮게 묶지 않는다", () => {
  assert.match(source, /db\.bulkWriter\(\)/);
  assert.ok(!/bulkWriter\(\{/.test(source), "BulkWriter에 속도 제한을 걸었다");
});

// 순서가 핵심이다. Auth 계정을 지우면 앱이 다시 부를 수 없으므로, 파일을
// 그 앞에서 지워야 한다. 뒤에 두면 중간에 끊겼을 때 파일을 치울 주인이
// 사라진다.
test("파일을 Auth 계정보다 먼저 지운다", () => {
  const r2At = source.indexOf("r2DeletePrefix(prefix)");
  const authAt = source.indexOf("admin.auth().deleteUser(uid)");
  assert.ok(r2At > 0, "R2 삭제가 없다");
  assert.ok(authAt > 0, "Auth 삭제가 없다");
  assert.ok(r2At < authAt, "R2 삭제가 Auth 삭제보다 뒤에 있다");
});

// R2 설정이 어긋나 있는 동안 아무도 탈퇴할 수 없게 되면 지금보다 나쁘다.
// 그래서 파일 삭제가 터져도 탈퇴는 끝낸다.
test("파일 삭제가 터져도 탈퇴는 끝낸다", () => {
  const start = source.indexOf(
    "for (const prefix of accountObjectPrefixes(uid))"
  );
  const end = source.indexOf("admin.auth().deleteUser(uid)");
  assert.ok(start > 0 && end > start);
  const block = source.slice(start, end);
  assert.match(block, /} catch \(error\) {/);
  assert.ok(
    !/throw /.test(block),
    "파일 삭제 쪽에서 던지면 탈퇴가 막힌다"
  );
  // 못 지운 것은 흔적을 남긴다. Auth 계정이 사라지면 이게 유일한 기록이다.
  assert.match(block, /collection\("r2_orphans"\)/);
  // 글·댓글을 지운 뒤라는 표시. 고아 청소가 이걸 보고 글 사진까지 치운다.
  assert.match(block, /contentDeleted: true/);
});

// 시크릿을 안 걸면 R2 자격이 없어 런타임에서 삭제가 전부 실패한다.
test("R2 시크릿과 넉넉한 시간을 건다", () => {
  assert.match(source, /secrets: r2Secrets/);
  assert.match(source, /timeoutSeconds: 300/);
});
