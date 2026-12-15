// 공개 프로필(profiles/{uid})을 한 번 채운다.
//
// mirrorPublicProfile 트리거는 users/{uid}가 **바뀔 때만** profiles/{uid}를
// 쓴다. 트리거를 배포하기 전부터 있던 사람은 문서가 다시 쓰이기 전까지 공개
// 프로필이 없다. 그러면 앱에서 그 사람 이름이 '알 수 없음'으로 보이고, 그
// 사람을 차단하려 하면 '찾지 못했어요'가 난다. 트리거를 배포한 **뒤에**
// 이 스크립트로 채운다(앞에 돌리면 그 사이에 바뀐 사람이 빠질 수 있다).
//
// 사람 문서가 없는데 프로필만 남은 것(탈퇴한 사람)도 세고, --apply면 지운다.
//
// 고르는 칸은 트리거와 같은 publicProfileOf를 쓴다(lib/profileMirror.js).
// 그래서 먼저 빌드한다.
//
//   cd functions
//   npm run build
//   node scripts/backfill_public_profiles.mjs           # 보기만
//   node scripts/backfill_public_profiles.mjs --apply   # 쓰기
//
// 몇 번을 돌려도 결과가 같다(같은 값을 다시 쓴다).

import {readFileSync} from "node:fs";
import {createRequire} from "node:module";
import {dirname, resolve} from "node:path";
import {fileURLToPath} from "node:url";
import admin from "firebase-admin";

const here = dirname(fileURLToPath(import.meta.url));
const functionsDir = resolve(here, "..");
const apply = process.argv.includes("--apply");

const require = createRequire(import.meta.url);
const {publicProfileOf, PROFILES_COLLECTION} =
  require("../lib/profileMirror.js");

admin.initializeApp({
  credential: admin.credential.cert(
    JSON.parse(
      readFileSync(resolve(functionsDir, "service-account.json"), "utf8")
    )
  ),
});
const db = admin.firestore();
const {FieldPath, FieldValue} = admin.firestore;

const PAGE_SIZE = 500;
// Firestore 배치는 500개까지다. 넉넉히 둔다.
const BATCH_SIZE = 450;

/** 쓸 일을 모았다가 BATCH_SIZE씩 보낸다. */
async function commitAll(writes) {
  for (let i = 0; i < writes.length; i += BATCH_SIZE) {
    const batch = db.batch();
    for (const write of writes.slice(i, i + BATCH_SIZE)) write(batch);
    await batch.commit();
  }
}

/** 컬렉션 문서를 id 순으로 PAGE_SIZE씩 넘겨준다. */
async function* pages(name) {
  let last = null;
  for (;;) {
    let query = db
      .collection(name)
      .orderBy(FieldPath.documentId())
      .limit(PAGE_SIZE);
    if (last) query = query.startAfter(last);
    const snap = await query.get();
    if (snap.empty) return;
    yield snap.docs;
    last = snap.docs[snap.docs.length - 1];
    if (snap.size < PAGE_SIZE) return;
  }
}

// 1. 사람마다 공개 프로필을 쓴다.
const userIds = new Set();
let users = 0;
let withName = 0;
let withPhoto = 0;
for await (const docs of pages("users")) {
  const writes = [];
  for (const doc of docs) {
    users++;
    userIds.add(doc.id);
    const profile = publicProfileOf(doc.data());
    if (profile.displayName) withName++;
    if (profile.photoUrl) withPhoto++;
    const ref = db.collection(PROFILES_COLLECTION).doc(doc.id);
    // 트리거(applyProfileMirror)와 같은 모양으로 통째로 쓴다.
    writes.push((batch) =>
      batch.set(ref, {
        displayName: profile.displayName,
        photoUrl: profile.photoUrl,
        updatedAt: FieldValue.serverTimestamp(),
      })
    );
  }
  if (apply) await commitAll(writes);
}

// 2. 사람 문서가 없는 프로필을 치운다.
let stale = 0;
for await (const docs of pages(PROFILES_COLLECTION)) {
  const writes = [];
  for (const doc of docs) {
    if (userIds.has(doc.id)) continue;
    stale++;
    console.log(`사람 문서 없는 프로필: ${doc.id}`);
    writes.push((batch) => batch.delete(doc.ref));
  }
  if (apply) await commitAll(writes);
}

console.log(
  `${apply ? "썼다" : "쓸 것(보기만)"}: 프로필 ${users}개 ` +
    `(이름 있음 ${withName}, 사진 있음 ${withPhoto}), ` +
    `${apply ? "지웠다" : "지울 것"}: 주인 없는 프로필 ${stale}개`
);
