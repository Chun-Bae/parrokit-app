// 한 사람 몫의 R2 객체가 어디에 있는지 — **한 군데에만** 적어 둔다.
//
// 탈퇴할 때 지우는 쪽(accountDelete)과 뒤늦게 고아를 치우는 쪽(r2Orphans)이
// 여기서 읽는다. 두 벌이 되면 한쪽만 고쳐 조용히 어긋난다.
//
// **목록이 둘이다(A2).** 탈퇴는 글·댓글을 먼저 지우므로 그 사람 몫 전부를
// 지운다(accountObjectPrefixes). 고아 청소는 글이 남아 있을 수 있는 사람도
// 만나므로 좁은 목록(userObjectPrefixes)만 쓴다. 아래 각 함수에 까닭이 있다.
//
// 이 파일은 프로젝트 안 다른 모듈을 가져오지 않는다. 순수 함수뿐이다.

/**
 * 탈퇴할 때 지우는 R2 접두사 - 그 사람 몫 **전부**다(A2).
 *
 * R2 공개 주소는 영구적이라(pub-….r2.dev) 문서를 지워도 주소를 아는 사람은
 * 영상·음성·사진을 계속 받을 수 있다. 탈퇴 창은 "모든 데이터가 지워진다"고
 * 말하고, 애플 5.1.1(v)도 계정 삭제가 데이터를 실제로 지울 것을 요구한다.
 *
 * 전에는 공개 글 사진(`users/{uid}/posts/`)과 프로필 사진
 * (`users/{uid}/profile_*`)을 뺐다. 남아 있는 글·댓글이 그 주소를 박아
 * 두고 있어(`authorAvatarUrl`, 글 본문 사진) 지우면 남의 화면에서 사진이
 * 깨졌기 때문이다. 이제 deleteAccount가 **그 글과 댓글을 먼저 지운다**
 * (accountContent.ts). 사진을 가리킬 것이 남지 않으므로 `users/{uid}/`를
 * 통째로 지운다. 옛 앱이 쓰던, 여기 적히지 않은 폴더도 함께 사라진다.
 *
 * uid가 비었거나 `/`가 들어 있으면 빈 목록이다. `users/a/clips`라는 uid는
 * 접두사가 `users/a/clips/`가 되어 **다른 사람(a)의 파일**을 집는다.
 *
 * @param {string} uid 그 사람
 * @return {string[]} 접두사 목록
 */
export function accountObjectPrefixes(uid: string): string[] {
  if (!uid || uid.includes("/")) return [];
  return [`users/${uid}/`, `caption-inputs/${uid}/`];
}

/**
 * 고아 청소가 **늘** 지워도 되는 접두사(6차 반복 67·68). 탈퇴 목록의 일부다.
 *
 * 공개 글 사진(`users/{uid}/posts/`)과 프로필 사진(`users/{uid}/profile_*`)은
 * **여기 없다.** 고아 청소는 1.0.5로 탈퇴한 사람도 만난다. 그 판은 글을 지우지
 * 않았으므로 그 사람의 글이 아직 남아 사진 주소를 박아 두고 있다. 여기에
 * 넣으면 남의 화면에서 사진이 깨진다.
 *
 * 새 deleteAccount로 탈퇴하다 파일을 못 지운 사람은 글이 이미 없다. 그
 * 사람만 [sweepTargets]의 `wide`로 넘겨 탈퇴 목록 전부를 쓴다.
 *
 * @param {string} uid 그 사람
 * @return {string[]} 접두사 목록
 */
export function userObjectPrefixes(uid: string): string[] {
  return [
    `users/${uid}/clips/`,
    `users/${uid}/content-studio/`,
    `caption-inputs/${uid}/`,
  ];
}

/**
 * 객체 키에서 사람을 읽는다. 우리 모양이 아니면 null.
 *
 * @param {string} key 객체 키
 * @return {string | null} uid
 */
export function uidOfKey(key: string): string | null {
  const parts = key.split("/");
  if (parts.length < 3) return null;
  if (parts[0] !== "users" && parts[0] !== "caption-inputs") return null;
  return parts[1] || null;
}

/**
 * 치울 수 있는 객체를 사람별로 묶는다(6차 반복 68).
 *
 * 보통은 [userObjectPrefixes] 아래 있는 것만 담는다. 글 사진·프로필 사진은
 * 담기지 않으므로, 이걸 쓰는 쪽은 그것들을 지울 수 없다.
 *
 * `wide`에 든 사람만 [accountObjectPrefixes] 전부를 담는다. 글·댓글을 이미
 * 지운 사람(새 deleteAccount가 `r2_orphans/{uid}.contentDeleted`로 표시한
 * 사람)만 넣어야 한다. **그 사람이 정말 떠났는지는 여기서 보지 않는다** -
 * 부르는 쪽(r2Orphans.ts의 accountGone)이 본다.
 *
 * @param {string[]} keys 버킷에서 나열한 키
 * @param {ReadonlySet<string>} wide 넓게 치워도 되는 사람
 * @return {Map<string, string[]>} uid별 지울 수 있는 키
 */
export function sweepTargets(
  keys: string[],
  wide: ReadonlySet<string> = new Set()
): Map<string, string[]> {
  const out = new Map<string, string[]>();
  for (const key of keys) {
    const uid = uidOfKey(key);
    if (!uid) continue;
    const prefixes = wide.has(uid) ?
      accountObjectPrefixes(uid) :
      userObjectPrefixes(uid);
    if (!prefixes.some((prefix) => key.startsWith(prefix))) continue;
    const list = out.get(uid) ?? [];
    list.push(key);
    out.set(uid, list);
  }
  return out;
}
