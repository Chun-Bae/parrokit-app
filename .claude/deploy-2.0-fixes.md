# 2.0 출시 전 고친 것 — 배포 순서 (2026-12-15)

앱 저장소는 아직 커밋하지 않았다. 함수·규칙·색인은 사용자가 직접 배포한다(프로젝트 parrokit-45126).

## 고친 것

| 항목 | 내용 | 어디 |
|---|---|---|
| B5 | 안드로이드 RevenueCat 키 이름 오타(`ANDORID`→`ANDROID`) | `.env`(커밋 안 됨, 이 맥에만) |
| B1 | 연간 구독자도 매달 패롯(첫 달은 결제 때, 2~12달째는 매시간 예약 함수) + 애플이 갱신을 일찍 결제하면 패롯 0개이던 버그 + 연간에 틀린 '매달 결제' 안내 | `subscriptionMonthly.ts`(새), `subscriptionEvent.ts`, `subscriptionGrant.ts`, `subscription_texts.dart` |
| A2 | 탈퇴 때 글·남의 글 댓글·투표 기록·신고·공유 문장/단어·글 사진·프로필 사진까지 지움. 탈퇴 창에 '구독은 스토어에서 따로 해지해야 해요' | `accountContent.ts`(새), `accountDelete.ts`, `userObjects.ts`, `r2Orphans.ts`, `delete_account_section.dart`, `firestore.indexes.json`(새), `firebase.json` |
| B2 | 남의 users 문서(이메일·알림 토큰)를 못 읽게. 공개 이름·사진은 `profiles/{uid}`로(트리거가 옮김) | `firestore.rules`, `profileMirror.ts`(새), 앱 다섯 곳이 profiles를 읽게 |
| A1 | 공유 문장에 신고·차단, 첫 커뮤니티 글쓰기 전 약관 동의 창, 욕설 거르기, 신고 오면 운영자 푸시 | `reportNotify.ts`(새), `community_write_gate.dart`(새), `objectionable_text.dart`(새) 등 |

`functions/src/index.ts`에 `subscriptionMonthly`, `profileMirror`, `reportNotify`를 등록했다. `functions/.env.parrokit-45126`에 `OPERATOR_UIDS`(contentStudioAi.ts의 운영자 두 계정)를 넣었다.

검증: functions build OK·lint 오류 0, 단위 테스트 92개 통과(에뮬레이터 테스트는 에이전트가 306개 통과 보고), `flutter analyze` 문제 0, 커뮤니티+새 테스트 1149개 통과. 시뮬레이터에서 새 탈퇴 창과 공유 문장 '…'(차단·신고·닫기) 메뉴를 봤다(누르지 않음).

## 배포 순서

1. 색인 — 묻는 창에서 '파일에 없는 색인을 지울까요?'가 나오면 **No**.
   ```bash
   npx -y firebase-tools@latest deploy --only firestore:indexes --project parrokit-45126
   ```
2. 함수
   ```bash
   npx -y firebase-tools@latest deploy --only functions:deleteAccount,functions:cleanupOrphanUserObjects,functions:onSubscriptionEvent,functions:grantMonthlySubscriptionParrots,functions:mirrorPublicProfile,functions:onReportCreated --project parrokit-45126
   ```
3. 공개 프로필 채우기(트리거가 살아난 뒤). 먼저 보기만, 그다음 쓰기.
   ```bash
   cd functions && npm run build && node scripts/backfill_public_profiles.mjs
   ```
   ```bash
   cd functions && node scripts/backfill_public_profiles.mjs --apply
   ```
4. 규칙 — **새 앱(2.0)이 심사받기 전에** 올라가 있어야 공유 문장 신고·작성자 이름이 된다.
   ```bash
   npx -y firebase-tools@latest deploy --only firestore:rules --project parrokit-45126
   ```
   주의: 규칙이 올라가면 지금 스토어에 있는 1.0.5와 TestFlight ≤139는 남의 users 문서를 못 읽어 **커뮤니티 목록·차단이 안 된다**. 지금 커뮤니티 글은 시험 글뿐이라 피해는 작다.

## 남은 것

