/**
 * 신고가 들어오면 운영자에게 푸시로 알린다(앱 심사 대응, 가이드라인 1.2).
 *
 * 전에는 신고가 `reports`에 남기만 했다(firestore.rules의 reports 주석:
 * '운영자는 콘솔에서 본다'). 콘솔을 열어 보기 전까지 아무도 몰랐다. 애플은
 * 신고된 글과 사람에게 **제때(24시간 안에)** 손을 쓰라고 요구한다. 그러려면
 * 들어온 순간 알아야 한다.
 *
 * 받을 사람은 `OPERATOR_UIDS`(쉼표로 나눈 uid)다. 비어 있으면 보내지 않고
 * 로그만 남긴다 - 값을 안 넣고 배포해도 신고 쓰기는 그대로 된다.
 * 넣는 곳: `functions/.env.parrokit-45126`의 `OPERATOR_UIDS=uid1,uid2`.
 *
 * 글과 판단은 reportAlert.ts에 있다(Firebase 없이 시험한다).
 */

import {onDocumentCreated} from "firebase-functions/v2/firestore";
import {defineString} from "firebase-functions/params";
import {sendPushToUser} from "./communityNotifications";
import {buildReportAlert, parseOperatorUids} from "./reportAlert";

// 기본값을 둔다. 없으면 배포할 때 값을 물어 배포가 멈춘다.
const operatorUids = defineString("OPERATOR_UIDS", {default: ""});

export const onReportCreated = onDocumentCreated(
  "reports/{reportId}",
  async (event) => {
    const reportId = event.params.reportId;
    const report = (event.data?.data() ?? {}) as Record<string, unknown>;
    const uids = parseOperatorUids(operatorUids.value());
    if (uids.length === 0) {
      console.log(
        `[신고] ${reportId} (${String(report.targetType ?? "")}): ` +
          "OPERATOR_UIDS가 비어 알리지 않는다"
      );
      return;
    }
    const alert = buildReportAlert(reportId, report);
    await Promise.all(uids.map((uid) => sendPushToUser(uid, alert)));
    console.log(`[신고] ${reportId}: 운영자 ${uids.length}명에게 알림`);
  }
);
