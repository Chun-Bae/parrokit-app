/**
 * 탈퇴할 때 `users/{uid}` **밖에** 흩어진 그 사람의 것을 지운다(A2).
 *
 * 전에는 `users/{uid}`와 그 아래만 지웠다. 그런데 사람이 남기는 것은 그
 * 밖에도 있다 - 공개 글, 남의 글에 단 댓글, 투표 기록, 신고, 문장, 단어,
 * 영상 만들기 기록, 하루 사용량. 탈퇴 창은 "모든 데이터가 지워진다"고
 * 말하는데 이것들이 그대로 남았다. 애플 5.1.1(v)도 계정 삭제가 데이터를
 * 실제로 지울 것을 요구한다.
 *
 * **모든 단계가 멱등이다.** 중간에 끊기면 앱이 다시 부르고, 이미 지운 것은
 * 쿼리에 걸리지 않으므로 남은 것만 지운다.
 *
 * **`users/{uid}`를 지우기 전에 불러야 한다.** 투표한 글 목록
 * (`users/{uid}/voted_posts`)이 거기 있다. 먼저 지우면 어느 글의
 * `voters/{uid}`를 지워야 하는지 알 길이 없다.
 *
 * 쿼리는 전부 쪽(page)으로 읽는다. 문장·단어가 수천 개인 사람도 한꺼번에
 * 읽지 않고, 한 쪽은 배치 하나(500 이하)로 지운다.
 */

import * as admin from "firebase-admin";

type Firestore = admin.firestore.Firestore;
type Query = admin.firestore.Query;
type Snapshot = admin.firestore.QueryDocumentSnapshot;
type BulkWriter = admin.firestore.BulkWriter;

/** 한 번에 읽는 문서 수. 한 쪽을 배치 하나(최대 500)로 지우므로 그 밑으로 둔다. */
export const PAGE_SIZE = 300;

/** 글을 동시에 몇 개씩 지우나. 글마다 그 아래(댓글·투표자)를 훑는다. */
const POST_CONCURRENCY = 5;

/** 댓글을 글 몇 개씩 동시에 치우나. 댓글마다 트랜잭션이다. */
const COMMENT_CONCURRENCY = 10;

/**
 * 답글이 남의 것인지 볼 때 읽는 수. 이만큼이 전부 내 답글이면 남의 것이
 * 있다고 친다(지우는 대신 비운다 - 어느 쪽이든 내 글은 남지 않는다).
 */
const REPLY_PROBE = 20;

/**
 * 지운 댓글 자리에 넣는 글. 앱의 `deletedCommentContent`
 * (lib/data/models/comment.dart)와 **같아야 한다** - 앱이 지운 댓글과
 * 탈퇴로 비운 댓글이 다르게 보이면 안 된다. 같은지는 테스트가 본다.
 */
export const DELETED_COMMENT_CONTENT = "이 댓글은 삭제된 댓글입니다.";

/** 지운 댓글의 status. 앱의 `deletedCommentStatus`와 같다. */
export const DELETED_COMMENT_STATUS = "deleted";

/** 글의 갈래. 댓글 색인이 없을 때 갈래마다 따로 찾는다(아래 참고). */
const POST_TYPES = ["board", "question", "vote"];

/**
 * 그 사람 이름으로 남은 문서를 통째로 지우는 컬렉션과 주인 칸.
 *
 * - reports: **내가 한** 신고. 남이 나를 신고한 기록은 신고한 사람의
 *   것이라 둔다
 * - sentences: 내 문장. 둘러보기에 공개한 것도 같은 문서라 함께 사라진다.
 *   남이 가져간 사본은 ownerId가 그 사람이라 걸리지 않는다 - 그 사람의
 *   학습 기록이다
 * - words: 내 단어
 * - content-studio-videos: 영상 만들기 기록. 내가 쓴 프롬프트가 들어 있다
 * - chatbot-usage, sentence-assist-usage: 하루 사용량. 문서 id에 uid가 있다
 */
export const OWNED_COLLECTIONS: ReadonlyArray<{
  collection: string;
  field: string;
}> = [
  {collection: "reports", field: "reporterId"},
  {collection: "sentences", field: "ownerId"},
  {collection: "words", field: "ownerId"},
  {collection: "content-studio-videos", field: "uid"},
  {collection: "chatbot-usage", field: "uid"},
  {collection: "sentence-assist-usage", field: "uid"},
];

/** 지운 결과. 로그에 남긴다. */
export type ContentDeleteResult = {
  posts: number;
  commentsDeleted: number;
  commentsBlanked: number;
  votes: number;
  owned: Record<string, number>;
};

