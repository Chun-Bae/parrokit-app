// 공개 프로필 미러(profiles/{uid}).
//
// users/{uid}는 이메일·푸시 토큰이 있어 주인만 읽게 좁혔다. 남에게 보이는
// 이름·사진은 트리거가 profiles/{uid}로 옮긴다. 여기서 보는 것은 셋이다.
// - 이메일·토큰 같은 칸이 공개 프로필로 새지 않는지
// - 이름·사진이 그대로인 쓰기는 건너뛰는지(사람 문서는 자주 쓰인다)
// - 사람 문서가 지워지면 프로필도 지우는지(탈퇴가 따로 챙기지 않는다)
//
// 실행: functions에서 `npm run build && node --test test/profileMirror.test.mjs`
import {test} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";

const require = createRequire(import.meta.url);
const {publicProfileOf, profileMirrorAction, applyProfileMirror} =
  require("../lib/profileMirror.js");

// --- 고르는 칸 ---

test("이름·사진만 고르고 앞뒤 빈칸을 뗀다", () => {
  const profile = publicProfileOf({
    displayName: "  앵무 ",
    photoUrl: " https://img/a.jpg ",
    email: "a@example.com",
    fcmTokens: ["t1"],
    parrots: 10,
  });
  assert.deepEqual(profile, {displayName: "앵무", photoUrl: "https://img/a.jpg"});
});

test("글자가 아니거나 비었으면 null", () => {
  assert.deepEqual(publicProfileOf({displayName: 3, photoUrl: "   "}), {
    displayName: null,
    photoUrl: null,
  });
  assert.deepEqual(publicProfileOf({}), {displayName: null, photoUrl: null});
  for (const value of [undefined, null, "x", 7]) {
    assert.deepEqual(publicProfileOf(value), {
      displayName: null,
      photoUrl: null,
    });
  }
});

// --- 할 일 ---

test("새로 생기면 이름이 없어도 쓴다", () => {
  assert.deepEqual(profileMirrorAction(undefined, {email: "a@b.c"}), {
    kind: "set",
    profile: {displayName: null, photoUrl: null},
  });
});

test("이름·사진이 그대로면 건너뛴다", () => {
  const before = {displayName: "앵무", photoUrl: "p", fcmTokens: []};
  const after = {
    displayName: "앵무",
    photoUrl: "p",
    fcmTokens: ["t"],
    unreadNotificationCount: 3,
  };
  assert.deepEqual(profileMirrorAction(before, after), {kind: "skip"});
});

test("빈칸만 달라진 것도 그대로로 본다", () => {
  assert.deepEqual(
    profileMirrorAction({displayName: "앵무"}, {displayName: " 앵무 "}),
    {kind: "skip"}
  );
});

test("이름이나 사진이 바뀌면 쓴다", () => {
  assert.deepEqual(
    profileMirrorAction({displayName: "앵무"}, {displayName: "앵무2"}),
    {kind: "set", profile: {displayName: "앵무2", photoUrl: null}}
  );
  assert.deepEqual(
    profileMirrorAction(
      {displayName: "앵무", photoUrl: "a"},
      {displayName: "앵무"}
    ),
    {kind: "set", profile: {displayName: "앵무", photoUrl: null}}
  );
});

test("사람 문서가 지워지면 지운다", () => {
  assert.deepEqual(profileMirrorAction({displayName: "앵무"}, undefined), {
    kind: "delete",
  });
});

// --- 쓰기 ---

function fakeDb() {
  const calls = [];
  return {
    calls,
    collection: (name) => ({
      doc: (id) => ({
        set: async (data) => {
          calls.push({op: "set", path: `${name}/${id}`, data});
        },
        delete: async () => {
          calls.push({op: "delete", path: `${name}/${id}`});
        },
      }),
    }),
  };
}

test("쓸 때는 profiles/{uid}에 이름·사진·시각만 통째로 쓴다", async () => {
  const db = fakeDb();
  const action = await applyProfileMirror(db, "u1", undefined, {
    displayName: "앵무",
    photoUrl: "https://img/a.jpg",
    email: "a@example.com",
    fcmTokens: ["t1"],
  });
  assert.equal(action.kind, "set");
  assert.equal(db.calls.length, 1);
  const [call] = db.calls;
  assert.equal(call.op, "set");
  assert.equal(call.path, "profiles/u1");
  assert.deepEqual(Object.keys(call.data).sort(), [
    "displayName",
    "photoUrl",
    "updatedAt",
  ]);
  assert.equal(call.data.displayName, "앵무");
  assert.equal(call.data.photoUrl, "https://img/a.jpg");
});

test("그대로면 아무것도 쓰지 않는다", async () => {
  const db = fakeDb();
  const same = {displayName: "앵무", photoUrl: "p"};
  const action = await applyProfileMirror(db, "u1", same, {...same, x: 1});
  assert.equal(action.kind, "skip");
  assert.deepEqual(db.calls, []);
});

test("지워지면 profiles/{uid}를 지운다", async () => {
  const db = fakeDb();
  await applyProfileMirror(db, "u1", {displayName: "앵무"}, undefined);
  assert.deepEqual(db.calls, [{op: "delete", path: "profiles/u1"}]);
});
