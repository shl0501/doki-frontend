# 2026-10-21 앱 안 KCP 본인인증 (frontend + api-svc)

## 무엇을 바꿨나

iOS·Android 의 본인인증을 외부 브라우저 대신 앱 안 WebView 로 띄운다 — Android `ff3fadb`, iOS 커밋은 같은 브랜치
(`feat/in-app-identity`). 서버 페이지는 api-svc `feat/in-app-identity-verify`(`c4e3755`)의 `GET /api/v1/identity/app-verify`.

## 왜

대표: "본인인증이 왜 웹으로 열려", "동의 누르는 게 아니라 KCP 본인인증". 예전에는 외부 브라우저가 웹
`/identity-verification` 을 열었다 — 앱 토큰이 없어 웹에서 다시 로그인해야 했고, 첫 화면이 개인정보 동의 체크였다.

## 지금 진행 중인 것

- api-svc 배포 전에는 새 빌드의 본인인증 화면이 404 를 본다. 진입점은 `app.identity_verification`(기본 꺼짐)으로만 열린다.
- 실기기에서 PASS 앱 왕복·KCP 문자 인증은 확인하지 않았다.
- iOS 는 MY 카드만 바뀌었다. 통화 특별행동·유료 구매의 성인 잠금은 iOS 정책(성인 콘텐츠 미노출,
  `CallAction.isAvailableInApp`)상 여전히 "앱에서 이용할 수 없어요"다.

## 다음 세션이 알아야 할 것

- 가로채는 주소 규칙은 Android `data/IdentityVerification.kt`·iOS `IdentityAPI.swift`(`IdentityVerificationRoute`)에 같은 모양으로 있다. 서버 경로를 바꾸면 셋을 같이 바꾼다.
- Android 는 별도 Activity(`IdentityVerificationActivity`, adjustResize)라 PASS 앱에 다녀와도 화면이 남는다.
  인증이 끝나면 `IdentityVerificationFlow.completions` 가 올라 MY·홈·프로필·통화 행동 목록이 다시 읽는다.
- 웹(`WEB/`)의 `/identity-verification` 은 그대로다.
