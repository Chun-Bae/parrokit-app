// firestore.rules 테스트.
//
// `npm test`로 돌린다. firebase 에뮬레이터가 먼저 떠 있어야 한다
// (package.json의 test 스크립트가 emulators:exec로 띄운다).
//
// 여기서 확인하는 것은 두 가지다.
// 1. 앱이 실제로 하는 쓰기는 통과한다. 규칙을 좁히다 앱을 막으면 안 된다.
// 2. 남의 것을 건드리는 쓰기는 막힌다.
import test from "node:test";
import assert from "node:assert/strict";
import {
  assertFails,
  assertSucceeds,
} from "@firebase/rules-unit-testing";
import {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  increment,
  runTransaction,
  writeBatch,
  addDoc,
  collection,
  serverTimestamp,
  getDocs,
  query,
  where,
  documentId,
  limit,
} from "firebase/firestore";
import { makeTestEnv, seed, post, comment } from "./helpers.mjs";

const testEnv = await makeTestEnv();

test.afterEach(async () => {
  await testEnv.clearFirestore();
});

test.after(async () => {
  await testEnv.cleanup();
});

const alice = () => testEnv.authenticatedContext("alice").firestore();
const bob = () => testEnv.authenticatedContext("bob").firestore();
const stranger = () => testEnv.unauthenticatedContext().firestore();

// ---------------------------------------------------------------- posts

test("글은 작성자 본인만 만들 수 있다", async () => {
  await assertSucceeds(
    setDoc(doc(alice(), "posts/post1"), post({ authorId: "alice" }))
  );
  await assertFails(
    setDoc(doc(bob(), "posts/post2"), post({ id: "post2", authorId: "alice" }))
  );
});

test("로그인하지 않으면 글을 읽거나 쓸 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(getDoc(doc(stranger(), "posts/post1")));
  await assertFails(setDoc(doc(stranger(), "posts/post9"), post({ id: "post9" })));
});

test("남의 글을 지울 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(deleteDoc(doc(bob(), "posts/post1")));
  await assertSucceeds(deleteDoc(doc(alice(), "posts/post1")));
});

test("남의 글 내용을 고칠 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(
    updateDoc(doc(bob(), "posts/post1"), { title: "바꿔치기" })
  );
  await assertSucceeds(
    updateDoc(doc(alice(), "posts/post1"), { title: "내가 고친다" })
  );
});

test("조회수·추천수·스크랩수는 남이 한 칸씩 움직일 수 있다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertSucceeds(
    updateDoc(doc(bob(), "posts/post1"), { viewCount: increment(1) })
  );
  await assertSucceeds(
    updateDoc(doc(bob(), "posts/post1"), { likeCount: increment(1) })
  );
  await assertSucceeds(
    updateDoc(doc(bob(), "posts/post1"), { likeCount: increment(-1) })
  );
  await assertSucceeds(
    updateDoc(doc(bob(), "posts/post1"), { scrapCount: increment(1) })
  );
});

test("수를 한 번에 여러 칸 올릴 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(
    updateDoc(doc(bob(), "posts/post1"), { likeCount: increment(500) })
  );
  await assertFails(
    updateDoc(doc(bob(), "posts/post1"), { viewCount: increment(-1) })
  );
});

test("수를 올리는 척하며 다른 필드를 같이 바꿀 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(
    updateDoc(doc(bob(), "posts/post1"), {
      likeCount: increment(1),
      title: "슬쩍",
    })
  );
});

// ---------------------------------------------------------- 추천 트랜잭션

test("추천은 내 likes 문서와 글의 수를 같이 바꾼다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  const db = bob();
  await assertSucceeds(
    runTransaction(db, async (tx) => {
      tx.set(doc(db, "users/bob/likes/post1"), { createdAt: new Date() });
      tx.update(doc(db, "posts/post1"), { likeCount: increment(1) });
    })
  );
});

