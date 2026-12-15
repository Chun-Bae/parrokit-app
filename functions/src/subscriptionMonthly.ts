// 연간 구독자에게도 구독 패롯을 매달 준다(출시 뒤 B1, 2026-12-15).
//
// 앱 글귀와 스토어 상품 설명은 '매달 패롯 N개'라고 약속한다. 그런데 웹훅의
// 지급 장부 키가 단계+기간 끝(sub_grant_{tier}_{periodEnd})이라, 기간이
// 1년인 연간 구독은 **1년에 한 번** 받았다. 월간은 기간이 한 달이라 우연히
// 맞았을 뿐이다.
//
// 고친 방법
// - 웹훅이 상태를 저장할 때 이 기간이 몇 달짜리인지(periodMonths)와 다음
//   지급 시각(nextMonthlyGrantAt)을 같은 트랜잭션에서 적는다.
// - 0번째 달은 지금처럼 웹훅이 준다. 장부 키도 그대로다. 월간 구독자는
//   periodMonths 1, 다음 지급 없음이라 달라지는 것이 없다.
// - 1..N-1번째 달은 아래 예약 함수가 그 달이 되면 준다. 장부 키가
//   sub_grant_{tier}_{periodEnd}_m{k}라 몇 번을 다시 돌아도 한 번만 들어간다.
// - 예약 함수는 nextMonthlyGrantAt이 지난 문서만 찾는다. 사용자 전체를
//   훑지 않는다. 필드 하나에 대한 범위 조회라 자동 단일 필드 색인으로 된다.
//
// 칸은 모두 users/{uid}.subscription 안에 둔다. 규칙이 subscription 칸을
// 통째로 서버 전용으로 막고 있어(firestore.rules) 앱이 일정을 당기지 못한다.

import * as admin from "firebase-admin";
import {onSchedule} from "firebase-functions/v2/scheduler";
import {ledgerExists, readWallet, writeWallet} from "./wallet";
import {SubscriptionState, SubscriptionTier} from "./subscriptionEvent";
import {
  grantForTier,
  grantKey,
  loadGrants,
  shouldGrant,
} from "./subscriptionGrant";
import {TierLimits} from "./subscriptionTier";

const DAY_MS = 24 * 60 * 60 * 1000;

/** 그레고리력 한 달 평균(30.44일). 기간 길이를 달 수로 바꿀 때만 쓴다. */
const AVG_MONTH_MS = (365.2425 / 12) * DAY_MS;

/** 한 기간에 나눠 줄 수 있는 가장 많은 달. 연간이 12다. */
export const MAX_PERIOD_MONTHS = 12;

/**
 * 달 넘기기는 한국 시각으로 센다. 1월 31일 아침에 산 사람이 UTC로 세면
 * 하루 앞(1월 30일)으로 잡혀 2월 말 날짜가 어긋난다. 한국은 서머타임이
 * 없어 9시간 고정이다.
 */
const KST_OFFSET_MS = 9 * 60 * 60 * 1000;

/**
 * 기간 끝 직전 이만큼 안에 떨어지는 달은 주지 않는다.
 *
 * 연간의 마지막(11번째) 달은 기간 끝 28~31일 전이라 걸리지 않는다. 우리
 * 달 계산과 스토어의 기간 끝이 하루 이틀 어긋나도, 갱신이 곧 주는 0번째
 * 달과 겹쳐 한 달에 두 번 받는 일이 없게 넉넉히 둔다.
 */
export const PERIOD_TAIL_GUARD_MS = 7 * DAY_MS;

/** 예약 함수가 한 번에 읽는 문서 수. */
const PAGE_SIZE = 200;

/** 예약 함수가 찾는 칸. */
const DUE_FIELD = "subscription.nextMonthlyGrantAt";

/**
 * 이 기간이 몇 달짜리인지. 1이면 월간처럼 웹훅 한 번으로 끝난다.
 *
 * 판단 순서(믿을 만한 것부터):
 * 1. 스토어가 보낸 기간 길이 expiration_at_ms - purchased_at_ms.
 *    RevenueCat 문서가 기간 길이를 이렇게 구하라고 적는다. 상품 이름과
 *    상관없고, 상품을 바꿀 때(PRODUCT_CHANGE) 어느 상품의 기간인지
 *    헷갈릴 일도 없다 - 우리가 periodEnd로 저장하는 바로 그 기간이다.
 *    평균 한 달로 나눠 반올림한다. 월간(28~31일)은 1, 연간(365~366일)은
 *    12. 무료 체험(며칠)과 샌드박스(연간이 1시간)도 1이다.
 * 2. 시작 시각이 없을 때만 상품 id. 우리 상품은 sub_{tier}_monthly /
 *    sub_{tier}_yearly다(store-assets/iap-review/README.md). 'year'나
 *    'annual'이 들어 있으면 12로 본다.
 * 3. 둘 다 모르면 1. 덜 주는 쪽으로 틀린다(고치기 전과 같다).
 *
 * period_type(TRIAL·INTRO·NORMAL…)은 가격 종류라 기간 길이와 무관하다.
 *
 * @param {number | null} periodStart 이 기간이 시작한 시각(purchased_at_ms)
 * @param {number | null} periodEnd 이 기간이 끝나는 시각(expiration_at_ms)
 * @param {string} productId 스토어 상품 id
 * @return {number} 1..12
 */
