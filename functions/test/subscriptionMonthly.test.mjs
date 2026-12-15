// 연간 구독자에게 구독 패롯을 매달 주는 일정을 어떻게 짜는지(출시 뒤 B1).
//
// 전에는 지급 키가 단계+기간 끝이라 연간 구독자가 1년에 한 번만 받았다.
// 여기서는 에뮬레이터 없이 계산만 본다. 실제 지갑 흐름은
// subscriptionMonthlyFlow.test.mjs가 본다.
//
// 실행: functions에서 `npm run build && node --test test/subscriptionMonthly.test.mjs`
import {test} from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";

const require = createRequire(import.meta.url);
const {
  periodMonthsFor,
  addMonthsKst,
  monthDueAt,
  monthlyGrantKey,
  firstMonthAfter,
  scheduleFieldsFor,
  monthlyStepFor,
  PERIOD_TAIL_GUARD_MS,
  grantMonthlySubscriptionParrots,
} = require("../lib/subscriptionMonthly.js");
const {grantKey} = require("../lib/subscriptionGrant.js");
const {subscriptionFromEvent, LIGHT_ENTITLEMENT} = require(
  "../lib/subscriptionEvent.js"
);

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const KST = 9 * HOUR;
/** 한국 시각으로 적은 날짜를 ms로. month는 1부터. */
const kst = (y, month, d, h = 10) => Date.UTC(y, month - 1, d, h) - KST;

// 2027-01-15 10:00 KST에 연간을 샀다.
const START = kst(2027, 1, 15);
const END = kst(2028, 1, 15);

test("기간 길이로 몇 달짜리인지 정한다", () => {
  assert.equal(periodMonthsFor(START, kst(2027, 2, 15), ""), 1, "월간 31일");
  assert.equal(
    periodMonthsFor(kst(2027, 2, 1), kst(2027, 3, 1), ""),
    1,
    "2월 월간 28일"
  );
  assert.equal(periodMonthsFor(START, END, ""), 12, "연간 365일");
  assert.equal(
    periodMonthsFor(kst(2028, 1, 15), kst(2029, 1, 15), ""),
    12,
    "윤년이 낀 연간 366일"
  );
  assert.equal(periodMonthsFor(START, START + 7 * DAY, ""), 1, "무료 체험");
  assert.equal(
    periodMonthsFor(START, START + HOUR, "sub_light_yearly"),
    1,
    "샌드박스 연간은 1시간이라 월간처럼 다룬다"
  );
  assert.equal(periodMonthsFor(START, START + 45 * DAY, ""), 1);
  assert.equal(
    periodMonthsFor(START, START + 3 * 365 * DAY, ""),
    12,
    "아무리 길어도 12달까지"
  );
});

test("시작 시각이 없을 때만 상품 이름을 본다", () => {
  assert.equal(periodMonthsFor(null, END, "sub_light_yearly"), 12);
  assert.equal(periodMonthsFor(null, END, "sub_max_annual"), 12);
  assert.equal(periodMonthsFor(null, END, "sub_light_monthly"), 1);
  assert.equal(periodMonthsFor(null, END, ""), 1, "모르면 덜 주는 쪽");
  assert.equal(
    periodMonthsFor(END, START, "sub_pro_yearly"),
    12,
    "시작이 끝보다 늦으면 믿지 않는다"
  );
  assert.equal(periodMonthsFor(START, null, "sub_pro_yearly"), 1);
});

test("달 넘기기는 한국 시각으로, 없는 날은 그달 마지막 날로", () => {
  const jan31 = kst(2027, 1, 31);
  assert.equal(addMonthsKst(jan31, 1), kst(2027, 2, 28));
  assert.equal(addMonthsKst(jan31, 2), kst(2027, 3, 31), "2월에 당긴 것이 번지지 않는다");
  assert.equal(addMonthsKst(kst(2028, 1, 31), 1), kst(2028, 2, 29), "윤년");
  assert.equal(addMonthsKst(jan31, 12), kst(2028, 1, 31));
  assert.equal(addMonthsKst(kst(2028, 1, 31), -12), jan31);
  assert.equal(addMonthsKst(kst(2027, 11, 30), 3), kst(2028, 2, 29));

  // 1월 31일 아침 8시(KST)는 UTC로 1월 30일이다. UTC로 세면 2월 28일 23시
  // UTC, 즉 한국 3월 1일이 된다. 한국 날짜로 2월 28일이어야 한다.
  const morning = kst(2027, 1, 31, 8);
  assert.equal(addMonthsKst(morning, 1), kst(2027, 2, 28, 8));
});

test("연간의 달은 매달 같은 날에 시작하고 모두 기간 안이다", () => {
  for (let k = 1; k < 12; k++) {
    const at = monthDueAt(START, k);
    assert.equal(new Date(at + KST).getUTCDate(), 15, `${k}번째 달`);
    assert.ok(at < END - PERIOD_TAIL_GUARD_MS);
  }
  assert.equal(monthDueAt(START, 12), END, "12번째 달은 다음 기간의 0번째 달");
});