test("남의 추천 기록은 읽거나 지울 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/alice/likes/post1"), { createdAt: new Date() })
  );
  await assertFails(getDoc(doc(bob(), "users/alice/likes/post1")));
  await assertFails(deleteDoc(doc(bob(), "users/alice/likes/post1")));
  await assertFails(getDoc(doc(stranger(), "users/alice/likes/post1")));
  await assertSucceeds(getDoc(doc(alice(), "users/alice/likes/post1")));
});

// ------------------------------------------------------------------ 댓글

test("댓글을 달면 글의 댓글 수가 같이 오른다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  const db = bob();
  const batch = writeBatch(db);
  batch.set(doc(db, "posts/post1/comments/comment1"), comment({ authorId: "bob" }));
  batch.update(doc(db, "posts/post1"), { commentCount: increment(1) });
  await assertSucceeds(batch.commit());
});

test("남의 이름으로 댓글을 달 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(
    setDoc(
      doc(bob(), "posts/post1/comments/comment1"),
      comment({ authorId: "alice" })
    )
  );
});

test("댓글은 작성자만 삭제 표시할 수 있고, 통째로 지울 수는 없다", async () => {
  await seed(testEnv, async (db) => {
    await setDoc(doc(db, "posts/post1"), post());
    await setDoc(doc(db, "posts/post1/comments/comment1"), comment({ authorId: "bob" }));
  });
  const deleted = {
    status: "deleted",
    content: "이 댓글은 삭제된 댓글입니다.",
    updatedAt: new Date().toISOString(),
  };
  await assertFails(updateDoc(doc(alice(), "posts/post1/comments/comment1"), deleted));
  await assertSucceeds(updateDoc(doc(bob(), "posts/post1/comments/comment1"), deleted));
  await assertFails(deleteDoc(doc(bob(), "posts/post1/comments/comment1")));
});

test("답변 채택은 질문을 쓴 사람만 할 수 있다", async () => {
  await seed(testEnv, async (db) => {
    await setDoc(doc(db, "posts/post1"), post({ postType: "question", authorId: "alice" }));
    await setDoc(doc(db, "posts/post1/comments/comment1"), comment({ authorId: "bob" }));
  });
  const accept = { isAccepted: true, updatedAt: new Date().toISOString() };
  // 답변을 쓴 사람이 스스로 채택할 수는 없다.
  await assertFails(updateDoc(doc(bob(), "posts/post1/comments/comment1"), accept));
  await assertSucceeds(updateDoc(doc(alice(), "posts/post1/comments/comment1"), accept));
});

test("댓글 좋아요 수는 남이 한 칸씩 움직일 수 있다", async () => {
  await seed(testEnv, async (db) => {
    await setDoc(doc(db, "posts/post1"), post());
    await setDoc(doc(db, "posts/post1/comments/comment1"), comment({ authorId: "bob" }));
  });
  await assertSucceeds(
    updateDoc(doc(alice(), "posts/post1/comments/comment1"), {
      likeCount: increment(1),
    })
  );
  await assertFails(
    updateDoc(doc(alice(), "posts/post1/comments/comment1"), {
      likeCount: increment(99),
    })
  );
});

// ------------------------------------------------------------------ 투표

test("투표는 내 voters 문서를 새로 만들 때만 집계를 바꿀 수 있다", async () => {
  await seed(testEnv, (db) =>
    setDoc(
      doc(db, "posts/post1"),
      post({
        postType: "vote",
        voteOptions: [
          { text: "가", count: 0 },
          { text: "나", count: 0 },
        ],
      })
    )
  );

  const db = bob();
  await assertSucceeds(
    runTransaction(db, async (tx) => {
      tx.update(doc(db, "posts/post1"), {
        voteOptions: [
          { text: "가", count: 1 },
          { text: "나", count: 0 },
        ],
      });
      tx.set(doc(db, "posts/post1/voters/bob"), {
        userId: "bob",
        selectedOption: 0,
        votedAt: new Date(),
      });
      tx.set(doc(db, "users/bob/voted_posts/post1"), {
        postId: "post1",
        selectedOption: 0,
        votedAt: new Date(),
      });
    })
  );
});

