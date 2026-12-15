/**
 * 남에게 보여도 되는 프로필만 `profiles/{uid}`로 옮겨 둔다(앱 심사 대응).
 *
 * `users/{uid}`에는 이메일(`email`)과 푸시 토큰(`fcmTokens`)이 들어 있다.
 * 그런데 규칙이 `allow read: if request.auth != null`이라 **로그인한 누구나
 * 남의 문서를 통째로 읽을 수 있었다.** 앱이 남의 문서를 읽은 까닭은 이름과
 * 사진(글쓴이·문장 올린 사람)뿐이었다. 규칙은 칸을 골라 읽게 할 수 없으므로
 * `users/{uid}`는 주인만 읽게 좁히고, 이름·사진만 여기에 따로 둔다.
 *
 * - 앱은 `profiles/{uid}`를 **읽기만** 한다(firestore.rules: write if false).
 *   쓰는 것은 이 트리거뿐이라 남의 이름·사진을 바꿔 칠 길이 없다
 * - `users/{uid}`가 지워지면 여기서도 지운다. 그래서 탈퇴(`deleteAccount`)는
 *   이 문서를 따로 챙기지 않아도 된다
 * - 사람 문서는 자주 쓰인다(fcmTokens, unreadNotificationCount, updatedAt…).
 *   이름·사진이 그대로면 **쓰지 않는다.** 매번 쓰면 쓰기 비용이 그만큼 든다
 *
 * 이 트리거가 생기기 전 사람은 문서를 다시 쓰기 전까지 프로필이 없다.
 * `scripts/backfill_public_profiles.mjs`로 한 번 채운다.
 */

import * as admin from "firebase-admin";
import {onDocumentWritten} from "firebase-functions/v2/firestore";

/** 공개 프로필. 앱의 `AppUser`가 읽는 칸 이름과 같다. */
export type PublicProfile = {
  displayName: string | null;
  photoUrl: string | null;
};

/** 트리거가 할 일. */
export type ProfileMirrorAction =
  | {kind: "skip"}
  | {kind: "delete"}
  | {kind: "set"; profile: PublicProfile};

/** 프로필을 쓰고 지울 수 있는 것. 테스트에서 가짜를 끼운다. */
export type ProfileStore = {
  collection(name: string): {
    doc(id: string): {
      set(data: Record<string, unknown>): Promise<unknown>;
      delete(): Promise<unknown>;
    };
  };
};

/** 공개 프로필 컬렉션 이름. 앱(`author_profile.dart` 등)과 같아야 한다. */
export const PROFILES_COLLECTION = "profiles";

/**
 * 글자면 앞뒤 빈칸을 떼고, 비었거나 글자가 아니면 null.
 *
 * @param {unknown} value 사람 문서의 칸 값
 * @return {string | null} 다듬은 글자
 */
function cleanString(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return trimmed.length === 0 ? null : trimmed;
}

/**
 * 사람 문서에서 남에게 보여도 되는 칸만 고른다.
 *
 * 이메일·토큰·재화는 **고르지 않는다.** 칸을 더하려면 여기와 앱의 읽는
 * 쪽을 같이 고친다.
 *
 * @param {unknown} data `users/{uid}` 문서 내용. 없거나 이상할 수 있다.
 * @return {PublicProfile} 이름과 사진
 */
export function publicProfileOf(data: unknown): PublicProfile {
  if (data === null || typeof data !== "object") {
    return {displayName: null, photoUrl: null};
  }
  const record = data as Record<string, unknown>;
  return {
    displayName: cleanString(record.displayName),
    photoUrl: cleanString(record.photoUrl),
  };
}

/**
 * 사람 문서가 바뀐 모양을 보고 프로필에 무엇을 할지 정한다.
 *
 * - 지워졌으면 지운다
 * - 새로 생겼으면 쓴다(이름이 아직 없어도 쓴다 - 프로필이 있다는 것이
 *   '계정이 있다'는 뜻이라 앱이 차단할 사람을 찾을 때 이걸 본다)
 * - 이름·사진이 그대로면 건너뛴다
 *
 * @param {unknown} before 바뀌기 전 문서 내용. 새로 생겼으면 undefined.
 * @param {unknown} after 바뀐 뒤 문서 내용. 지워졌으면 undefined.
 * @return {ProfileMirrorAction} 할 일
 */
export function profileMirrorAction(
  before: unknown | undefined,
  after: unknown | undefined
): ProfileMirrorAction {
  if (after === undefined || after === null) return {kind: "delete"};
  const next = publicProfileOf(after);
  if (before === undefined || before === null) {
    return {kind: "set", profile: next};
  }
  const prev = publicProfileOf(before);
  if (
    prev.displayName === next.displayName &&
    prev.photoUrl === next.photoUrl
  ) {
    return {kind: "skip"};
  }
  return {kind: "set", profile: next};
}

/**
 * 정한 일을 `profiles/{uid}`에 한다.
 *
 * 쓸 때는 **merge 없이 통째로** 쓴다. 칸을 줄이거나 옛 칸이 남아 있어도
 * 공개 프로필에는 위 두 칸과 시각만 남는다.
 *
 * @param {ProfileStore} db Firestore
 * @param {string} uid 사람 id
 * @param {unknown} before 바뀌기 전 문서 내용
 * @param {unknown} after 바뀐 뒤 문서 내용
 * @return {Promise<ProfileMirrorAction>} 한 일
 */
export async function applyProfileMirror(
  db: ProfileStore,
  uid: string,
  before: unknown | undefined,
  after: unknown | undefined
): Promise<ProfileMirrorAction> {
  const action = profileMirrorAction(before, after);
  const ref = db.collection(PROFILES_COLLECTION).doc(uid);
  if (action.kind === "delete") {
    await ref.delete();
  } else if (action.kind === "set") {
    await ref.set({
      displayName: action.profile.displayName,
      photoUrl: action.profile.photoUrl,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  }
  return action;
}

export const mirrorPublicProfile = onDocumentWritten(
  "users/{uid}",
  async (event) => {
    const before = event.data?.before;
    const after = event.data?.after;
    const uid = event.params.uid;
    // Firestore는 여기서 연다. 모듈 맨 위에서 열면 테스트가 이 파일을
    // 불러오기만 해도 initializeApp이 없다고 터진다.
    const action = await applyProfileMirror(
      admin.firestore(),
      uid,
      before?.exists ? before.data() : undefined,
      after?.exists ? after.data() : undefined
    );
    if (action.kind !== "skip") {
      console.log(`[프로필] ${uid}: ${action.kind}`);
    }
  }
);