- Apple 로그인 토큰 회수(탈퇴 때): Firebase 콘솔 Apple 제공자에 Team ID·Key ID·.p8 키를 넣고, 앱 탈퇴 전에 `revokeTokenWithAuthorizationCode`를 부르는 코드 + 실기기 확인이 필요. 안 함.
- 약관 동의 창·욕설 거르기 실제 화면은 서버에 글을 올려야 떠서 시뮬레이터로 끝까지 누르지 않았다.
- ~~지원 사이트 배포~~ 12-16 PR #2·#3으로 조직 main에 올라가 `/privacy`가 현행판이다. 그 뒤 작은 손질(그림 크기·robots·옛 약관 굵기)은 아직 작업 트리에만 있다(푸시는 자동 승인 검사가 막음).
- ~~Google Play 설명~~ 12-16 밤에 넣고 저장했다(게시 개요에서 대기, 아래 Play 절).
- RevenueCat 페이월 글(대시보드): '예문 하루 30개'→'번', '뜻·발음 채우기'→'뜻·발음·원문'.

## 연령 등급 (2026-12-16)

새 질문지에 정직하게 답해 **16+**로 저장했다(전 4+). 답: 광고 예, 사용자 콘텐츠 예, 소셜 미디어 예(13세 미만 차단 없음), 웹 무제한 **예**, 위치 공유·메시지·보호자 제어·나이 확인 아니요, 성숙한 주제·의료·성·폭력·도박·뽑기 없음, 경쟁(질문 현상금) 가끔.

- 16+의 까닭은 **웹 무제한** 하나다. 단어 추가의 '구글 검색'이 앱 안 브라우저(WebDocumentScreen)를 이동 제한 없이 연다. 이것만 '아니요'면 13+(소셜 미디어 때문)로 계산됐다.
- 다음 업데이트 거리: WebDocumentScreen에 NavigationDelegate.onNavigationRequest로 허용 주소(약관 Notion, *.dict.naver.com, google 검색 결과 쪽)만 앱 안에서 열고 나머지는 Safari로 넘긴 뒤, 질문지의 웹 무제한을 '아니요'로 바꿔 13+로 내린다.

## Google Play (2026-12-16 밤, 'Bu11' 계정)

관리형 게시가 켜져 있어 아래 저장분은 **게시 개요에 쌓여만 있다**. 2.0 AAB를 올린 뒤 게시 개요에서 한꺼번에 '검토를 위해 전송'한다.

- 콘텐츠 등급 새 설문 저장: 사용자 상호작용 예(차단·신고·조정 있음, 친구 제한 없음), 온라인 콘텐츠 예(생성형 AI·검색), 디지털 상품 구매 예, 교육용 예, 나머지 아니요. 결과는 그대로 **전체이용가/PEGI 3/만 3세 이상** + '사용자 상호작용·앱에서 바로 구매' 표시.
- 데이터 보안 갱신: 이름(닉네임)·사용자 ID·사진·동영상(서버 보관 클립)·기타 오디오(AI 자막용 소리)·앱 상호작용(광고 SDK)·기타 사용자 제작 콘텐츠(커뮤니티)를 더했다. 모두 '수집, 공유 안 함'. 계정 삭제 주소를 `/help/delete-account`로 바꿨다.
- 스토어 등록정보: 자세한 설명을 2.0 글로, 짧은 설명을 '좋아하는 영상에 AI 자막을 달고 쉐도잉하세요. 모은 단어는 게임과 복습으로 외워요.'로. AI 애셋 선언은 '라벨 지정 안 함'(아이콘·캡처가 AI 생성이면 바꿀 것).
- **남음 — 포그라운드 서비스 선언**: 미디어 재생(audio_service) 하나뿐인데 저장하려면 동영상 링크가 필수다. 안드로이드 폰에서 클립 재생 → 홈으로 나가도 소리가 계속 → 잠금화면·알림의 재생 단추가 듣는 장면을 30초 남짓 찍어 유튜브 '일부 공개'로 올리고 링크를 넣는다. 기한이 지나 이것 없이는 업데이트를 못 낸다.
- **남음 — AAB 올리기**: `build/app/outputs/bundle/release/app-release.aab`(2.0.0+140, 서명 확인)를 프로덕션 트랙 새 버전에 올린다. 브라우저 도구로는 파일을 못 올린다.