test("voters 문서 없이 집계만 바꿀 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(
      doc(db, "posts/post1"),
      post({
        postType: "vote",
        voteOptions: [{ text: "가", count: 0 }],
      })
    )
  );
  await assertFails(
    updateDoc(doc(bob(), "posts/post1"), {
      voteOptions: [{ text: "가", count: 9999 }],
    })
  );
});

test("두 번 투표할 수 없다", async () => {
  await seed(testEnv, async (db) => {
    await setDoc(
      doc(db, "posts/post1"),
      post({ postType: "vote", voteOptions: [{ text: "가", count: 1 }] })
    );
    await setDoc(doc(db, "posts/post1/voters/bob"), {
      userId: "bob",
      selectedOption: 0,
      votedAt: new Date(),
    });
  });

  const db = bob();
  await assertFails(
    runTransaction(db, async (tx) => {
      tx.update(doc(db, "posts/post1"), {
        voteOptions: [{ text: "가", count: 2 }],
      });
      tx.set(doc(db, "posts/post1/voters/bob"), {
        userId: "bob",
        selectedOption: 0,
        votedAt: new Date(),
      });
    })
  );
});

test("남의 이름으로 투표 기록을 만들 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "posts/post1"), post()));
  await assertFails(
    setDoc(doc(bob(), "posts/post1/voters/alice"), {
      userId: "alice",
      selectedOption: 0,
      votedAt: new Date(),
    })
  );
});

// ---------------------------------------------------------------- 닉네임

test("닉네임 중복 확인은 로그인 전에도 할 수 있다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "nicknames/이미있음"), { uid: "alice", createdAt: new Date() })
  );
  // 이메일 회원가입 화면은 계정을 만들기 전에 이걸 읽는다.
  await assertSucceeds(getDoc(doc(stranger(), "nicknames/이미있음")));
});

test("남이 쓰는 닉네임을 가져갈 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "nicknames/앨리스"), { uid: "alice", createdAt: new Date() })
  );
  await assertFails(
    setDoc(doc(bob(), "nicknames/앨리스"), { uid: "bob", createdAt: new Date() })
  );
  await assertFails(deleteDoc(doc(bob(), "nicknames/앨리스")));
});

test("빈 닉네임을 내 것으로 선점할 수 있고, 내 것은 놓을 수 있다", async () => {
  await assertSucceeds(
    setDoc(doc(bob(), "nicknames/새이름"), { uid: "bob", createdAt: new Date() })
  );
  await assertSucceeds(deleteDoc(doc(bob(), "nicknames/새이름")));
});

// 구글·카카오가 준 이름은 선점된 적이 없다. 2.0.0까지의 앱은 이름을 바꿀 때 옛
// 이름을 확인 없이 지우므로, 여기서 거절하면 이름 바꾸기가 통째로 막힌다
// (2026-12-26). 새 앱은 읽어서 내 것인지 본 뒤에만 지운다.
test("선점된 적 없는 이름을 놓는 것은 막지 않는다(로그인한 사람만)", async () => {
  await assertSucceeds(getDoc(doc(bob(), "nicknames/구글이름")));
  await assertSucceeds(deleteDoc(doc(bob(), "nicknames/구글이름")));
  await assertFails(deleteDoc(doc(stranger(), "nicknames/구글이름")));
});

test("구글 이름으로 들어온 사람도 이름을 바꿀 수 있다(2.0.0 앱의 차례 그대로)", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob"), { email: "b@example.com", parrots: 0 })
  );
  const db = bob();
  await assertSucceeds(
    runTransaction(db, async (tx) => {
      await tx.get(doc(db, "nicknames/새이름"));
      tx.update(doc(db, "users/bob"), { displayName: "새이름" });
      tx.set(doc(db, "nicknames/새이름"), { uid: "bob" });
      tx.delete(doc(db, "nicknames/구글이름"));
    })
  );
});

