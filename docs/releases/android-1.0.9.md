# Android 1.0.9 비공개 테스트 업데이트

- versionName 1.0.9 / versionCode 10
- 패키지 com.dokilabs.android, 기존 Alpha 비공개 테스트 트랙 (직전 출시 1.0.8 / 9)
- 포함: MY 본인인증 카드(#40), 탐색 순서 스와이프(#41), 납작한 하단 바(#42)
- `fix/profile-gallery-qa-20261002` 의 QA 수정분은 **들어 있지 않다** (main 에 머지 전)
- release 서버 `https://dev.dokilabs.com`, 기존 업로드 서명 유지
  (인증서 SHA256 44:2D:67:DD:…:0A:F5 — 1.0.6 AAB 와 같음, jarsigner 검증 통과)
- AAB SHA256: `08a4d7908ecb23d0c0a7e3911ac94571b0679892cff71a4e096c3bc0422563d2`
- 업로드 파일: `~/Desktop/ping-android-1.0.9/ping-1.0.9-vc10.aab`
- 릴리스 노트: [한국어](android-1.0.9-ko.txt)
- 검증: `:app:assembleDebug`·`:app:bundleRelease` 성공. **기기·에뮬레이터에서 화면을 띄워 보지 않았다.**
- Play 제출 결과는 제출 뒤 이 문서에 덧붙인다.
