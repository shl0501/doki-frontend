# Android 1.0.26 / iOS 1.1 (27) 내부 테스트 — 모닝콜 수신 화면 개편

- Android versionName 1.0.26 / versionCode 27, iOS 1.1 (27)
- 브랜치 `release/morning-call-missed` = 1.0.25 (26) + `feat/morning-call-weekdays-bg-vibration`(fa706c8 · 5ca4059 · e3209a1 · 378e7f4) + origin/main
- 포함: Android 휠 시간 선택·시트 전체 펼침, 새 수신 화면(양쪽), 잠금 화면 '받기'가 잠금 해제 전에 수락, iOS 알람에서 자동 수락, 기본 배경 = 캐릭터 프로필 사진
- 벨소리는 아직 없다(사용자 요청: "일단 벨소리 없이 빌드 먼저 올려")
- 서버 짝: api-svc `feat/morning-call-missed`(30초 · 부재중 푸시)는 **아직 배포 전**
- release 서버 `https://dev.dokilabs.com`
- 업로드 파일: `~/Desktop/dokibackend/ping-android-1.0.26-27.aab`
- 릴리스 노트: [한국어](android-1.0.26-ko.txt)
- Android Play 업로드는 사람이 한다(브라우저 자동화 파일 한도 10MB, AAB 약 45MB). 내부 테스트 트랙의 빈 임시 출시(1.0.21 (22) Privacy and language beta)를 이어 쓰거나 지워야 새 버전을 만들 수 있다. `USE_FULL_SCREEN_INTENT` 용도 신고가 필요할 수 있다.
- 검증: `:app:bundleRelease`, iOS archive 성공. **기기에서 화면을 띄워 보지 않았다.**
- Android 서명: 기존 업로드 인증서(SHA256 44:2D:67:DD:…:0A:F5), jarsigner `jar verified.`
- AAB SHA256: `ba68a9711f8ed7557bfdcb54875b048b43405e50beaf4c237d2d5a3a19b71238` (45,279,291 bytes)
- iOS: 아카이브 Info.plist 의 로그인 키·`APIBaseURL`(dev) 채워짐 확인. App Store Connect 업로드 성공(`EXPORT SUCCEEDED`), Apple 처리 뒤 TestFlight 에 나온다.

## 제출 결과 (2026-10-12 22:26 KST)

- 사용자가 AAB 를 올렸고, 출시명 `1.0.26 (27) Morning call fixes`, 4개 언어(ko·en·hi·ja) 노트로 내부 테스트에 출시했다. 상태: "내부 테스터에게 제공됨".
- 검토 경고 2개(가독화 파일·네이티브 디버그 기호 없음)는 이전과 같고 출시를 막지 않았다.
