// 연간 구독자가 실제 지갑에서 매달 받는지(출시 뒤 B1). 웹훅과 예약 함수를
// 그대로 돌린다. Firestore 에뮬레이터 위에서 돈다.
//
// 실행: functions에서
// `npm run build && firebase --project=demo-parrokit emulators:exec --only firestore "node --test test/subscriptionMonthlyFlow.test.mjs"`
//
// 웹훅 안의 '밀린 달 먼저 주기'는 실제 시계(Date.now())를 본다. 그래서 대부분의
// 시나리오는 기간을 지금보다 뒤에 두어 실제 시계가 끼어들지 않게 하고, 그
// 동작을 보는 시나리오만 지금 기준으로 과거에 둔다.
import {test, beforeEach} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";

// 웹훅이 비밀값이 없으면 거절한다. 테스트용 값을 넣는다.
process.env.REVENUECAT_WEBHOOK_SECRET = "test-secret";

const require = createRequire(import.meta.url);
const admin = require("firebase-admin");
admin.initializeApp({projectId: "demo-parrokit"});
const db = admin.firestore();
const {
  onSubscriptionEvent,
  LIGHT_ENTITLEMENT,
  PRO_ENTITLEMENT,
} = require("../lib/subscriptionEvent.js");
const {
  runMonthlyGrants,
  grantDueMonthlyParrots,
  addMonthsKst,
  grantMonthlySubscriptionParrots,
} = require("../lib/subscriptionMonthly.js");

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const UID = "uid-annual";

const user = () => db.collection("users").doc(UID);
const subParrots = async () => (await user().get()).data()?.subParrots ?? 0;
const subscription = async () => (await user().get()).data()?.subscription;
const ledger = async () =>
  (await user().collection("wallet_ledger").get()).docs.map((d) => d.id).sort();

/** 웹훅에 이벤트 하나를 보낸다. */
async function send(over) {
  const req = {
    method: "POST",
    headers: {authorization: "test-secret"},
    body: {
      event: {
        app_user_id: UID,
        store: "APP_STORE",
        entitlement_ids: [LIGHT_ENTITLEMENT],
        ...over,
      },
    },
    get(name) {
      return this.headers[name.toLowerCase()];
    },
  };
  const res = {
    statusCode: 200,
    body: undefined,
    headersSent: false,
    status(code) {
      this.statusCode = code;
      return this;
    },
    send(body) {
      this.body = body;
      this.headersSent = true;
      return this;
    },
  };
  await onSubscriptionEvent(req, res);
  assert.equal(res.statusCode, 200, `${over.type}: ${res.body}`);
  return res;
}

/** 연간 구매. start부터 12달. */
const buyAnnual = (start, over = {}) =>
  send({
    id: `buy-${start}`,
    type: "INITIAL_PURCHASE",
    product_id: "sub_light_yearly",
    purchased_at_ms: start,
    expiration_at_ms: addMonthsKst(start, 12),
    event_timestamp_ms: start,
    ...over,
  });

/** 지금보다 이틀 뒤에 시작하는 기간. 실제 시계의 밀린 달 주기가 끼어들지 않는다. */
const futureStart = () => Math.trunc(Date.now() / 1000) * 1000 + 2 * DAY;