test("남의 uid로 닉네임을 선점할 수 없다", async () => {
  await assertFails(
    setDoc(doc(bob(), "nicknames/사칭"), { uid: "alice", createdAt: new Date() })
  );
});

// ----------------------------------------------------------------- 크래커

test("남의 크래커를 깎을 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/alice"), { id: "alice", crackers: 1000, coins: 20 })
  );
  // 답변 채택은 남의 크래커를 올려 준다. 이건 통과해야 한다.
  await assertSucceeds(
    updateDoc(doc(bob(), "users/alice"), { crackers: increment(50) })
  );
  await assertFails(
    updateDoc(doc(bob(), "users/alice"), { crackers: increment(-900) })
  );
  await assertFails(updateDoc(doc(bob(), "users/alice"), { crackers: 0 }));
});

test("크래커를 올리는 척하며 남의 다른 필드를 바꿀 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/alice"), { id: "alice", crackers: 1000, coins: 20 })
  );
  await assertFails(
    updateDoc(doc(bob(), "users/alice"), {
      crackers: increment(1),
      coins: 99999,
    })
  );
});

// ---------------------------------------------------------------- devices

test("남의 디바이스 문서를 덮어쓸 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "devices/device1"), { userId: "alice", date: "2026-01-01" })
  );
  // 전에는 date가 다르면 통과하는 길이 있었다.
  await assertFails(
    setDoc(doc(bob(), "devices/device1"), { userId: "bob", date: "2026-01-02" })
  );
});

assert.ok(true);

// ---------------------------------------------------------------- words (5차 내 단어)

const word = (fields = {}) => ({
  ownerId: "alice",
  language: "영어",
  word: "figure out",
  meaning: "알아내다",
  example: "We'll figure it out together.",
  exampleTranslation: "같이 해결해 보자.",
  sourceSentenceId: "",
  topic: "내 단어",
  createdAt: new Date(),
  ...fields,
});

test("내 단어는 본인 것만 만들고 읽고 지울 수 있다", async () => {
  await assertSucceeds(setDoc(doc(alice(), "words/w1"), word()));
  await assertSucceeds(getDoc(doc(alice(), "words/w1")));
  await assertFails(getDoc(doc(bob(), "words/w1")));
  await assertFails(deleteDoc(doc(bob(), "words/w1")));
  await assertSucceeds(deleteDoc(doc(alice(), "words/w1")));
});

test("남의 이름으로 단어를 만들거나 로그인 없이 쓸 수 없다", async () => {
  await assertFails(setDoc(doc(bob(), "words/w2"), word({ ownerId: "alice" })));
  await assertFails(setDoc(doc(stranger(), "words/w3"), word()));
});

test("빈 단어나 너무 긴 단어는 저장할 수 없다", async () => {
  await assertFails(setDoc(doc(alice(), "words/w4"), word({ word: "" })));
  await assertFails(setDoc(doc(alice(), "words/w5"), word({ word: "a".repeat(81) })));
});

test("단어 주인을 다른 사람으로 바꿀 수 없다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "words/w6"), word()));
  await assertSucceeds(updateDoc(doc(alice(), "words/w6"), { meaning: "해결하다" }));
  await assertFails(updateDoc(doc(alice(), "words/w6"), { ownerId: "bob" }));
});

// ---------------------------------------------------------------- reports (5차 신고)
const report = (over = {}) => ({
  reporterId: "alice",
  targetType: "post",
  postId: "p1",
  targetAuthorId: "bob",
  reason: "spam",
  createdAt: serverTimestamp(),
  ...over,
});

test("로그인한 사람은 자기 이름으로 글·댓글을 신고할 수 있다", async () => {
  await assertSucceeds(addDoc(collection(alice(), "reports"), report()));
  await assertSucceeds(addDoc(collection(alice(), "reports"),
    report({ targetType: "comment", commentId: "c1", reason: "abuse" })));
});