export function periodMonthsFor(
  periodStart: number | null,
  periodEnd: number | null,
  productId: string
): number {
  if (periodEnd == null) return 1;
  if (periodStart != null && periodStart > 0 && periodStart < periodEnd) {
    const months = Math.round((periodEnd - periodStart) / AVG_MONTH_MS);
    return Math.min(Math.max(months, 1), MAX_PERIOD_MONTHS);
  }
  if (/year|annual/i.test(productId)) return MAX_PERIOD_MONTHS;
  return 1;
}

/**
 * 시각에 달을 더한다(한국 시각 기준). 없는 날은 그달 마지막 날로 당긴다.
 * 1월 31일 + 1달 = 2월 28일(윤년이면 29일), + 2달 = 3월 31일.
 *
 * 앞 결과에 이어 더하지 않고 늘 기준 시각에서 더한다. 그래야 2월에 28일로
 * 당겨진 날짜가 3월 이후로 번지지 않는다.
 *
 * @param {number} ms 기준 시각
 * @param {number} months 더할 달(음수면 뺀다)
 * @return {number} 결과 시각(ms)
 */
export function addMonthsKst(ms: number, months: number): number {
  const local = new Date(ms + KST_OFFSET_MS);
  const total = local.getUTCMonth() + months;
  const year = local.getUTCFullYear() + Math.floor(total / 12);
  const month = ((total % 12) + 12) % 12;
  const lastDay = new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
  const day = Math.min(local.getUTCDate(), lastDay);
  return (
    Date.UTC(
      year,
      month,
      day,
      local.getUTCHours(),
      local.getUTCMinutes(),
      local.getUTCSeconds(),
      local.getUTCMilliseconds()
    ) - KST_OFFSET_MS
  );
}

/**
 * k번째 달이 시작하는 시각. 0번째 달이 기간 시작이다.
 *
 * @param {number} anchor 기간 시작(0번째 달)
 * @param {number} index 몇 번째 달인지
 * @return {number} 그 달이 시작하는 시각(ms)
 */
export function monthDueAt(anchor: number, index: number): number {
  return addMonthsKst(anchor, index);
}

/**
 * 이 시각에 시작하는 달이 기간 안에 드는지. 기간 끝 바로 앞도 뺀다.
 *
 * @param {number} at 그 달이 시작하는 시각
 * @param {number} periodEnd 기간 끝
 * @return {boolean} 줄 수 있는 달이면 true
 */
export function monthInPeriod(at: number, periodEnd: number): boolean {
  return at < periodEnd - PERIOD_TAIL_GUARD_MS;
}

/**
 * k번째 달의 장부 키. 0번째 달은 웹훅이 쓰던 키를 그대로 쓴다.
 *
 * 그래야 월간 구독자의 키가 바뀌지 않고, 이 수정 전에 연간을 산 사람이
 * 이미 받은 0번째 달을 또 받지 않는다.
 *
 * @param {SubscriptionTier} tier 단계
 * @param {number | null} periodEnd 기간 끝
 * @param {number} index 몇 번째 달인지
 * @return {string} 장부 문서 id
 */
export function monthlyGrantKey(
  tier: SubscriptionTier,
  periodEnd: number | null,
  index: number
): string {
  const base = grantKey(tier, periodEnd);
  return index <= 0 ? base : `${base}_m${index}`;
}

/**
 * 기준 시각 뒤에 처음 시작하는 달(1번째 이후). 기간 안에 없으면 null.
 *
 * @param {number} anchor 기간 시작
 * @param {number} months 기간의 달 수
 * @param {number} periodEnd 기간 끝
 * @param {number} afterMs 이 시각 **뒤에** 시작하는 달을 찾는다
 * @return {{index: number, at: number} | null} 그 달
 */