test("0번째 달 키는 웹훅이 쓰던 키 그대로, 나머지는 달 번호를 붙인다", () => {
  assert.equal(monthlyGrantKey("light", END, 0), grantKey("light", END));
  assert.equal(monthlyGrantKey("light", END, 0), `sub_grant_light_${END}`);
  assert.equal(monthlyGrantKey("light", END, 3), `sub_grant_light_${END}_m3`);
  assert.notEqual(
    monthlyGrantKey("light", END, 3),
    monthlyGrantKey("pro", END, 3)
  );
});

test("기준 시각 뒤에 처음 시작하는 달을 찾는다", () => {
  assert.deepEqual(firstMonthAfter(START, 12, END, START), {
    index: 1,
    at: monthDueAt(START, 1),
  });
  assert.deepEqual(firstMonthAfter(START, 12, END, START + 100 * DAY), {
    index: 4,
    at: monthDueAt(START, 4),
  });
  assert.equal(
    firstMonthAfter(START, 12, END, monthDueAt(START, 11)),
    null,
    "마지막 달 뒤로는 없다"
  );
  assert.equal(firstMonthAfter(START, 1, END, START), null, "월간은 없다");
});

const state = (over = {}) => ({
  uid: "uid-1",
  tier: "light",
  status: "active",
  periodEnd: END,
  periodStart: START,
  productId: "sub_light_yearly",
  store: "APP_STORE",
  eventId: "evt-1",
  eventAtMs: START,
  ...over,
});

test("연간을 사면 1번째 달부터 일정을 잡는다", () => {
  assert.deepEqual(scheduleFieldsFor(undefined, state()), {
    periodMonths: 12,
    monthlyAnchor: START,
    nextMonthIndex: 1,
    nextMonthlyGrantAt: monthDueAt(START, 1),
  });
});

test("월간은 일정이 없다(고치기 전과 같다)", () => {
  const monthly = state({
    periodEnd: kst(2027, 2, 15),
    productId: "sub_light_monthly",
  });
  assert.deepEqual(scheduleFieldsFor(undefined, monthly), {
    periodMonths: 1,
    monthlyAnchor: null,
    nextMonthIndex: null,
    nextMonthlyGrantAt: null,
  });
});

test("같은 기간의 이벤트(해지 예약 등)는 일정을 건드리지 않는다", () => {
  const saved = {
    tier: "light",
    periodEnd: END,
    periodMonths: 12,
    monthlyAnchor: START,
    nextMonthIndex: 5,
    nextMonthlyGrantAt: monthDueAt(START, 5),
  };
  const canceled = state({status: "canceled", eventAtMs: START + 130 * DAY});
  assert.equal(scheduleFieldsFor(saved, canceled), null);
  assert.equal(scheduleFieldsFor(saved, state({status: "grace"})), null);
});

test("끝나거나 환불되면 일정을 지운다", () => {
  const saved = {tier: "light", periodEnd: END, periodMonths: 12};
  const expired = state({tier: "free", status: "expired"});
  assert.deepEqual(scheduleFieldsFor(saved, expired), {
    periodMonths: 1,
    monthlyAnchor: null,
    nextMonthIndex: null,
    nextMonthlyGrantAt: null,
  });
  assert.equal(scheduleFieldsFor(saved, state({periodEnd: null})).nextMonthlyGrantAt, null);
});

test("기간 끝만 밀리거나 단계만 바뀌면 이미 지난 달을 다시 잡지 않는다", () => {
  const saved = {tier: "light", periodEnd: END, periodMonths: 12};
  // 100일째(4월 25일)에 기간 끝이 닷새 밀렸다. 4번째 달(5월 15일)부터.
  const extended = scheduleFieldsFor(
    saved,
    state({periodEnd: END + 5 * DAY, eventAtMs: START + 100 * DAY})
  );
  assert.equal(extended.nextMonthIndex, 4);
  assert.equal(extended.monthlyAnchor, START);

  const tierOnly = scheduleFieldsFor(
    saved,
    state({tier: "pro", eventAtMs: START + 100 * DAY})
  );
  assert.equal(tierOnly.nextMonthIndex, 4);
});

test("일정 칸이 없는 옛 연간 구독자는 1번째 달부터 채운다", () => {
  // 이 수정 전에 산 사람. 0번째 달만 받았고 _m 키는 한 번도 없었다.
  const saved = {tier: "light", periodEnd: END};
  const fields = scheduleFieldsFor(
    saved,
    state({status: "canceled", eventAtMs: START + 100 * DAY})
  );
  assert.equal(fields.nextMonthIndex, 1);
  assert.equal(fields.periodMonths, 12);
});

test("스토어가 기간 시작 전에 갱신을 보내도 1번째 달부터", () => {
  // 애플은 기간이 시작하기 최대 24시간 전에 결제한다.
  const early = scheduleFieldsFor(
    {tier: "light", periodEnd: START, periodMonths: 12},
    state({eventAtMs: START - 12 * HOUR})
  );
  assert.equal(early.nextMonthIndex, 1);
});

