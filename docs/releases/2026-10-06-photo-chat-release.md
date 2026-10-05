# 사진 채팅(photo_chat) 출시 — 2026-10-06

| 플랫폼 | 버전 | 경로 | 상태 |
|---|---|---|---|
| WEB | main 9281f4c | dev(=운영) 자동 배포 deployments #326 | 배포됨 |
| api-svc | main 0869991 | dev(=운영) 자동 배포 deployments #327 | 배포됨. 서연 2·하은 2 layout=photo_chat 확인(세라 2는 비로그인 403이라 미확인) |
| iOS | 1.1 (12) | TestFlight | 업로드 성공(`EXPORT SUCCEEDED`). 처리 상태 미확인. App Store 심사는 제출하지 않음 |
| Android | 1.0.13 (14) | Play 비공개 테스트 Alpha | AAB 준비만. **업로드 전** |

담긴 것: frontend #68 — 사진이 배경이 되는 채팅 화면, photo_chat 표지(분홍·무대 영상), 고르기 카드 사진만, 채팅 우상단 건너뛰기.

- AAB: `~/Desktop/ping-1.0.13-14.aab` (SHA256 7acf7ef437e0c61d443c928c693bade5376e7edb5e3456eaaa642e8bb8d2b3e7),
  업로드 인증서 SHA256 44:2D:67:DD:…:0A:F5 — 1.0.12 와 같음. 릴리스 노트 [한국어](android-1.0.13-ko.txt)
- iOS 기록: `~/Desktop/dokibackend/artifacts/ios-1.1-12/` (archive.log, upload.log)
- 다음 버전 번호: iOS **13**, Android **15**.
- 실기기에서 새 화면을 띄워 본 적은 없다(시뮬레이터·에뮬레이터만). 테스터 배포 뒤 확인.