export function firstMonthAfter(
  anchor: number,
  months: number,
  periodEnd: number,
  afterMs: number
): {index: number; at: number} | null {
  for (let index = 1; index < months; index++) {
    const at = monthDueAt(anchor, index);
    if (!monthInPeriod(at, periodEnd)) return null;
    if (at > afterMs) return {index, at};
  }
  return null;
}

/** users/{uid}.subscription에 함께 적는 달마다 지급 일정. */
export interface MonthlyFields {
  /** 이 기간이 몇 달짜리인지. 월간은 1. */
  periodMonths: number;
  /** 0번째 달이 시작한 시각(ms). 월간은 null. */
  monthlyAnchor: number | null;
  /** 다음에 줄 달 번호. 더 줄 달이 없으면 null. */
  nextMonthIndex: number | null;
  /**
   * 다음 지급 시각(ms). 더 줄 달이 없으면 null.
   *
   * 숫자로 둔다(periodEnd·lastEventAtMs와 같은 단위). 범위 조회는 같은
   * 타입끼리만 맞추므로 null인 문서는 예약 함수가 읽지 않는다.
   */
  nextMonthlyGrantAt: number | null;
}

/**
 * 일정이 없는 기간(월간, 끝난 구독)의 칸.
 *
 * @param {number} months 기간의 달 수
 * @return {MonthlyFields} 다음 지급 없음
 */
function noSchedule(months: number): MonthlyFields {
  return {
    periodMonths: months,
    monthlyAnchor: null,
    nextMonthIndex: null,
    nextMonthlyGrantAt: null,
  };
}

/**
 * 웹훅이 상태를 저장할 때 같이 적을 일정. null이면 지금 일정을 그대로 둔다.
 *
 * - 끝났거나(expired·환불) 무료면 일정을 지운다. 예약 함수도 멈춘다.
 * - 단계와 기간 끝이 저장된 것과 같으면(해지 예약·해지 취소·결제 밀림 등)
 *   일정을 건드리지 않는다. 해지를 예약해도 기간 끝까지는 계속 준다.
 * - 기간이 새로 시작했거나(구매·갱신·업그레이드) 단계가 바뀌었으면 새로
 *   짠다. 이벤트가 든 달은 웹훅의 0번째 달 지급이 맡는다(업그레이드면
 *   차액). 그래서 이벤트 **뒤에** 시작하는 달부터 잡는다. 기간 끝만
 *   밀렸을 때(SUBSCRIPTION_EXTENDED)나 단계만 바뀌었을 때 이미 준 달을
 *   새 키로 또 주지 않는다.
 * - 같은 기간인데 일정 칸이 아예 없으면 이 수정 전에 연간을 산 사람이다.
 *   1번째 달부터 잡아 못 받은 달을 예약 함수가 채우게 한다. 그 사이 달
 *   몫은 준 적이 없으므로(_m 키가 없었다) 두 번 들어가지 않는다.
 *
 * @param {FirebaseFirestore.DocumentData | undefined} saved 저장된 subscription
 * @param {SubscriptionState} next 새 상태
 * @return {MonthlyFields | null} 적을 칸. null이면 그대로 둔다.
 */
export function scheduleFieldsFor(
  saved: FirebaseFirestore.DocumentData | undefined,
  next: SubscriptionState
): MonthlyFields | null {
  if (!shouldGrant(next) || next.periodEnd == null) return noSchedule(1);
  const samePeriod =
    !!saved && saved.tier === next.tier && saved.periodEnd === next.periodEnd;
  if (samePeriod && typeof saved?.periodMonths === "number") return null;

  const months = periodMonthsFor(
    next.periodStart,
    next.periodEnd,
    next.productId
  );
  if (months <= 1) return noSchedule(1);
  const anchor =
    next.periodStart != null &&
    next.periodStart > 0 &&
    next.periodStart < next.periodEnd ?
      next.periodStart :
      addMonthsKst(next.periodEnd, -months);
  const after = samePeriod ? anchor : next.eventAtMs;
  const first = firstMonthAfter(anchor, months, next.periodEnd, after);
  return {
    periodMonths: months,
    monthlyAnchor: anchor,
    nextMonthIndex: first?.index ?? null,
    nextMonthlyGrantAt: first?.at ?? null,
  };
}

/** 예약 함수가 한 사람에게 이번에 할 일. */
export type MonthlyStep =
  | {kind: "none"}
  | {kind: "clear"}
  | {kind: "wait"; at: number}
  | {
      kind: "grant";
      tier: SubscriptionTier;
      periodEnd: number;
      index: number;
      at: number;
      next: {index: number; at: number} | null;
    };