test("남의 이름으로, 로그인 없이 신고할 수 없다", async () => {
  await assertFails(addDoc(collection(bob(), "reports"), report()));
  await assertFails(addDoc(collection(stranger(), "reports"), report()));
});

test("정해진 사유·종류·필드 밖의 신고는 막는다", async () => {
  await assertFails(addDoc(collection(alice(), "reports"), report({ reason: "boring" })));
  await assertFails(addDoc(collection(alice(), "reports"), report({ targetType: "user" })));
  await assertFails(addDoc(collection(alice(), "reports"), report({ extra: 1 })));
  await assertFails(addDoc(collection(alice(), "reports"), report({ postId: "" })));
  // 댓글 신고는 commentId가 있어야 하고, 글 신고에는 없어야 한다.
  await assertFails(addDoc(collection(alice(), "reports"), report({ targetType: "comment" })));
  await assertFails(addDoc(collection(alice(), "reports"), report({ commentId: "c1" })));
});

test("신고는 아무도 읽거나 고치거나 지울 수 없다", async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "reports/r1"), { reporterId: "alice", postId: "p1" });
  });
  await assertFails(getDoc(doc(alice(), "reports/r1")));
  await assertFails(updateDoc(doc(alice(), "reports/r1"), { reason: "other" }));
  await assertFails(deleteDoc(doc(alice(), "reports/r1")));
});

// ------------------------------------------------------------------ 구독

test("구독 단계는 앱이 쓸 수 없다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob"), {
      nickname: "밥",
      crackers: 0,
      subscription: { tier: "free", status: "expired" },
    })
  );

  // 서버만 쓰는 칸이다. 본인이어도 못 바꾼다.
  await assertFails(
    updateDoc(doc(bob(), "users/bob"), {
      subscription: { tier: "pro", status: "active" },
    })
  );
  await assertFails(
    updateDoc(doc(bob(), "users/bob"), { "subscription.tier": "pro" })
  );
  // 남의 것은 더더욱 못 바꾼다.
  await assertFails(
    updateDoc(doc(alice(), "users/bob"), {
      subscription: { tier: "pro", status: "active" },
    })
  );
});

test("구독으로 받은 패롯(subParrots)도 앱이 못 바꾼다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob"), {
      nickname: "밥",
      parrots: 1,
      subParrots: 0,
    })
  );

  // 쓸 때 먼저 깎이는 잔액이라, 앱이 올릴 수 있으면 그대로 돈이 된다.
  await assertFails(
    updateDoc(doc(bob(), "users/bob"), { subParrots: 9999 })
  );
  await assertFails(
    updateDoc(doc(bob(), "users/bob"), { nickname: "밥2", subParrots: 10 })
  );
  await assertFails(
    updateDoc(doc(alice(), "users/bob"), { subParrots: 9999 })
  );
});

test("서버가 센 저장 용량(storage)도 앱이 못 바꾼다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob"), {
      nickname: "밥",
      storage: { usedBytes: 1000, objectCount: 2 },
    })
  );

  // 여기를 0으로 만들 수 있으면 용량 한도가 뜻이 없어진다.
  await assertFails(
    updateDoc(doc(bob(), "users/bob"), { storage: { usedBytes: 0 } })
  );
  await assertFails(
    updateDoc(doc(bob(), "users/bob"), { "storage.usedBytes": 0 })
  );
});

test("구독 칸을 건드리지 않는 수정은 그대로 된다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob"), {
      nickname: "밥",
      crackers: 0,
      subscription: { tier: "light", status: "active" },
    })
  );

  await assertSucceeds(
    updateDoc(doc(bob(), "users/bob"), { nickname: "밥2" })
  );
});

// ------------------------------------------------- 남의 사람 문서·공개 프로필