/**
 * 쿼리에 걸리는 문서를 한 쪽씩 넘긴다.
 *
 * 커서로 넘어간다. 넘긴 문서를 지우거나 고쳐도 같은 문서를 다시 받지
 * 않으므로, 어떤 이유로 못 지운 것이 남아도 같은 쪽을 돌고 돌지 않는다.
 *
 * @param {Query} query 쿼리
 * @param {number} pageSize 한 쪽 크기
 * @param {Function} visit 한 쪽을 받아 처리한다
 * @return {Promise<void>} 다 넘기면 끝난다
 */
async function forEachPage(
  query: Query,
  pageSize: number,
  visit: (docs: Snapshot[]) => Promise<void>
): Promise<void> {
  let last: Snapshot | undefined;
  for (;;) {
    const page = await (last ? query.startAfter(last) : query)
      .limit(pageSize)
      .get();
    if (page.empty) return;
    await visit(page.docs);
    if (page.size < pageSize) return;
    last = page.docs[page.docs.length - 1];
  }
}

/**
 * 몇 개씩 묶어 동시에 돌린다. 한꺼번에 보내면 트랜잭션이 서로 부딪힌다.
 *
 * @param {T[]} items 할 것
 * @param {number} size 한 묶음 크기
 * @param {Function} run 하나를 처리한다
 * @return {Promise<R[]>} 결과
 */
async function inChunks<T, R>(
  items: T[],
  size: number,
  run: (item: T) => Promise<R>
): Promise<R[]> {
  const out: R[] = [];
  for (let i = 0; i < items.length; i += size) {
    out.push(...(await Promise.all(items.slice(i, i + size).map(run))));
  }
  return out;
}

/**
 * 쿼리에 걸리는 문서를 전부 지운다. 한 쪽을 배치 하나로 지운다.
 *
 * @param {Firestore} db Firestore
 * @param {Query} query 쿼리
 * @param {number} pageSize 한 쪽 크기
 * @return {Promise<number>} 지운 수
 */
async function deleteMatching(
  db: Firestore,
  query: Query,
  pageSize: number
): Promise<number> {
  let count = 0;
  await forEachPage(query, pageSize, async (docs) => {
    const batch = db.batch();
    for (const doc of docs) batch.delete(doc.ref);
    await batch.commit();
    count += docs.length;
  });
  return count;
}

/**
 * 내가 쓴 글과 그 아래(댓글·투표자)를 지운다.
 *
 * 남이 단 댓글도 함께 사라진다. 글이 없으면 그 댓글은 달린 곳이 없다.
 * 글 문서만 지우면 하위 컬렉션이 주인 없이 남으므로 recursiveDelete를 쓴다.
 *
 * @param {Firestore} db Firestore
 * @param {string} uid 탈퇴하는 사람
 * @param {number} pageSize 한 쪽 크기
 * @param {BulkWriter} writer 지우는 데 쓸 BulkWriter
 * @return {Promise<number>} 지운 글 수
 */
async function deletePosts(
  db: Firestore,
  uid: string,
  pageSize: number,
  writer: BulkWriter
): Promise<number> {
  let count = 0;
  const query = db.collection("posts").where("authorId", "==", uid);
  await forEachPage(query, pageSize, async (docs) => {
    await inChunks(docs, POST_CONCURRENCY, (doc) =>
      db.recursiveDelete(doc.ref, writer)
    );
    count += docs.length;
  });
  return count;
}

/**
 * 비운 댓글. 내 이름·사진·글을 모두 뺀다.
 *
 * 앱이 댓글을 지울 때(`deleteComment`)와 같은 모양이다 - 화면은 status만 보고
 * '삭제된 댓글'로 그린다. 거기에 더해 authorId를 비운다. 그러면 남는 것에
 * 나를 가리키는 것이 없고, 다시 불러도 이 댓글은 쿼리에 걸리지 않는다.
 *
 * @return {Object} 덮어쓸 칸
 */
function blankedComment(): Record<string, unknown> {
  return {
    status: DELETED_COMMENT_STATUS,
    content: DELETED_COMMENT_CONTENT,
    authorId: "",
    authorNickname: "",
    authorAvatarUrl: null,
    updatedAt: new Date().toISOString(),
  };
}