/**
 * 숫자 칸을 정수로 읽는다. 없으면 null.
 *
 * @param {unknown} value 칸 값
 * @return {number | null} 정수
 */
function intOf(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ?
    Math.trunc(value) :
    null;
}

/**
 * 저장된 subscription을 보고 지금 줄 달이 있는지 정한다.
 *
 * - 끝난 구독(expired)과 무료는 일정을 지운다(환불·만료 뒤에는 멈춘다).
 * - 그 달이 기간 밖이면 지운다(기간 끝 이후에 시작하는 달은 없다).
 * - 아직 그 달이 아니면 기다린다.
 * - 기간이 이미 끝났으면 주지 않고 지운다. 끝난 뒤 늦게 넣으면 만료가
 *   지운 뒤에 남거나, 갱신의 0번째 달과 겹친다. 예약 함수가 한 시간마다
 *   돌므로 마지막 달(끝 한 달 전)을 놓치려면 한 달 내내 멈춰 있어야 한다.
 *
 * @param {unknown} sub users/{uid}.subscription
 * @param {number} nowMs 지금 시각
 * @return {MonthlyStep} 할 일
 */
export function monthlyStepFor(sub: unknown, nowMs: number): MonthlyStep {
  if (typeof sub !== "object" || sub === null) return {kind: "none"};
  const map = sub as Record<string, unknown>;
  const savedAt = intOf(map.nextMonthlyGrantAt);
  if (savedAt === null) return {kind: "none"};

  const tier = map.tier;
  const status = map.status;
  if (
    (tier !== "light" && tier !== "plus" && tier !== "pro" && tier !== "max") ||
    (status !== "active" && status !== "grace" && status !== "canceled") ||
    !shouldGrant({tier, status})
  ) {
    return {kind: "clear"};
  }
  const months = intOf(map.periodMonths);
  const anchor = intOf(map.monthlyAnchor);
  const index = intOf(map.nextMonthIndex);
  const periodEnd = intOf(map.periodEnd);
  if (
    months === null ||
    anchor === null ||
    index === null ||
    periodEnd === null ||
    index < 1 ||
    index >= months
  ) {
    return {kind: "clear"};
  }
  const at = monthDueAt(anchor, index);
  if (!monthInPeriod(at, periodEnd)) return {kind: "clear"};
  if (at > nowMs) return at === savedAt ? {kind: "none"} : {kind: "wait", at};
  if (nowMs >= periodEnd) return {kind: "clear"};

  const nextIndex = index + 1;
  const nextAt = nextIndex < months ? monthDueAt(anchor, nextIndex) : null;
  const next =
    nextAt !== null && monthInPeriod(nextAt, periodEnd) ?
      {index: nextIndex, at: nextAt} :
      null;
  return {kind: "grant", tier, periodEnd, index, at, next};
}

/**
 * 이 사람에게 밀린 달 몫을 준다. 몇 번을 불러도 한 달에 한 번만 들어간다.
 *
 * 지급과 다음 일정 옮기기를 한 트랜잭션에서 한다. 지갑은 웹훅의 지급과
 * 같은 길(readWallet·ledgerExists·writeWallet, 즉 applyLedger의 속)을 쓴다.
 * 한 번에 한 달씩, 밀린 달이 여럿이면(예약 함수가 멈춰 있었으면) 이어서 준다.
 *
 * 준 뒤에는 grantedAmount·grantedPeriodEnd를 그 달 몫으로 적는다. 그 달
 * 안에 단계를 올리면 웹훅이 여기서 차액만 준다(grantAmountFor, 5차 530).
 *
 * 문서가 없으면 아무것도 쓰지 않는다(탈퇴한 사람의 문서를 되살리지 않는다).
 *
 * @param {string} uid 사용자
 * @param {number} nowMs 지금 시각
 * @param {Partial<TierLimits>} overrides 단계별 지급량 설정. 없으면 읽는다.
 * @return {Promise<number>} 이번에 넣은 패롯 수
 */
