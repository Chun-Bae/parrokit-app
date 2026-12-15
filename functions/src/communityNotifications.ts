/* eslint-disable require-jsdoc, max-len, indent */

import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {onSchedule} from "firebase-functions/v2/scheduler";
import {shouldSendPush} from "./notificationPrefs";
import {blocksActor} from "./communityBlock";
import {
  buildCommentTitle,
  buildReplyTitle,
  buildCommentBody,
  buildReplyBody,
  voteEndTitle,
  buildVoteEndBody,
} from "./communityNotificationText";

const db = admin.firestore();

// 투표 종료 알림을 한 번에 몇 명씩 보낼지. 한 명마다 트랜잭션 하나와
// 조회 하나, 발송 하나가 들어간다.
const FANOUT_CHUNK_SIZE = 50;

type NotificationPayload = {
  recipientUserId: string;
  notificationType: "post_comment" | "comment_reply" | "vote_end";
  boardType: string;
  postId: string;
  commentId?: string;
  parentCommentId?: string;
  actorId: string;
  actorDisplayName?: string;
  title: string;
  body: string;
  routePath: string;
};

/**
 * 받는 사람이 댓글 쓴 사람을 차단했는지 문서를 읽어 본다(6차 반복 62).
 *
 * 판단은 `communityBlock.ts`의 [blocksActor]가 한다(Firebase 없이 시험하려고
 * 갈라 두었다). 못 읽으면 **알린다**(false) — 알림을 잃는 쪽이 더 나쁘고 이
 * 읽기는 거의 실패하지 않는다.
 *
 * @param {string} recipientId 알림을 받을 사람.
 * @param {string} actorId 댓글을 쓴 사람.
 * @return {Promise<boolean>} 차단해 두었으면 true.
 */
async function recipientBlockedActor(
  recipientId: string,
  actorId: string
): Promise<boolean> {
  try {
    const snap = await db.collection("users").doc(recipientId).get();
    return blocksActor(snap.get("blockedUserIds"), actorId);
  } catch (error) {
    console.warn(
      "[CommunityNotification] 차단 목록을 읽지 못해 그대로 알린다",
      recipientId,
      error
    );
    return false;
  }
}

export const onCommunityCommentCreated = functions
  .region("asia-northeast3")
  .firestore.document("posts/{postId}/comments/{commentId}")
  .onCreate(async (snapshot: functions.firestore.QueryDocumentSnapshot, context: functions.EventContext) => {
    const commentData = snapshot.data() as Record<string, unknown>;
    const postId = context.params.postId;
    const commentId = context.params.commentId;
    const authorId = asString(commentData.authorId);
    if (!authorId) return;

    const postSnap = await db.collection("posts").doc(postId).get();
    if (!postSnap.exists) return;

    const postData = postSnap.data() as Record<string, unknown>;
    const boardType = asString(postData.postType) || "board";
    const postAuthorId = asString(postData.authorId);
    const postTitle = asString(postData.title) ?? undefined;
    const actorDisplayName = asString(commentData.authorNickname);
    const parentId = asString(commentData.parentId);

    const recipientMap = new Map<string, NotificationPayload>();

    if (postAuthorId && postAuthorId !== authorId) {
      recipientMap.set(
        postAuthorId,
        buildCommentNotification({
          recipientUserId: postAuthorId,
          notificationType: "post_comment",
          boardType,
          postId,
          commentId,
          parentCommentId: parentId ?? undefined,
          actorId: authorId,
          actorDisplayName: actorDisplayName ?? undefined,
          routePath: buildRoutePath(boardType, postId),
          title: buildCommentTitle(boardType, actorDisplayName ?? undefined),
          body: buildCommentBody(boardType, postTitle),
        })
      );
    }

    if (parentId) {
      const parentSnap = await db
        .collection("posts")
        .doc(postId)
        .collection("comments")
        .doc(parentId)
        .get();

      if (parentSnap.exists) {
        const parentData = parentSnap.data() as Record<string, unknown>;
        const parentAuthorId = asString(parentData.authorId);

        if (parentAuthorId && parentAuthorId !== authorId) {
          recipientMap.set(
            parentAuthorId,
            buildCommentNotification({
              recipientUserId: parentAuthorId,
              notificationType: "comment_reply",
              boardType,
              postId,
              commentId,
              parentCommentId: parentId ?? undefined,
              actorId: authorId,
              actorDisplayName: actorDisplayName ?? undefined,
              routePath: buildRoutePath(boardType, postId),
              title: buildReplyTitle(boardType, actorDisplayName ?? undefined),
              body: buildReplyBody(boardType, postTitle),
            })
          );
        }
      }
    }

    await Promise.all(
      Array.from(recipientMap.values()).map(async (payload) => {
        // 차단한 사람의 댓글은 화면에서 가려진다. 알림만 오면 차단이 반쪽이다.
        if (await recipientBlockedActor(payload.recipientUserId, authorId)) {
          return;
        }
        await saveNotification(payload);
        await safeSendPushNotification(payload);
      }),
    );
  });