// users/{uid}에는 email과 fcmTokens가 있다. 전에는 로그인한 누구나 읽었다.
test("사람 문서는 주인만 읽는다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob"), { displayName: "밥", email: "bob@example.com" })
  );
  await assertSucceeds(getDoc(doc(bob(), "users/bob")));
  await assertFails(getDoc(doc(alice(), "users/bob")));
  await assertFails(getDoc(doc(stranger(), "users/bob")));
});

// 부모 규칙을 좁혀도 하위 컬렉션은 저마다 match가 있어 그대로여야 한다.
test("주인은 자기 하위 컬렉션을 그대로 읽고 쓴다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "users/bob"), { displayName: "밥" }));
  await assertSucceeds(setDoc(doc(bob(), "users/bob/likes/p1"), { createdAt: 1 }));
  await assertSucceeds(getDoc(doc(bob(), "users/bob/likes/p1")));
  await assertSucceeds(getDoc(doc(bob(), "users/bob/notifications/n1")));
  await assertSucceeds(
    setDoc(doc(bob(), "users/bob/progress/xp"), { value: "{}", updatedAt: 1 })
  );
  await assertFails(getDoc(doc(alice(), "users/bob/likes/p1")));
});

test("패롯 장부는 주인이 읽기만 한다. 남은 못 읽고 아무도 못 쓴다", async () => {
  await seed(testEnv, (db) =>
    setDoc(doc(db, "users/bob/wallet_ledger/tts_1"), { parrots: -3, reason: "tts" })
  );
  await assertSucceeds(getDoc(doc(bob(), "users/bob/wallet_ledger/tts_1")));
  await assertSucceeds(
    getDocs(query(collection(bob(), "users/bob/wallet_ledger"),
      where("reason", "!=", "practice_reward")))
  );
  await assertFails(getDoc(doc(alice(), "users/bob/wallet_ledger/tts_1")));
  await assertFails(
    setDoc(doc(bob(), "users/bob/wallet_ledger/tts_1"), { parrots: 3 })
  );
  await assertFails(
    setDoc(doc(bob(), "users/bob/wallet_ledger/fake"), { parrots: 99, reason: "ad_reward" })
  );
  await assertFails(deleteDoc(doc(bob(), "users/bob/wallet_ledger/tts_1")));
});

// 커뮤니티 약속 동의는 주인이 자기 문서에 남긴다.
test("주인은 커뮤니티 약속 동의 시각을 자기 문서에 쓸 수 있다", async () => {
  await seed(testEnv, (db) => setDoc(doc(db, "users/bob"), { displayName: "밥" }));
  await assertSucceeds(
    setDoc(doc(bob(), "users/bob"),
      { communityTermsAcceptedAt: serverTimestamp() }, { merge: true })
  );
  await assertFails(
    setDoc(doc(alice(), "users/bob"),
      { communityTermsAcceptedAt: serverTimestamp() }, { merge: true })
  );
});

test("공개 프로필은 로그인한 누구나 읽고, 목록으로도 읽는다", async () => {
  await seed(testEnv, async (db) => {
    await setDoc(doc(db, "profiles/bob"), { displayName: "밥", photoUrl: null });
    await setDoc(doc(db, "profiles/carol"), { displayName: "캐럴", photoUrl: null });
  });
  await assertSucceeds(getDoc(doc(alice(), "profiles/bob")));
  await assertSucceeds(
    getDocs(query(collection(alice(), "profiles"),
      where(documentId(), "in", ["bob", "carol"])))
  );
  await assertSucceeds(
    getDocs(query(collection(alice(), "profiles"),
      where("displayName", "==", "밥"), limit(1)))
  );
  await assertFails(getDoc(doc(stranger(), "profiles/bob")));
});

test("공개 프로필은 앱이 쓰지 못한다(주인이어도)", async () => {
  await assertFails(setDoc(doc(bob(), "profiles/bob"), { displayName: "밥" }));
  await assertFails(setDoc(doc(alice(), "profiles/bob"), { displayName: "가짜" }));
  await seed(testEnv, (db) => setDoc(doc(db, "profiles/bob"), { displayName: "밥" }));
  await assertFails(updateDoc(doc(bob(), "profiles/bob"), { displayName: "밥2" }));
  await assertFails(deleteDoc(doc(bob(), "profiles/bob")));
});