export async function grantDueMonthlyParrots(
  uid: string,
  nowMs: number,
  overrides?: Partial<TierLimits>
): Promise<number> {
  const grants = overrides ?? (await loadGrants());
  const db = admin.firestore();
  const ref = db.collection("users").doc(uid);
  let total = 0;
  for (let round = 0; round < MAX_PERIOD_MONTHS; round++) {
    const result = await db.runTransaction(async (tx) => {
      const snapshot = await tx.get(ref);
      if (!snapshot.exists) return {added: 0, more: false};
      const step = monthlyStepFor(snapshot.data()?.subscription, nowMs);
      if (step.kind === "none") return {added: 0, more: false};
      if (step.kind === "clear") {
        tx.set(
          ref,
          {subscription: {nextMonthIndex: null, nextMonthlyGrantAt: null}},
          {merge: true}
        );
        return {added: 0, more: false};
      }
      if (step.kind === "wait") {
        // 저장된 시각이 실제 다음 달과 어긋났다. 맞춰 두지 않으면 매번 읽힌다.
        tx.set(
          ref,
          {subscription: {nextMonthlyGrantAt: step.at}},
          {merge: true}
        );
        return {added: 0, more: false};
      }

      const full = grantForTier(step.tier, grants);
      const key = monthlyGrantKey(step.tier, step.periodEnd, step.index);
      const wallet = await readWallet(tx, uid);
      const already = await ledgerExists(tx, wallet, key);
      const added = !already && full > 0 ? full : 0;
      if (added > 0) {
        writeWallet(
          tx,
          wallet,
          {subParrots: full},
          {
            key,
            reason: "sub_grant",
            meta: {
              tier: step.tier,
              periodEnd: step.periodEnd,
              full,
              month: step.index,
            },
          }
        );
      }
      tx.set(
        ref,
        {
          subscription: {
            nextMonthIndex: step.next?.index ?? null,
            nextMonthlyGrantAt: step.next?.at ?? null,
            ...(added > 0 ?
              {grantedAmount: full, grantedPeriodEnd: step.periodEnd} :
              {}),
          },
        },
        {merge: true}
      );
      return {added, more: step.next !== null && step.next.at <= nowMs};
    });
    total += result.added;
    if (!result.more) break;
  }
  return total;
}

/** 예약 함수 한 번의 결과. 로그에 남긴다. */
export interface MonthlyRunResult {
  users: number;
  parrots: number;
  failed: number;
}

/**
 * 다음 지급 시각이 지난 사람을 찾아 밀린 달 몫을 준다.
 *
 * nextMonthlyGrantAt 하나로만 찾는다(범위 + 같은 칸 정렬). 복합 색인이
 * 필요 없다. 상태 거르기(끝난 구독 등)는 사람마다 트랜잭션 안에서 한다.
 *
 * @param {number} nowMs 지금 시각
 * @return {Promise<MonthlyRunResult>} 본 사람 수, 넣은 패롯, 실패 수
 */
export async function runMonthlyGrants(
  nowMs: number
): Promise<MonthlyRunResult> {
  const db = admin.firestore();
  const grants = await loadGrants();
  const result: MonthlyRunResult = {users: 0, parrots: 0, failed: 0};
  let cursor: FirebaseFirestore.QueryDocumentSnapshot | undefined;
  for (;;) {
    let query = db
      .collection("users")
      .where(DUE_FIELD, "<=", nowMs)
      .orderBy(DUE_FIELD)
      .limit(PAGE_SIZE);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    for (const doc of page.docs) {
      result.users++;
      try {
        result.parrots += await grantDueMonthlyParrots(doc.id, nowMs, grants);
      } catch (error) {
        // 한 사람이 실패해도 나머지는 계속 준다. 다음 차례에 다시 본다.
        result.failed++;
        console.error(`[Subscription][Monthly] failed uid=${doc.id}`, error);
      }
    }
    if (page.size < PAGE_SIZE) break;
    cursor = page.docs[page.docs.length - 1];
  }
  return result;
}

/**
 * 연간(여러 달짜리) 구독의 1번째 달부터를 그 달이 되면 준다.
 *
 * 한 시간마다 돈다. 하루에 한 번이면 그달 몫이 최대 하루 늦게 들어오고,
 * 그 사이 단계를 올리면 차액 계산이 지난달 몫을 기준으로 해서 덜 받는다
 * (웹훅도 처리 전에 이 사람 몫을 먼저 돌리지만 겹치는 틈을 줄인다).
 * 지급할 사람이 없으면 빈 조회 한 번(읽기 1회)으로 끝난다.
 */
export const grantMonthlySubscriptionParrots = onSchedule(
  {
    schedule: "every 60 minutes",
    timeZone: "Asia/Seoul",
    // index.ts가 코드 전체(genkit, TTS 등)를 함께 불러와서 기본 256MiB로는 모자란다.
    memory: "512MiB",
    timeoutSeconds: 300,
  },
  async () => {
    const result = await runMonthlyGrants(Date.now());
    console.log(
      `[Subscription][Monthly] users=${result.users} ` +
        `parrots=${result.parrots} failed=${result.failed}`
    );
  }
);