export const onVoteEndNotification = onSchedule(
  "every 10 minutes",
  async () => {
    const now = new Date();
    console.log(
      `[CommunityNotification][VoteEnd] scan start now=${now.toISOString()}`
    );
    const voteSnapshot = await db
      .collection("posts")
      .where("postType", "==", "vote")
      .get();

    console.log(
      `[CommunityNotification][VoteEnd] vote candidates=${voteSnapshot.size}`
    );

    const duePosts = voteSnapshot.docs.filter((doc) => {
      const data = doc.data() as Record<string, unknown>;
      const voteEndTime = parseVoteEndTime(data.voteEndTime);
      const notifiedAt = data.voteEndNotificationSentAt;
      if (notifiedAt) return false;
      if (!voteEndTime) return false;

      return voteEndTime <= now;
    });

    console.log(
      `[CommunityNotification][VoteEnd] due posts=${duePosts.length}`
    );

    for (const postDoc of duePosts) {
      const postId = postDoc.id;
      const postData = postDoc.data() as Record<string, unknown>;
      const postTitle = asString(postData.title) || "투표";
      const routePath = buildRoutePath("vote", postId);
      const voteEndTime = parseVoteEndTime(postData.voteEndTime);

      const votersSnapshot = await db
        .collectionGroup("voted_posts")
        .where("postId", "==", postId)
        .get();

      console.log(
        `[CommunityNotification][VoteEnd] dispatch postId=${postId} title=${postTitle} endAt=${voteEndTime?.toISOString() ?? "unknown"} voters=${votersSnapshot.size}`
      );

      // 전에는 참여자 전원을 하나의 Promise.all에 넣었다. 한 명마다
      // 트랜잭션 하나와 유저 문서 조회 하나, 발송 하나가 들어가므로
      // 참여자가 많은 투표에서는 수천 개의 요청이 한꺼번에 나간다.
      // 같은 문서를 동시에 건드려 트랜잭션이 서로 밀리고, 함수가 시간
      // 제한에 걸리면 그 투표는 보낸 표시가 남지 않아 다음 차례에
      // 처음부터 다시 보낸다. 한 번에 FANOUT_CHUNK_SIZE명씩 끊어서 돈다.
      const voterIds = votersSnapshot.docs
        .map((doc) => doc.ref.parent.parent?.id)
        .filter((userId): userId is string => !!userId);

      for (let i = 0; i < voterIds.length; i += FANOUT_CHUNK_SIZE) {
        const chunk = voterIds.slice(i, i + FANOUT_CHUNK_SIZE);
        await Promise.all(
          chunk.map(async (userId) => {
            const payload = buildVoteEndNotification({
              recipientUserId: userId,
              boardType: "vote",
              postId,
              actorId: "system",
              title: voteEndTitle,
              body: buildVoteEndBody(postTitle),
              routePath,
            });

            await saveNotification(payload);
            await safeSendPushNotification(payload);
            console.log(
              `[CommunityNotification][VoteEnd] sent recipient=${userId} postId=${postId}`
            );
          }),
        );
      }

      await postDoc.ref.set(
        {
          voteEndNotificationSentAt: admin.firestore.Timestamp.now(),
          updatedAt: admin.firestore.Timestamp.now(),
        },
        {merge: true},
      );
    }
  },
);

