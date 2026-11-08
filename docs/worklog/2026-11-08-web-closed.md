# 2026-11-08 웹사이트 접속 중단 (`WEB_CLOSED`)

## 무엇을 바꿨나

웹(dokilabs.com · dev.dokilabs.com)의 모든 화면을 안내 한 장으로 바꿨다. `/terms`·`/privacy`·`/account-deletion` 만 연다.

## 왜

사용자 지시로 웹 접속을 내린다. CloudFront·S3 는 다른 AWS 계정이라 손이 닿지 않고, dev.dokilabs.com 은
앱이 쓰는 API(`/api/v1/*`)와 같은 도메인이라 도메인째 막으면 앱이 죽는다. 그래서 웹 번들만 바꿔 정해진 배포 경로로 올린다.
스토어 등록 URL(약관·개인정보·계정 삭제)은 Google Play·App Store 가 요구하므로 남긴다.

## 지금 진행 중인 것

- main 머지 = dev.dokilabs.com 자동 배포. dokilabs.com(prod)은 deployments 레포 promote 로 따로 올려야 한다.

## 다음 세션이 알아야 할 것

- 닫힌 동안 `RootGate` 를 아예 그리지 않는다 — 게스트 발급·설정 조회도 안 일어난다.
- PortOne 결제 복귀(`/payments/return`)·본인인증 복귀 화면도 닫혀 있다. 웹 결제는 지금 쓸 수 없다.
- 되돌리기: `WEB/src/config/constants.ts` 의 `WEB_CLOSED` 를 false 로 바꿔 배포.