// ------------------------------------------------- 공유 문장 신고(2026-12-15)
const sentenceReport = (over = {}) => ({
  reporterId: "alice",
  targetType: "sentence",
  sentenceId: "s1",
  targetAuthorId: "bob",
  reason: "abuse",
  createdAt: serverTimestamp(),
  ...over,
});

test("둘러보기 문장을 자기 이름으로 신고할 수 있다", async () => {
  await assertSucceeds(addDoc(collection(alice(), "reports"), sentenceReport()));
});

test("문장 신고는 sentenceId만 갖고, 글 신고는 sentenceId를 못 갖는다", async () => {
  await assertFails(addDoc(collection(alice(), "reports"),
    sentenceReport({ sentenceId: "" })));
  await assertFails(addDoc(collection(alice(), "reports"),
    (({ sentenceId, ...rest }) => rest)(sentenceReport())));
  await assertFails(addDoc(collection(alice(), "reports"),
    sentenceReport({ postId: "p1" })));
  await assertFails(addDoc(collection(alice(), "reports"),
    sentenceReport({ commentId: "c1" })));
  await assertFails(addDoc(collection(alice(), "reports"),
    report({ sentenceId: "s1" })));
  await assertFails(addDoc(collection(bob(), "reports"), sentenceReport()));
  // 글 신고에서 postId를 빼면 안 된다(hasAll에서 postId가 빠졌어도).
  await assertFails(addDoc(collection(alice(), "reports"),
    (({ postId, ...rest }) => rest)(report())));
});

// ---------------------------------------------------------- 만들기 도우미 답 신고
const aiReport = (over = {}) => ({
  reporterId: "alice",
  targetType: "ai",
  targetAuthorId: "",
  prompt: "물음",
  answer: "답",
  reason: "wrong",
  createdAt: serverTimestamp(),
  ...over,
});

test("도우미 답은 물은 말과 답을 함께 신고한다", async () => {
  await assertSucceeds(addDoc(collection(alice(), "reports"), aiReport()));
  for (const reason of ["abuse", "sexual", "other"]) {
    await assertSucceeds(addDoc(collection(alice(), "reports"), aiReport({ reason })));
  }
  await assertSucceeds(addDoc(collection(alice(), "reports"),
    aiReport({ prompt: "가".repeat(2000), answer: "나".repeat(4000) })));
});

test("도우미 답 신고는 정해진 칸과 길이만 받는다", async () => {
  const bad = [
    { prompt: "" }, { answer: "" }, { answer: 3 },
    { prompt: "가".repeat(2001) }, { answer: "나".repeat(4001) },
    { reason: "spam" }, { targetAuthorId: "bob" },
    { postId: "p1" }, { commentId: "c1" }, { sentenceId: "s1" }, { extra: 1 },
  ];
  for (const over of bad) {
    await assertFails(addDoc(collection(alice(), "reports"), aiReport(over)));
  }
  await assertFails(addDoc(collection(alice(), "reports"),
    (({ answer, ...rest }) => rest)(aiReport())));
  await assertFails(addDoc(collection(bob(), "reports"), aiReport()));
  await assertFails(addDoc(collection(stranger(), "reports"), aiReport()));
});

test("글·문장 신고에는 도우미 답의 칸과 사유를 못 쓴다", async () => {
  await assertFails(addDoc(collection(alice(), "reports"), report({ answer: "답" })));
  await assertFails(addDoc(collection(alice(), "reports"), report({ prompt: "물음" })));
  await assertFails(addDoc(collection(alice(), "reports"), report({ reason: "wrong" })));
  await assertFails(addDoc(collection(alice(), "reports"), sentenceReport({ answer: "답" })));
});
