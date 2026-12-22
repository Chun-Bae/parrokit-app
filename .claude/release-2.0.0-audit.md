# 2.0.0(+139) 심사 전 점검 (2026-12-15, 작업 트리 기준)

고친 것과 배포 순서: `.claude/deploy-2.0-fixes.md`

에이전트 점검 + 내가 다시 확인한 것(✔). 이미 해결된 것은 [해결]로 표시.

## 심사 반려 위험
- **A1. [고침 12-15, 배포 전] 1.2 사용자 콘텐츠**
  - 공유 문장 상세에 신고·차단이 없다(`sentence_collection_preview.dart:406` openCommunityDetails). 규칙도 신고 대상이 글·댓글뿐이다(`firestore.rules:382`).
  - 가입·글쓰기 전에 약관 동의가 없다.
  - 게시 전 금칙어 거르기가 없다.
  - 신고가 와도 운영자 알림이 없다(`firestore.rules:395`).
- **A2. [고침 12-15, 배포 전 · Apple 토큰 회수는 남음] 5.1.1(v) 탈퇴가 일부만 지운다**
  - 남는 것: 최상위 `sentences`·`words`·`posts`, 남의 글에 단 `comments`, `posts/*/voters/{uid}`, `reports`, R2 `users/{uid}/posts/`·`profile_*`(`userObjects.ts:15-18`).
  - 탈퇴 창은 '모든 데이터가 지워지고'라고 적는다(`delete_account_section.dart:18`).
  - Apple 토큰 철회 없음. 구독 해지 안내 없음.
- A3. [해결] 개인정보 처리방침 URL
  - ASC는 12-15에 Notion 현행판으로 바꿨다.
  - 공개 사이트 `/privacy`는 아직 옛 판이다. 배포가 안 됐기 때문.
- A4. [해결에 가까움] ATT
  - ASC App Privacy는 12-15에 '추적 없음'으로 게시했다.
  - 쓰지 않는 `advertising_id`(`pubspec.yaml:114`)는 지우면 더 안전하다.
- A5. [해결] 구독 8개
  - 심사 스크린샷을 올렸고 초안 제출에 묶었다(12-15).

## 출시 뒤 피해
- **B1. [고침 12-15, 배포 전 — 매달 지급] ✔ 연간 구독자 패롯이 1년에 한 번** — 지급 키는 tier+periodEnd다(`subscriptionGrant.ts:51-56`).
  - 화면 글귀는 '매달'이다: `subscription_texts.dart:27,63,114,123,188`
  - 고치는 길: 연간 구독자에게 매달 지급하는 예약 함수를 만들거나, 글귀를 바꾼다(사용자 결정).
- **B2. [고침 12-15, 배포 전] ✔ 로그인한 누구나 남의 users 문서를 읽는다**
  - `firestore.rules:39`의 `allow read: if request.auth != null`
  - 그 문서에 `email`(`firebase_user_service.dart:51`)과 fcmTokens가 있다.
- B3. 결제는 됐는데 패롯이 안 들어올 수 있다
  - 서버가 `$RCAnonymousID`로 들어온 구매를 버린다(`coinGrant.ts:66`).
  - 앱은 로그인할 때 `Purchases.logIn`을 기다리지 않는다(`user_provider.dart:127`).
- B4. 구독 상태가 어긋난다
  - TRANSFER 이벤트를 버린다(`subscriptionEvent.ts:152-154`).
  - 탈퇴 뒤 RENEWAL이 users 문서를 다시 만든다(`:310-324`).
- **B5. [고침 12-15, .env] ✔ 안드로이드 출시본 결제가 막힌다** — `.env` 키 이름이 `REVENUECAT_ANDORID_API_KEY`(오타)인데 코드는 `REVENUECAT_ANDROID_API_KEY`를 찾는다(`revenuecat_step.dart:18`).

## 문제 없음
- 탈퇴 입구가 있다(더보기 맨 아래).
- Apple 로그인이 있다.
- Paywall에 단계·가격·약관·개인정보·복원이 있다.
- 글·댓글에는 신고·차단이 있다.
- Info.plist 권한 문구가 맞고, ITSAppUsesNonExemptEncryption=false다.
- release 분기는 실제 광고 ID를 쓰고, 테스트 키는 kDebugMode에서만 쓴다.
- 꺼 둔 영상 스튜디오는 화면에 안 나온다.

## 확인 못 함
- Notion 약관에 무관용 조항이 있는지.
- `REVENUECAT_WEBHOOK_SECRET` 설정.
- iPad 화면.