## Play 점검 (2026-12-16 낮, 사용자 외출 중)

바꾼 것(밖으로 나간 것 없음):
- 앱: `AndroidManifest.xml`에서 READ_MEDIA_IMAGES·READ_MEDIA_VIDEO를 `tools:node="remove"`로 뺐다. 사진·동영상은 image_picker(ACTION_GET_CONTENT)·file_picker(SAF)로만 고르고, 둘 다 이 권한을 쓰지 않는다. 외부 저장소 경로를 직접 읽는 코드도 없다. `pubspec.yaml` 2.0.0+141. `build/app/outputs/bundle/release/app-release.aab`(versionCode 141, 서명 확인, 두 권한 없음). **커밋 안 함. 안드로이드 기기에서 사진·동영상 고르기 미확인.**
- 스토어 그림: `store-assets/play/icon-512.png`(새 앱 아이콘 축소), `store-assets/play/screenshots/`(앱스토어 2.0 캡처 10장을 2:1인 1311×2622로 — 양옆 가장자리 색을 늘림). Play 휴대전화 스크린샷은 8장까지라 05-study-start·06-clips를 빼는 것을 권함.
- App Store Connect: 코인 4묶음 모두 상품 페이지 홍보 켬(순서 88·264·440·880). 264 묶음 한국어 설명 '코인 88개를 추가합니다.' → '코인 264개를 추가합니다.'(제출 준비 상태, 다음 인앱 심사 때 같이 나감). 새 홍보 그림 4장은 `.claude/store-iap-images/` — 브라우저 도구로 못 올려 사람이 올려야 한다.

본 것:
- 게시 개요: 저장분 4건(간단한·전체 설명, 콘텐츠 등급, 데이터 보안) 대기. 막는 문제 1건 = 사진/동영상 권한(photo picker invalid broad access).
- 트랙: 프로덕션 97(1.0.5), 비공개 Alpha 70(1.0.4), 내부 66(1.0.4). 140은 올라간 적 없다. '모든 트랙에서 권한 삭제'라서 141을 세 트랙 모두 새 버전으로 넣어야 문제가 풀린다(또는 테스트 트랙을 멈춘다).
- 앱 콘텐츠: 남은 선언은 포그라운드 서비스(영상 링크 필요) 하나. 조치됨 11개 확인 — 타겟층 만 18세 이상, 광고 ID 예(분석·광고), 광고 있음, 로그인 세부정보에 심사용 계정 있음(2.0에서 로그인되는지는 미확인), 개인정보처리방침 parrokit-support.vercel.app/privacy(200). 사진 및 동영상 권한 선언(3-30)은 141이 나가면 필요 없어진다.
- 정책 상태: 계정 문제 없음.
- 스토어 등록정보: Play에 걸린 아이콘·스크린샷이 1.0 때 옛 그림(옛 앵무새 머리 로고, 옛 화면). 위 새 그림으로 바꿀 것.
- **수익 창출: Bu11 계정에 Google Payments 판매자 계정이 없다.** 정기 결제·일회성 제품 페이지가 잠겨 있다. 앱은 안드로이드 출시 빌드에서 RevenueCat 안드로이드 키로 설정되지만 Play에 상품이 없으니 구독·패롯 구매가 안드로이드에서 안 된다. 판매자 계정(은행·세금 정보)은 사람이 만들어야 한다.
- 인앱 상품 이름(지원 사이트 63차 153에서 찾음): 앱 안 충전 화면(RevenueCat '패로킷 패롯 충전')은 '패롯 80 + 8개'·'패롯 240 + 24개'·'패롯 400 + 40개'…로 '패롯'이라 부르는데, App Store Connect 표시 이름은 한국어 '코인 N개'·영어 'N coins'다. Apple 결제창과 상품 페이지 홍보(4묶음 켬)에 '코인'이 뜬다. 새 홍보 그림 올릴 때 같은 심사에 표시 이름·설명을 '패롯 88개'처럼 바꿔 넣을지 결정 필요(사이트는 이미 '패롯'·88·264·440·880으로 맞음).
