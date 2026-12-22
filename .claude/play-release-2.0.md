# Play 2.0.0(+141) 출시 점검 (2026-12-19)

지난 점검: `.claude/deploy-2.0-fixes.md`의 'Play 점검'(12-16). 이 파일은 12-19에 다시 잰 것.

## 된 것 (파일·콘솔에서 확인)

| 항목 | 값 | 기준 |
|---|---|---|
| 버전 | versionCode 141 · 2.0.0 (프로덕션은 97 · 1.0.5) | 올라가야 함 ✔ |
| targetSdk / minSdk | 36 / 24 (Flutter 3.38.5 기본) | 2026-08-31부터 업데이트는 36 ✔ |
| Play 결제 라이브러리 | 9.1.0 (RevenueCat purchases 9.x) | 7 이상, 2027-08-31부터 8 이상 ✔ |
| 사진·동영상 권한 | READ_MEDIA_IMAGES·VIDEO 빠짐(합친 매니페스트 확인) | 사진/동영상 권한 정책 ✔ |
| 16KB 페이지 | 처음 빌드에서 `librive_text.so`(arm64·x86_64) 2개가 4KB 정렬. lib·test 어디서도 안 쓰는 `rive`를 `pubspec.yaml`에서 빼고 다시 빌드 → 64비트 .so 30개 모두 16KB ✔ | 업데이트에 필요 |
| AAB 크기 | 201.5MB(세 ABI·디버그 기호 포함). 기기 하나가 받는 몫은 arm64 기준 압축 약 90MB | 기기별 200MB 안 ✔ |
| 서명 | 12-16에 확인한 AAB와 같은 인증서(SHA-256 1A:F6:…:39:39) | ✔ |
| RevenueCat 안드로이드 키 | `.env`의 `REVENUECAT_ANDROID_API_KEY` 값이 `""`(빈 따옴표) — flutter_dotenv가 따옴표 두 글자로 읽어 SDK가 그 키로 설정되고 모든 호출이 `InvalidCredentialsError: Invalid API Key`(안드로이드 점검 12-20 logcat). 12-15 B5는 이름만 고쳤고 값은 처음부터 없었다. 판매자 계정 뒤 RevenueCat에 안드로이드 앱을 만들어 `goog_…` 키를 넣어야 결제가 된다 | ✘ |
| 약관·방침 주소 | 앱이 사이트 `/terms`·`/privacy`를 연다(12-18 작업 트리) — 둘 다 200, `/help/delete-account` 200 | ✔ |
| 함수 | deleteAccount·cleanupOrphanUserObjects·onSubscriptionEvent·grantMonthlySubscriptionParrots·mirrorPublicProfile·onReportCreated 모두 배포돼 있음 | ✔ |
| 정책 상태 | 정책 작업 0, 계정 문제 없음, 프로덕션 앱 1개(접근 있음) | ✔ |

## 사람이 해야 하는 것 (출시를 막음)

1. **포그라운드 서비스 선언** — (12-20) 영상 찍어 둠: `.claude/play-fgs/parrokit-fgs-media-playback.mp4`(49초, 에뮬레이터 Medium_Phone_API_36.1·141 릴리스 APK, 샘플 클립 'Coffee order' 재생 → 홈 → 알림창 재생 컨트롤 — 소리는 screenrecord라 안 담김). 남은 것: 유튜브 '일부 공개' 올리기와 선언 입력(사람). 원래 메모: 앱 콘텐츠에 '주의 필요 1'. 기한(2024-01-31)이 지나 이것 없이는 업데이트를 못 낸다. 미디어 재생(audio_service) 하나. 안드로이드 폰에서 클립 재생 → 홈으로 나가도 소리 계속 → 알림·잠금화면 재생 단추를 30초 남짓 찍어 유튜브 '일부 공개' 링크를 넣는다.
2. **AAB 올리기** — `build/app/outputs/bundle/release/app-release.aab`(141)를 프로덕션 새 버전에. 출시 노트는 아래 초안. 브라우저 도구로는 파일을 못 올린다.
3. **게시 개요에서 '검토를 위해 전송'** — 대기 4건(짧은·전체 설명, 콘텐츠 등급, 데이터 보안)과 141이 같이 나간다. 사진·동영상 권한 문제가 다시 뜨면, 옛 테스트 트랙(비공개 Alpha 70·내부 66, 둘 다 1.0.4)이 아직 그 권한을 가진 탓 — 두 트랙에도 141을 넣거나 트랙을 멈춘다.

## 정해야 하는 것

- **판매자 계정이 아직 없다** — 정기 결제·인앱 상품 페이지가 잠겨 있다. 2.0 안드로이드에서 구독·패롯 충전을 누르면 '준비 중' 알림만 뜬다(`paywall_presenter.dart` — offering이 없으면 토스트, 앱은 안 죽음). 길 둘: (가) 판매자 계정(은행·세금) → 상품 만들기 → RevenueCat에 Play 서비스 계정 연결 뒤 출시, (나) 결제 없이 먼저 출시(광고·무료 한도만), 판매자 계정은 뒤에.
- **스토어 그림** — Play에 걸린 아이콘·스크린샷은 1.0 때 것. 새 그림: `store-assets/play/icon-512.png`, `store-assets/play/screenshots/`(10장, 1311×2622 = 2:1). 휴대전화 스크린샷은 8장까지라 05-study-start·06-clips를 빼는 것을 권함. 그래픽 이미지(1024×500)는 새로 만든 것이 없다.

## 바꾼 것 (커밋 안 함)

- `pubspec.yaml`·`pubspec.lock`: `rive`·`rive_common` 뺌. `flutter pub get`이 플랫폼별 GeneratedPluginRegistrant를 다시 썼다. `flutter analyze` 문제 0. iOS `Podfile.lock`엔 아직 rive_common이 남아 있어 다음 iOS 빌드 때 pod install이 지운다.
- `build/app/outputs/bundle/release/app-release.aab`를 이 작업 트리(12-18 약관 주소 포함)로 다시 만들었다. 12-16 판은 scratchpad에 보관.

## 확인 못 함

- 안드로이드 실기기에서 사진·동영상 고르기(권한을 뺀 뒤). 에뮬레이터(Medium_Phone_API_36.1)는 있지만 로그인이 필요해 끝까지 못 감. 1번 영상 찍을 때 같이 보면 된다.
- 심사용 계정이 2.0에서 로그인되는지.
- Firestore 규칙이 올라갔는지(함수는 확인함, 규칙은 CLI로 읽는 길이 없음).
- 쓰지 않는 듯한 READ_MEDIA_AUDIO 권한이 남아 있다(파일은 SAF로 고름). 정책 위반은 아니라 그대로 둠.

## 출시 노트 초안 (ko-KR, 500자 안)

```
<ko-KR>
패로킷 2.0
■ 단어 게임 7가지 — 예문 빈칸·뜻 고르기·듣고 고르기·OX·짝 맞추기·쓰기
■ 오늘 복습 — 문장·단어를 잊을 때쯤 다시 보여 줘요
■ 따라 말하기 점수와 문장 단계
■ 커뮤니티 — 문장 나누기·질문·투표, 신고·차단
■ 회원 탈퇴 때 올린 글·사진까지 모두 삭제
</ko-KR>
```
