/**
 * 주인이 사라진 R2 파일을 뒤늦게 치운다(6차 반복 68).
 *
 * 반복 67이 `deleteAccount`에서 R2 파일을 지우게 했다. 그래도 두 구멍이 남는다.
 *
 * 1. **1.0.5로 탈퇴한 사람.** 그 판에는 `deleteAccount` 콜러블이 없다.
 *    앱이 문서를 지우고 Auth 계정을 지웠으니 **파일만 남아 있다**
 * 2. **탈퇴 중에 R2 삭제가 터진 경우.** `deleteAccount`는 탈퇴 자체를 막지 않고
 *    못 지운 키를 `r2_orphans/{uid}`에 적어 둔다. 그걸 읽어 다시 지우는 것이 없었다
 *
 * **무엇을 '주인 없음'으로 보나 — 둘 다 없을 때만이다.**
 * `users/{uid}` 문서가 없고 **그리고** Auth 계정도 없을 때. 하나라도 살아 있으면
 * 건드리지 않는다. 문서만 보고 지우면, 가입은 했지만 문서가 아직 안 만들어진
 * 사람이나 읽기가 한 번 실패한 사람의 파일이 날아간다. **되돌릴 수 없는 삭제라
 * 모르는 쪽은 전부 '건드리지 않는다'로 둔다.**
 *
 * 지우는 범위는 `userObjects.ts`의 좁은 접두사(userObjectPrefixes)다. 공개 글
 * 사진과 프로필 사진은 담기지 않는다 - 1.0.5로 탈퇴한 사람은 글이 아직 남아
 * 그 사진을 박아 두고 있다.
 *
 * **예외는 하나다(A2).** 새 `deleteAccount`는 글·댓글을 먼저 지우고 파일을
 * 지운다. 거기서 파일을 못 지우면 `r2_orphans/{uid}`에 `contentDeleted: true`를
 * 적는다. 그 사람은 사진을 가리킬 글이 없으므로 탈퇴 목록 전부
 * (accountObjectPrefixes)를 치운다. 그래도 위의 '둘 다 없을 때만'은 똑같이
 * 지킨다. 표시를 못 읽으면 좁게 치운다.
 */

import * as admin from "firebase-admin";
import {onSchedule} from "firebase-functions/v2/scheduler";
import {r2DeleteKeys, r2List, r2Secrets} from "./r2Client";
import {sweepTargets} from "./userObjects";

/**
 * 글·댓글까지 지운 뒤 파일을 못 지운 사람(`r2_orphans/{uid}.contentDeleted`).
 *
 * 읽다가 터지면 빈 목록이다. 모르면 좁게 치운다.
 *
 * @param {admin.firestore.Firestore} db Firestore
 * @return {Promise<Set<string>>} 넓게 치워도 되는 사람
 */
async function contentDeletedUids(
  db: admin.firestore.Firestore
): Promise<Set<string>> {
  try {
    const snapshot = await db
      .collection("r2_orphans")
      .where("contentDeleted", "==", true)
      .select()
      .get();
    return new Set(snapshot.docs.map((doc) => doc.id));
  } catch (error) {
    console.warn("[R2] orphan sweep: contentDeleted 표시를 못 읽었다", error);
    return new Set();
  }
}

/**
 * 한 번에 보는 사람 수. 넘으면 다음 차례로 넘긴다.
 *
 * 상한을 두는 이유는 둘이다. 시간(하루 한 번이라 급하지 않다)과,
 * **버그가 생겼을 때 번지는 범위**다.
 */
export const MAX_UIDS_PER_RUN = 200;

/** 문서와 Auth 계정을 읽을 수 있는 것. 테스트에서 가짜를 끼운다. */
export type DocStore = {
  collection(name: string): {
    doc(id: string): {get(): Promise<{exists: boolean}>};
  };
};

/** Auth 계정을 읽을 수 있는 것. 테스트에서 가짜를 끼운다. */
export type AuthStore = {getUser(uid: string): Promise<unknown>};

/**
 * 이 사람이 정말 떠났나. **문서도 없고 Auth 계정도 없을 때만** true.
 *
 * 읽다가 터지면 던진다. 부르는 쪽은 그걸 '모른다'로 보고 건드리지 않는다.
 * `auth/user-not-found`만 '없다'로 센다 — 다른 오류(권한, 네트워크)를
 * '없다'로 보면 살아 있는 사람의 파일을 지운다.
 *
 * @param {DocStore} db Firestore
 * @param {AuthStore} auth Auth
 * @param {string} uid 볼 사람
 * @return {Promise<boolean>} 떠났으면 true
 */
export async function accountGone(
  db: DocStore,
  auth: AuthStore,
  uid: string
): Promise<boolean> {
  const snapshot = await db.collection("users").doc(uid).get();
  if (snapshot.exists) return false;
  try {
    await auth.getUser(uid);
    return false;
  } catch (error) {
    const code = (error as {code?: string}).code;
    if (code === "auth/user-not-found") return true;
    throw error;
  }
}

export const cleanupOrphanUserObjects = onSchedule(
  {
    // 자막 원본 청소(04:00)가 끝난 뒤에 돈다.
    schedule: "every day 04:30",
    timeZone: "Asia/Seoul",
    memory: "512MiB",
    // 나열에 수천 개가 걸릴 수 있다. 기본 60초로는 모자란다.
    timeoutSeconds: 540,
    secrets: r2Secrets,
  },
  async () => {
    const keys = [
      ...(await r2List("users/")).map((object) => object.key),
      ...(await r2List("caption-inputs/")).map((object) => object.key),
    ];
    const db = admin.firestore();
    const targets = sweepTargets(keys, await contentDeletedUids(db));

    const auth = admin.auth();
    let checked = 0;
    let goneUids = 0;
    let removed = 0;
    let failed = 0;
    let skipped = 0;
    const cleared: string[] = [];

    for (const [uid, uidKeys] of targets) {
      if (checked >= MAX_UIDS_PER_RUN) {
        console.log(
          `[R2] orphan sweep: ${MAX_UIDS_PER_RUN}명까지만 봤다. ` +
            `${targets.size - checked}명은 다음 차례`
        );
        break;
      }
      checked++;

      let gone: boolean;
      try {
        gone = await accountGone(db, auth, uid);
      } catch (error) {
        // 모르면 건드리지 않는다.
        skipped++;
        console.warn("[R2] orphan sweep: 주인을 확인 못 했다", error);
        continue;
      }
      if (!gone) continue;

      goneUids++;
      const result = await r2DeleteKeys(uidKeys);
      removed += result.deleted;
      failed += result.failed.length;
      if (result.failed.length === 0) cleared.push(uid);
    }

    // 다 지운 사람은 `r2_orphans` 기록을 치운다. 남은 것이 있으면 그대로 둔다.
    for (const uid of cleared) {
      try {
        await db.collection("r2_orphans").doc(uid).delete();
      } catch (error) {
        console.warn("[R2] orphan sweep: r2_orphans 기록 못 치웠다", error);
      }
    }

    console.log(
      `[R2] orphan sweep: 사람 ${checked}명 봄, 떠난 사람 ${goneUids}명, ` +
        `${removed}개 지움, ${failed}개 실패, ${skipped}명 건너뜀`
    );
  }
);