test("시작 시각이 없으면 기간 끝에서 12달을 거슬러 기준을 잡는다", () => {
  const fields = scheduleFieldsFor(undefined, state({periodStart: null}));
  assert.equal(fields.monthlyAnchor, START);
  assert.equal(fields.nextMonthIndex, 1);
});

const sub = (over = {}) => ({
  tier: "light",
  status: "active",
  periodEnd: END,
  periodMonths: 12,
  monthlyAnchor: START,
  nextMonthIndex: 1,
  nextMonthlyGrantAt: monthDueAt(START, 1),
  ...over,
});

test("그 달이 되기 전에는 아무것도 하지 않는다", () => {
  assert.deepEqual(monthlyStepFor(sub(), monthDueAt(START, 1) - 1), {
    kind: "none",
  });
});

test("그 달이 되면 주고 다음 달을 잡는다", () => {
  const at = monthDueAt(START, 1);
  assert.deepEqual(monthlyStepFor(sub(), at), {
    kind: "grant",
    tier: "light",
    periodEnd: END,
    index: 1,
    at,
    next: {index: 2, at: monthDueAt(START, 2)},
  });
  const last = monthlyStepFor(
    sub({nextMonthIndex: 11, nextMonthlyGrantAt: monthDueAt(START, 11)}),
    monthDueAt(START, 11) + HOUR
  );
  assert.equal(last.kind, "grant");
  assert.equal(last.next, null, "11번째 달 뒤로는 없다");
});

test("해지를 예약해도 기간 끝까지는 준다", () => {
  const step = monthlyStepFor(
    sub({status: "canceled"}),
    monthDueAt(START, 1)
  );
  assert.equal(step.kind, "grant");
});

test("끝난 구독·무료·기간이 지난 뒤에는 주지 않고 일정을 지운다", () => {
  const due = monthDueAt(START, 1);
  assert.equal(monthlyStepFor(sub({status: "expired"}), due).kind, "clear");
  assert.equal(monthlyStepFor(sub({tier: "free"}), due).kind, "clear");
  assert.equal(
    monthlyStepFor(
      sub({nextMonthIndex: 11, nextMonthlyGrantAt: monthDueAt(START, 11)}),
      END
    ).kind,
    "clear",
    "기간이 끝난 뒤에는 밀린 달도 주지 않는다"
  );
  assert.equal(
    monthlyStepFor(sub({nextMonthIndex: 12}), END + DAY).kind,
    "clear"
  );
});

test("기간 끝 바로 앞에 떨어지는 달은 주지 않는다", () => {
  // 우리 달 계산과 스토어의 기간 끝이 어긋나 마지막 달이 끝 사흘 전에
  // 떨어졌다. 곧 갱신의 0번째 달이 온다.
  const periodEnd = monthDueAt(START, 11) + 3 * DAY;
  const step = monthlyStepFor(
    sub({periodEnd, nextMonthIndex: 11, nextMonthlyGrantAt: monthDueAt(START, 11)}),
    monthDueAt(START, 11)
  );
  assert.equal(step.kind, "clear");
});

test("일정이 없으면 건드리지 않고, 어긋난 시각은 맞춘다", () => {
  assert.deepEqual(
    monthlyStepFor(sub({nextMonthlyGrantAt: null}), END),
    {kind: "none"}
  );
  assert.deepEqual(monthlyStepFor(undefined, END), {kind: "none"});
  // 저장된 시각이 실제 다음 달보다 이르다. 지금은 그 사이다.
  const now = monthDueAt(START, 1) - DAY;
  assert.deepEqual(
    monthlyStepFor(sub({nextMonthlyGrantAt: now - DAY}), now),
    {kind: "wait", at: monthDueAt(START, 1)}
  );
});

test("웹훅에서 기간 시작과 상품 id를 읽는다", () => {
  const body = {
    event: {
      id: "evt-1",
      app_user_id: "uid-1",
      type: "INITIAL_PURCHASE",
      entitlement_ids: [LIGHT_ENTITLEMENT],
      product_id: "sub_light_yearly",
      purchased_at_ms: START,
      expiration_at_ms: END,
      event_timestamp_ms: START,
      store: "APP_STORE",
    },
  };
  const parsed = subscriptionFromEvent(body);
  assert.equal(parsed.periodStart, START);
  assert.equal(parsed.productId, "sub_light_yearly");

  const bare = subscriptionFromEvent({
    event: {...body.event, purchased_at_ms: undefined, product_id: undefined},
  });
  assert.equal(bare.periodStart, null);
  assert.equal(bare.productId, "");
});

test("예약 함수는 한국 시각으로 한 시간마다 돈다", () => {
  const trigger = grantMonthlySubscriptionParrots.__endpoint.scheduleTrigger;
  assert.equal(trigger.schedule, "every 60 minutes");
  assert.equal(trigger.timeZone, "Asia/Seoul");
});