async function saveNotification(payload: NotificationPayload): Promise<void> {
  const notificationId = buildNotificationId(payload);
  const docRef = db
    .collection("users")
    .doc(payload.recipientUserId)
    .collection("notifications")
    .doc(notificationId);
  const userRef = db.collection("users").doc(payload.recipientUserId);

  const notificationData: Record<string, unknown> = {
    recipientUserId: payload.recipientUserId,
    notificationType: payload.notificationType,
    boardType: payload.boardType,
    postId: payload.postId,
    actorId: payload.actorId,
    title: payload.title,
    body: payload.body,
    routePath: payload.routePath,
    isRead: false,
    createdAt: admin.firestore.Timestamp.now(),
    readAt: null,
  };

  if (payload.commentId) {
    notificationData.commentId = payload.commentId;
  }
  if (payload.parentCommentId) {
    notificationData.parentCommentId = payload.parentCommentId;
  }
  if (payload.actorDisplayName) {
    notificationData.actorDisplayName = payload.actorDisplayName;
  }

  await db.runTransaction(async (transaction) => {
    const existingSnap = await transaction.get(docRef);
    if (!existingSnap.exists) {
      transaction.set(docRef, notificationData, {merge: true});
      transaction.set(userRef, {
        unreadNotificationCount: admin.firestore.FieldValue.increment(1),
        updatedAt: admin.firestore.Timestamp.now(),
      }, {merge: true});
      return;
    }

    // 이미 있는 알림에 isRead:false, readAt:null, createdAt을 다시 쓰고
    // 있었다. Cloud Functions는 같은 이벤트를 두 번 보낼 수 있고, 투표
    // 종료는 보내는 중에 끊기면 다음 차례에 전부 다시 보낸다. 그러면
    // 사용자가 이미 읽은 알림이 안 읽음으로 되돌아가는데, 이 길에서는
    // unreadNotificationCount를 올리지 않으므로 뱃지 숫자와 실제 안 읽은
    // 개수가 어긋난다. 다시 보낼 때는 보이는 내용만 갱신한다.
    const redeliverable = {...notificationData};
    delete redeliverable.isRead;
    delete redeliverable.readAt;
    delete redeliverable.createdAt;
    transaction.set(docRef, redeliverable, {merge: true});
  });
}

async function safeSendPushNotification(payload: NotificationPayload): Promise<void> {
  try {
    const userSnap = await db.collection("users").doc(payload.recipientUserId).get();
    if (!userSnap.exists) return;

    const userData = userSnap.data() as Record<string, unknown>;
    // 사용자가 이 종류의 푸시를 꺼 두었으면 보내지 않는다(알림 목록에는 이미
    // 저장됐다). 앱의 커뮤니티 > 알림 설정에서 바꾼다.
    if (!shouldSendPush(payload.notificationType, userData.notificationPrefs)) {
      console.log(
        `[CommunityNotification][FCM] skipped by prefs recipient=${payload.recipientUserId} type=${payload.notificationType}`
      );
      return;
    }
    const tokens = (userData.fcmTokens as unknown[] | undefined)
      ?.map((value) => String(value))
      .filter((token) => token.length > 0) ?? [];

    if (tokens.length === 0) return;

    const result = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {
        title: payload.title,
        body: payload.body,
      },
      data: {
        notificationId: buildNotificationId(payload),
        notificationType: payload.notificationType,
        boardType: payload.boardType,
        postId: payload.postId,
        commentId: payload.commentId ?? "",
        parentCommentId: payload.parentCommentId ?? "",
        routePath: payload.routePath,
        actorId: payload.actorId,
        actorDisplayName: payload.actorDisplayName ?? "",
      },
    });

    await pruneDeadTokens(payload.recipientUserId, tokens, result);
  } catch (error) {
    console.error("[CommunityNotification][FCM] send failed", error);
  }
}

/**
 * 한 사람의 기기 모두에 푸시를 보낸다. 알림 목록에는 남기지 않는다.
 *
 * 신고가 들어왔을 때 운영자에게 알리려고 둔다(reportNotify.ts). 커뮤니티
 * 알림과 달리 알림 설정(notificationPrefs)을 보지 않는다 - 운영자가 꺼 둔
 * 커뮤니티 알림 종류에 신고 알림이 같이 묶여 꺼지면 안 된다.
 * 못 보내도 던지지 않는다. 신고 문서는 이미 남아 있다.
 *
 * @param {string} uid 받을 사람.
 * @param {{title: string, body: string, data: Object<string, string>}} message 보낼 내용.
 * @return {Promise<void>}
 */