beforeEach(async () => {
  const response = await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-parrokit/databases/(default)/documents`,
    {method: "DELETE"}
  );
  assert.ok(response.ok);
});

test("연간을 사면 0번째 달은 한 번만 들어온다", async () => {
  const start = futureStart();
  const end = addMonthsKst(start, 12);
  await buyAnnual(start);
  await buyAnnual(start); // RevenueCat 재전송(같은 이벤트 id)
  await buyAnnual(start, {id: "buy-other-id"}); // 같은 기간의 다른 이벤트

  assert.equal(await subParrots(), 100);
  assert.deepEqual(await ledger(), [`sub_grant_light_${end}`]);
  const sub = await subscription();
  assert.equal(sub.periodMonths, 12);
  assert.equal(sub.monthlyAnchor, start);
  assert.equal(sub.nextMonthIndex, 1);
  assert.equal(sub.nextMonthlyGrantAt, addMonthsKst(start, 1));

  // 그 달이 되기 전에는 예약 함수가 아무것도 주지 않는다.
  await runMonthlyGrants(start + HOUR);
  await grantMonthlySubscriptionParrots.run({});
  assert.equal(await subParrots(), 100);
});

test("예약 함수가 1..11번째 달을 한 번씩 주고, 기간이 끝나면 멈춘다", async () => {
  const start = futureStart();
  const end = addMonthsKst(start, 12);
  await buyAnnual(start);

  for (let k = 1; k <= 11; k++) {
    const at = addMonthsKst(start, k);
    await runMonthlyGrants(at - 60_000);
    assert.equal(await subParrots(), 100 * k, `${k}번째 달 1분 전`);
    await runMonthlyGrants(at);
    assert.equal(await subParrots(), 100 * (k + 1), `${k}번째 달`);
    // 다시 돌려도(다음 시각, 같은 시각, 직접 호출) 더 들어오지 않는다.
    await runMonthlyGrants(at + HOUR);
    await runMonthlyGrants(at);
    assert.equal(await grantDueMonthlyParrots(UID, at + DAY), 0);
    assert.equal(await subParrots(), 100 * (k + 1), `${k}번째 달 다시 돌림`);
  }

  const keys = await ledger();
  assert.equal(keys.length, 12);
  assert.ok(keys.includes(`sub_grant_light_${end}`));
  for (let k = 1; k <= 11; k++) {
    assert.ok(keys.includes(`sub_grant_light_${end}_m${k}`), `m${k}`);
  }
  assert.equal((await subscription()).nextMonthlyGrantAt, null);

  // 기간 끝 직전·뒤·한참 뒤에 돌아도 더 없다.
  await runMonthlyGrants(end - 60_000);
  await runMonthlyGrants(end + DAY);
  await runMonthlyGrants(addMonthsKst(start, 13));
  assert.equal(await subParrots(), 1200);
});

test("예약 함수가 멈춰 있었으면 밀린 달을 한 번에, 한 번씩만 채운다", async () => {
  const start = futureStart();
  await buyAnnual(start);

  await runMonthlyGrants(addMonthsKst(start, 5) + HOUR);
  assert.equal(await subParrots(), 600);
  await runMonthlyGrants(addMonthsKst(start, 5) + 2 * HOUR);
  assert.equal(await subParrots(), 600);
  assert.equal((await subscription()).nextMonthIndex, 6);
});

test("지급은 됐는데 일정이 안 옮겨졌어도 두 번 주지 않는다", async () => {
  const start = futureStart();
  await buyAnnual(start);
  await runMonthlyGrants(addMonthsKst(start, 1));
  assert.equal(await subParrots(), 200);

  // 1번째 달을 준 뒤 일정이 뒤로 돌아갔다고 친다.
  await user().set(
    {subscription: {nextMonthIndex: 1, nextMonthlyGrantAt: addMonthsKst(start, 1)}},
    {merge: true}
  );
  await runMonthlyGrants(addMonthsKst(start, 1) + HOUR);
  assert.equal(await subParrots(), 200);
  assert.equal((await subscription()).nextMonthIndex, 2);
});

test("환불하면 남은 구독 패롯이 사라지고 다음 달도 없다", async () => {
  const start = futureStart();
  await buyAnnual(start);
  await runMonthlyGrants(addMonthsKst(start, 2));
  assert.equal(await subParrots(), 300);

  await send({
    id: "refund-1",
    type: "REFUND",
    product_id: "sub_light_yearly",
    purchased_at_ms: start,
    expiration_at_ms: addMonthsKst(start, 2) + DAY,
    event_timestamp_ms: addMonthsKst(start, 2) + DAY,
  });
  assert.equal(await subParrots(), 0);
  const sub = await subscription();
  assert.equal(sub.status, "expired");
  assert.equal(sub.nextMonthlyGrantAt, null);

  await runMonthlyGrants(addMonthsKst(start, 3));
  await runMonthlyGrants(addMonthsKst(start, 11));
  assert.equal(await subParrots(), 0);
  assert.ok(!(await ledger()).some((k) => k.endsWith("_m3")));
});

test("해지를 예약해도 기간 끝까지 매달 받고, 만료되면 멈춘다", async () => {
  const start = futureStart();
  const end = addMonthsKst(start, 12);
  await buyAnnual(start);
  await runMonthlyGrants(addMonthsKst(start, 1));

  await send({
    id: "cancel-1",
    type: "CANCELLATION",
    product_id: "sub_light_yearly",
    purchased_at_ms: start,
    expiration_at_ms: end,
    event_timestamp_ms: addMonthsKst(start, 1) + DAY,
  });
  const sub = await subscription();
  assert.equal(sub.status, "canceled");
  assert.equal(sub.nextMonthIndex, 2, "해지 예약이 일정을 되돌리지 않는다");

  for (let k = 2; k <= 11; k++) await runMonthlyGrants(addMonthsKst(start, k));
  assert.equal(await subParrots(), 1200);

  await send({
    id: "expire-1",
    type: "EXPIRATION",
    product_id: "sub_light_yearly",
    purchased_at_ms: start,
    expiration_at_ms: end,
    event_timestamp_ms: end + 60_000,
  });
  assert.equal(await subParrots(), 0);
  await runMonthlyGrants(addMonthsKst(start, 13));
  assert.equal(await subParrots(), 0);
});

test("월간 구독자는 고치기 전과 똑같다", async () => {
  const start = futureStart();
  const end1 = addMonthsKst(start, 1);
  const end2 = addMonthsKst(start, 2);
  await send({
    id: "m-buy",
    type: "INITIAL_PURCHASE",
    product_id: "sub_light_monthly",
    purchased_at_ms: start,
    expiration_at_ms: end1,
    event_timestamp_ms: start,
  });
  assert.equal(await subParrots(), 100);
  const sub = await subscription();
  assert.equal(sub.periodMonths, 1);
  assert.equal(sub.nextMonthlyGrantAt, null);

  await runMonthlyGrants(start + 15 * DAY);
  await runMonthlyGrants(end1 - HOUR);
  assert.equal(await subParrots(), 100, "예약 함수는 월간을 건드리지 않는다");

  await send({
    id: "m-renew",
    type: "RENEWAL",
    product_id: "sub_light_monthly",
    purchased_at_ms: end1,
    expiration_at_ms: end2,
    event_timestamp_ms: end1,
  });
  assert.equal(await subParrots(), 200);
  assert.deepEqual(
    await ledger(),
    [`sub_grant_light_${end1}`, `sub_grant_light_${end2}`].sort(),
    "장부 키도 전과 같다"
  );
  await runMonthlyGrants(end1 + 20 * DAY);
  assert.equal(await subParrots(), 200);
});

test("연간 중에 단계를 올리면 그달은 차액만, 다음 달부터 새 단계로", async () => {
  const start = futureStart();
  const end = addMonthsKst(start, 12);
  await buyAnnual(start);
  await runMonthlyGrants(addMonthsKst(start, 2));
  assert.equal(await subParrots(), 300);

  // 2번째 달 열흘째에 연간 프로로 올린다. 스토어가 새 기간을 시작한다.
  const up = addMonthsKst(start, 2) + 10 * DAY;
  const upEnd = addMonthsKst(up, 12);
  await send({
    id: "upgrade-1",
    type: "PRODUCT_CHANGE",
    entitlement_ids: [PRO_ENTITLEMENT],
    product_id: "sub_pro_yearly",
    purchased_at_ms: up,
    expiration_at_ms: upEnd,
    event_timestamp_ms: up,
  });
  assert.equal(await subParrots(), 600, "그달은 400 - 100 = 300만 더한다");

  // 옛 일정의 3번째 달(새 기간의 1번째 달보다 이르다)은 오지 않는다.
  await runMonthlyGrants(addMonthsKst(start, 3));
  assert.equal(await subParrots(), 600);
  assert.ok(!(await ledger()).includes(`sub_grant_light_${end}_m3`));

  await runMonthlyGrants(addMonthsKst(up, 1));
  assert.equal(await subParrots(), 1000);
  assert.ok((await ledger()).includes(`sub_grant_pro_${upEnd}_m1`));
});

test("그달 몫을 받기 전에 단계를 올려도 옛 단계 몫을 먼저 주고 차액을 준다", async () => {
  // 실제 시계를 쓰는 시나리오. 3번째 달이 한 시간 전에 시작했는데 예약
  // 함수가 아직 안 돌았다. 그때 웹훅이 업그레이드를 받는다.
  const now = Date.now();
  const start = addMonthsKst(now, -3) - HOUR;
  const end = addMonthsKst(start, 12);
  await buyAnnual(start);
  await runMonthlyGrants(addMonthsKst(start, 2) + 60_000);
  assert.equal(await subParrots(), 300);

  const upEnd = addMonthsKst(now, 12);
  await send({
    id: "upgrade-race",
    type: "PRODUCT_CHANGE",
    entitlement_ids: [PRO_ENTITLEMENT],
    product_id: "sub_pro_yearly",
    purchased_at_ms: now,
    expiration_at_ms: upEnd,
    event_timestamp_ms: now,
  });
  // 3번째 달 라이트 100을 먼저 받고, 그 위에 프로 차액 300.
  assert.equal(await subParrots(), 700);
  const keys = await ledger();
  assert.ok(keys.includes(`sub_grant_light_${end}_m3`));
  assert.ok(keys.includes(`sub_grant_pro_${upEnd}`));
});

test("이 수정 전에 연간을 산 사람은 다음 이벤트 뒤 못 받은 달을 채운다", async () => {
  const start = futureStart();
  const end = addMonthsKst(start, 12);
  // 옛 함수가 남긴 모양: 0번째 달만 받았고 일정 칸이 없다.
  await user().set({
    subParrots: 100,
    subscription: {
      tier: "light",
      status: "active",
      periodEnd: end,
      store: "APP_STORE",
      lastEventId: "old-buy",
      lastEventAtMs: start,
      grantedAmount: 100,
      grantedPeriodEnd: end,
    },
  });
  await user()
    .collection("wallet_ledger")
    .doc(`sub_grant_light_${end}`)
    .set({subParrots: 100, reason: "sub_grant"});

  const cancelAt = start + 100 * DAY;
  await send({
    id: "old-cancel",
    type: "CANCELLATION",
    product_id: "sub_light_yearly",
    purchased_at_ms: start,
    expiration_at_ms: end,
    event_timestamp_ms: cancelAt,
  });
  assert.equal(await subParrots(), 100, "0번째 달을 또 주지 않는다");

  await runMonthlyGrants(cancelAt);
  assert.equal(await subParrots(), 400, "1~3번째 달을 채운다");
  await runMonthlyGrants(cancelAt + HOUR);
  assert.equal(await subParrots(), 400);
});

// 애플은 기간이 시작하기 최대 24시간 전에 갱신을 결제한다(RevenueCat 문서).
// 전에는 이벤트 시각이 이전 기간 끝보다 일러서 같은 단계 갱신이 '기간 중
// 업그레이드'로 읽혔고 그달 몫이 0이었다. 월간도 같았다.
test("일찍 결제한 월간 갱신도 그달 몫을 한 번 받는다", async () => {
  const start = futureStart();
  const end1 = addMonthsKst(start, 1);
  const end2 = addMonthsKst(start, 2);
  await send({
    id: "e-buy",
    type: "INITIAL_PURCHASE",
    product_id: "sub_light_monthly",
    purchased_at_ms: start,
    expiration_at_ms: end1,
    event_timestamp_ms: start,
  });
  const renewal = {
    id: "e-renew",
    type: "RENEWAL",
    product_id: "sub_light_monthly",
    purchased_at_ms: end1,
    expiration_at_ms: end2,
    event_timestamp_ms: end1 - 12 * HOUR,
  };
  await send(renewal);
  assert.equal(await subParrots(), 200);
  await send(renewal); // 재전송
  await send({...renewal, id: "e-renew-2", type: "UNCANCELLATION"});
  assert.equal(await subParrots(), 200);
  assert.deepEqual(
    await ledger(),
    [`sub_grant_light_${end1}`, `sub_grant_light_${end2}`].sort()
  );
});

test("월간 중에 단계를 올리면 여전히 차액만, 다시 와도 한 번", async () => {
  const start = futureStart();
  const end1 = addMonthsKst(start, 1);
  await send({
    id: "u-buy",
    type: "INITIAL_PURCHASE",
    product_id: "sub_light_monthly",
    purchased_at_ms: start,
    expiration_at_ms: end1,
    event_timestamp_ms: start,
  });
  const up = start + 10 * DAY;
  const upgrade = {
    id: "u-up",
    type: "PRODUCT_CHANGE",
    entitlement_ids: [PRO_ENTITLEMENT],
    product_id: "sub_pro_monthly",
    purchased_at_ms: up,
    expiration_at_ms: addMonthsKst(up, 1),
    event_timestamp_ms: up,
  };
  await send(upgrade);
  assert.equal(await subParrots(), 400, "100 + (400 - 100)");
  await send(upgrade);
  assert.equal(await subParrots(), 400);
  assert.equal((await subscription()).nextMonthlyGrantAt, null);
});
