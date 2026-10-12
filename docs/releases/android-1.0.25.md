# Android 1.0.25 / iOS 1.1 (26) 내부 테스트 — 모닝콜

- Android versionName 1.0.25 / versionCode 26, iOS 1.1 (26)
- 브랜치 `release/morning-call-missed` = `feat/morning-call-weekdays-bg-vibration`(frontend #121, 부재중 4차 e65eb8c 포함) + origin/main
- 포함: 모닝콜 반복 요일 · 수신 화면 배경 · 받을 때까지 진동 · iOS 기기 알람(AlarmKit)·Android 잠금 화면 수신 화면 · 부재중 모닝콜
- 서버 짝: api-svc #118(배포됨), api-svc `feat/morning-call-missed`(30초 · 부재중 푸시, **아직 배포 전** — 배포 전에는 부재중 알림이 오지 않고 울리는 시간도 2분이다)
- release 서버 `https://dev.dokilabs.com`
- Android 서명: 기존 업로드 인증서 유지(SHA256 44:2D:67:DD:…:0A:F5, 1.0.24 AAB 와 같음, jarsigner `jar verified.`)
- AAB SHA256: `2205da25602514f5326ab2cbca1cce6e13bb16156979ff5c445e083fe3a4c92b`
- 업로드 파일: `~/Desktop/dokibackend/ping-android-1.0.25-26.aab`
- 릴리스 노트: [한국어](android-1.0.25-ko.txt)
- iOS: 아카이브 Info.plist 의 Kakao·Google 로그인 키, `APIBaseURL`(dev) 채워짐 확인. App Store Connect 업로드 성공(`EXPORT SUCCEEDED`, "Uploaded package is processing"). Apple 처리 뒤 TestFlight 에 나온다.
- Android: Play 내부 테스트 트랙에 비어 있던 임시 출시(1.0.21 (22) Privacy and language beta, 번들 없음)가 있어 새 버전을 만들 수 없다. AAB 업로드는 브라우저 자동화의 파일 크기 한도(10MB)에 걸려 사람이 올려야 한다.
- `USE_FULL_SCREEN_INTENT` 를 새로 선언한다 — Play Console 의 권한 용도 신고가 필요할 수 있다.
- 검증: `:app:bundleRelease`, iOS archive 성공. **기기에서 화면을 띄워 보지 않았다.**