export async function sendPushToUser(
  uid: string,
  message: {title: string; body: string; data: Record<string, string>},
): Promise<void> {
  try {
    const userSnap = await db.collection("users").doc(uid).get();
    if (!userSnap.exists) return;

    const tokens = (userSnap.get("fcmTokens") as unknown[] | undefined)
      ?.map((value) => String(value))
      .filter((token) => token.length > 0) ?? [];
    if (tokens.length === 0) return;

    const result = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {title: message.title, body: message.body},
      data: message.data,
    });
    await pruneDeadTokens(uid, tokens, result);
  } catch (error) {
    console.error("[CommunityNotification][FCM] direct send failed", uid, error);
  }
}

// 앱을 지우거나 토큰이 바뀌면 옛 토큰은 영영 쓸 수 없게 된다. 앱은 자기
// 토큰만 arrayRemove할 수 있으므로, 못 쓰게 된 토큰은 아무도 치우지
// 않고 fcmTokens에 계속 쌓인다. 쌓인 만큼 매번 발송 대상에 들어가고
// 전부 실패한다. 발송 결과에서 등록이 끊긴 토큰만 골라 지운다.
async function pruneDeadTokens(
  recipientUserId: string,
  tokens: string[],
  result: admin.messaging.BatchResponse,
): Promise<void> {
  const deadTokens = result.responses
    .map((response, index) => {
      if (response.success) return null;
      const code = response.error?.code;
      // invalid-argument는 토큰이 아니라 보낸 내용이 잘못됐을 때도 나온다.
      // 그걸로 지우면 멀쩡한 토큰을 날린다. 토큰 자체가 끊긴 두 코드만 본다.
      if (
        code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token"
      ) {
        return tokens[index];
      }
      return null;
    })
    .filter((token): token is string => token !== null);

  if (deadTokens.length === 0) return;

  console.log(
    `[CommunityNotification][FCM] pruning dead tokens recipient=${recipientUserId} count=${deadTokens.length}`
  );

  try {
    await db.collection("users").doc(recipientUserId).update({
      fcmTokens: admin.firestore.FieldValue.arrayRemove(...deadTokens),
    });
  } catch (error) {
    console.error("[CommunityNotification][FCM] prune failed", error);
  }
}

function buildNotificationId(payload: NotificationPayload): string {
  const commentPart = payload.commentId ?? "post";
  return [
    payload.notificationType,
    payload.postId,
    commentPart,
    payload.recipientUserId,
  ].join("_");
}

function buildCommentNotification(payload: NotificationPayload): NotificationPayload {
  return payload;
}

function buildVoteEndNotification(payload: Omit<NotificationPayload, "notificationType" | "commentId" | "parentCommentId" | "actorDisplayName">): NotificationPayload {
  return {
    ...payload,
    notificationType: "vote_end",
  };
}

function buildRoutePath(boardType: string, postId: string): string {
  switch (boardType) {
    case "question":
      return `/community/question/${postId}`;
    case "vote":
      return `/community/vote/${postId}`;
    default:
      return `/community/board/${postId}`;
  }
}


function asString(value: unknown): string | null {
  if (typeof value === "string" && value.length > 0) {
    return value;
  }
  return null;
}

function parseVoteEndTime(value: unknown): Date | null {
  if (value instanceof admin.firestore.Timestamp) {
    return value.toDate();
  }

  if (value instanceof Date) {
    return Number.isNaN(value.getTime()) ? null : value;
  }

  if (typeof value === "number") {
    const parsedDate = new Date(value);
    return Number.isNaN(parsedDate.getTime()) ? null : parsedDate;
  }

  if (typeof value === "string" && value.length > 0) {
    const hasTimezone = /([zZ]|[+-]\d{2}:\d{2})$/.test(value);
    const normalizedValue = hasTimezone ? value : `${value}+09:00`;
    const parsedDate = new Date(normalizedValue);

    if (!Number.isNaN(parsedDate.getTime())) {
      if (!hasTimezone) {
        console.log(
          `[CommunityNotification][VoteEnd] normalized naive voteEndTime value=${value} normalized=${normalizedValue}`
        );
      }
      return parsedDate;
    }
  }

  return null;
}