/**
 * 남의 글에 단 댓글 하나를 치운다.
 *
 * **대개는 지운다.** 그리고 글의 commentCount를 하나 내린다 - 안 내리면
 * 목록의 '댓글 N'과 글 안에 보이는 댓글 수가 어긋난다.
 *
 * **비우기만 하는 때가 둘 있다.**
 * - 남이 답글을 단 댓글: 앱은 제 댓글이 없는 답글을 버린다
 *   (`comment_threads.dart`). 지우면 **남의 답글까지 화면에서 사라진다**
 * - 채택된 답변: 질문은 '채택 완료'로 남는데 답이 통째로 없어진다
 *
 * 비운 댓글은 앱이 지운 댓글과 같아 보인다. 수는 그대로 둔다(앱도 지울 때
 * 수를 내리지 않는다).
 *
 * 트랜잭션 안에서 다시 읽는다. 탈퇴를 두 번 겹쳐 불러도(앱이 60초에 접고
 * 다시 누른 경우) 수를 두 번 내리지 않는다.
 *
 * @param {Firestore} db Firestore
 * @param {string} uid 탈퇴하는 사람
 * @param {Snapshot} doc 댓글
 * @return {Promise<string>} "deleted" | "blanked" | "skipped"
 */
async function removeComment(
  db: Firestore,
  uid: string,
  doc: Snapshot
): Promise<"deleted" | "blanked" | "skipped"> {
  const parent = doc.ref.parent.parent;
  const postRef = parent && parent.parent.id === "posts" ? parent : null;
  return db.runTransaction(async (tx) => {
    const fresh = await tx.get(doc.ref);
    if (!fresh.exists || fresh.get("authorId") !== uid) return "skipped";

    const parentId = fresh.get("parentId");
    let othersReplied = false;
    if (typeof parentId !== "string" || parentId.length === 0) {
      const replies = await tx.get(
        doc.ref.parent.where("parentId", "==", doc.id).limit(REPLY_PROBE)
      );
      othersReplied =
        replies.size >= REPLY_PROBE ||
        replies.docs.some((reply) => reply.get("authorId") !== uid);
    }
    const post = postRef ? await tx.get(postRef) : null;

    if (othersReplied || fresh.get("isAccepted") === true) {
      tx.update(doc.ref, blankedComment());
      return "blanked";
    }
    tx.delete(doc.ref);
    const count = post?.exists ? post.get("commentCount") : undefined;
    if (postRef && typeof count === "number" && count > 0) {
      tx.update(postRef, {commentCount: count - 1});
    }
    return "deleted";
  });
}

/**
 * 내가 단 댓글을 찾는 쿼리.
 *
 * 기본은 `authorId` 하나로 모든 `comments`를 찾는다. 이 쿼리는 컬렉션
 * 그룹 단일 필드 색인(`firestore.indexes.json`의 comments.authorId)이
 * 있어야 돈다.
 *
 * `byType`은 그 색인이 아직 없을 때 쓴다. 활동 목록이 쓰는 복합 색인
 * (authorId, postType, createdAt)을 빌려 갈래마다 찾는다. 2026-06-01 전에
 * 쓴 댓글은 postType이 없어 걸리지 않지만, 앱은 2026-07-13에 나왔으므로
 * 실제 사용자의 댓글은 모두 걸린다.
 *
 * @param {Firestore} db Firestore
 * @param {string} uid 탈퇴하는 사람
 * @param {boolean} byType 갈래별 복합 색인으로 찾을지
 * @return {Query[]} 쿼리들
 */
function commentQueries(db: Firestore, uid: string, byType: boolean): Query[] {
  const mine = db.collectionGroup("comments").where("authorId", "==", uid);
  if (!byType) return [mine];
  return POST_TYPES.map((type) =>
    mine.where("postType", "==", type).orderBy("createdAt", "desc")
  );
}

/**
 * 색인이 없어 쿼리가 거절됐는가(FAILED_PRECONDITION, "requires an index").
 *
 * @param {unknown} error 잡은 오류
 * @return {boolean} 색인이 없어서면 true
 */
export function isMissingIndex(error: unknown): boolean {
  const {code, message} = (error ?? {}) as {code?: unknown; message?: unknown};
  return code === 9 && typeof message === "string" && /index/i.test(message);
}

/**
 * 내가 단 댓글을 전부 치운다. 내 글에 달린 것은 글과 함께 이미 사라졌다.
 *
 * @param {Firestore} db Firestore
 * @param {string} uid 탈퇴하는 사람
 * @param {number} pageSize 한 쪽 크기
 * @param {boolean} byType 갈래별 복합 색인으로 찾을지(위 commentQueries)
 * @return {Promise<Object>} {deleted, blanked}
 */
export async function removeUserComments(
  db: Firestore,
  uid: string,
  pageSize = PAGE_SIZE,
  byType = false
): Promise<{deleted: number; blanked: number}> {
  let deleted = 0;
  let blanked = 0;
  for (const query of commentQueries(db, uid, byType)) {
    await forEachPage(query, pageSize, async (docs) => {
      // 같은 글의 댓글은 하나씩 한다. 트랜잭션마다 그 글의 commentCount를
      // 읽고 쓰므로, 한꺼번에 보내면 서로 부딪혀 물러나기를 되풀이한다
      // (에뮬레이터에서 셋이 3.5초). 다른 글끼리는 동시에 한다.
      const byPost = new Map<string, Snapshot[]>();
      for (const doc of docs) {
        const key = doc.ref.parent.path;
        byPost.set(key, [...(byPost.get(key) ?? []), doc]);
      }
      const groups = [...byPost.values()];
      await inChunks(groups, COMMENT_CONCURRENCY, async (group) => {
        for (const doc of group) {
          const result = await removeComment(db, uid, doc);
          if (result === "deleted") deleted++;
          if (result === "blanked") blanked++;
        }
      });
    });
  }
  return {deleted, blanked};
}

/**
 * 남의 글에 한 투표 기록(`posts/{postId}/voters/{uid}`)을 지운다.
 *
 * 어느 글인지는 `users/{uid}/voted_posts`가 안다. 앱은 투표할 때 둘을 한
 * 트랜잭션으로 쓴다(`community_repository_vote.dart`, 2026-06-02부터 - 앱이
 * 나오기 전이다). 글이 이미 지워졌어도 voters 문서는 남아 있을 수 있어
 * 글이 있는지 보지 않고 지운다. 없는 문서를 지워도 오류가 아니다.
 *
 * 항목별 표 수(voteOptions[].count)는 **내리지 않는다.** 누가 골랐는지는
 * voters 문서에만 있고, 남는 수는 누구의 것인지 알 수 없는 합계다. 내리면
 * 이미 끝난 투표의 결과가 남의 화면에서 바뀐다. 추천 수(likeCount)를
 * 그대로 두는 것과 같다.
 *
 * @param {Firestore} db Firestore
 * @param {string} uid 탈퇴하는 사람
 * @param {number} pageSize 한 쪽 크기
 * @return {Promise<number>} 지운 수(없던 것 포함)
 */
async function deleteVotes(
  db: Firestore,
  uid: string,
  pageSize: number
): Promise<number> {
  let count = 0;
  const voted = db.collection("users").doc(uid).collection("voted_posts");
  await forEachPage(voted, pageSize, async (docs) => {
    const batch = db.batch();
    for (const doc of docs) {
      batch.delete(
        db.collection("posts").doc(doc.id).collection("voters").doc(uid)
      );
    }
    await batch.commit();
    count += docs.length;
  });
  return count;
}

/**
 * `users/{uid}` 밖에 있는 그 사람의 것을 지운다. 순서도 뜻이 있다.
 *
 * 1. 내 글(과 그 아래) - 먼저 지워야 2번이 내 글에 달린 내 댓글을 헛되이
 *    하나씩 치우지 않는다
 * 2. 남의 글에 단 댓글
 * 3. 남의 글에 한 투표 - `users/{uid}/voted_posts`를 읽으므로 그 문서를
 *    지우기 전에
 * 4. 그 밖에 주인 칸으로 찾는 것들(OWNED_COLLECTIONS)
 *
 * 하나라도 실패하면 던진다. 그러면 deleteAccount가 Auth 계정을 지우기 전에
 * 멈추고, 앱이 다시 부르면 남은 것부터 이어서 지운다.
 *
 * @param {Firestore} db Firestore
 * @param {string} uid 탈퇴하는 사람
 * @param {Object} options pageSize(테스트용), writer(글 지우기에 쓸 BulkWriter)
 * @return {Promise<ContentDeleteResult>} 지운 수
 */
export async function deleteUserContent(
  db: Firestore,
  uid: string,
  options: {pageSize?: number; writer?: BulkWriter} = {}
): Promise<ContentDeleteResult> {
  const pageSize = options.pageSize ?? PAGE_SIZE;
  const writer = options.writer ?? db.bulkWriter();

  const posts = await deletePosts(db, uid, pageSize, writer);

  let comments: {deleted: number; blanked: number};
  try {
    comments = await removeUserComments(db, uid, pageSize);
  } catch (error) {
    // 색인을 배포하기 전에 함수가 먼저 나가도 탈퇴가 막히지 않게 한다.
    if (!isMissingIndex(error)) throw error;
    console.warn(
      "[account-delete] comments.authorId 색인이 없다 - 갈래별로 찾는다",
      error
    );
    comments = await removeUserComments(db, uid, pageSize, true);
  }

  const votes = await deleteVotes(db, uid, pageSize);

  const owned: Record<string, number> = {};
  for (const {collection, field} of OWNED_COLLECTIONS) {
    owned[collection] = await deleteMatching(
      db,
      db.collection(collection).where(field, "==", uid),
      pageSize
    );
  }

  return {
    posts,
    commentsDeleted: comments.deleted,
    commentsBlanked: comments.blanked,
    votes,
    owned,
  };
}
