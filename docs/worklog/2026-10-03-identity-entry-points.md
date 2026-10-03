# 2026-10-03 · 본인인증 진입점을 MY 맨 위로

## 무엇을 바꿨나

브랜치 `feat/identity-entry-points`, 커밋 둘(웹 / iOS·Android).

- 웹: MY 헤더 바로 아래에 본인인증 카드. 미인증이면 "본인인증을 완료해 주세요"(탭하면
  `/identity-verification?returnTo=/my`), 인증했으면 "본인인증 완료" 상태 줄.
- iOS: `SettingsView.identitySection`, 같은 자리. 탭하면 웹 본인인증 화면을 Safari 로 연다
  (`AppConfig.webBaseURL` + `/identity-verification`). 앱으로 돌아오면(scenePhase active)
  상태를 다시 읽는다. `IdentityAPI`(GET `/identity/me`) 신설.
- Android: `IdentityCard`, 같은 자리. `ACTION_VIEW` 로 같은 주소를 연다. ON_RESUME 마다 상태를
  다시 읽는다. `DokiRepository.loadIdentityStatus`, `IdentityStatus` 신설.

## 왜

본인인증은 크레딧 결제와 성인 콘텐츠의 관문인데, 웹은 설정 메뉴 안에만 있었고 iOS·Android 는
"웹의 MY > 본인인증에서 하라"는 문구만 있었다. 결제 직전에야 인증이 필요하다는 걸 처음 듣게
되는 구조였다.

앱에 인증창을 넣지 않은 이유: 포트원 본인인증(KCP)은 웹 SDK 로만 열린다. 네이티브에 넣으려면
웹뷰에 로그인 상태를 넘기는 토큰 교환이 서버에 있어야 한다. 그건 다음 일이고, 지금은 브라우저로
보내 같은 소셜 계정으로 로그인해 인증하면 회원 계정에 묶이므로 앱에서도 바로 완료로 읽힌다.

## 다음 세션이 알아야 할 것

- 상태를 모르는 동안(`null`)은 세 플랫폼 모두 카드를 그리지 않는다. 인증한 사람에게 "하세요"가
  깜빡이면 안 되기 때문이다.
- iOS `webBaseURL` 은 Info.plist `WebBaseURL` 이 없으면 API 호스트에서 뽑는다. 운영은 둘 다
  dev.dokilabs.com 이라 맞고, 로컬(127.0.0.1:8000)은 틀리지만 거기서 인증할 일은 없다. Android
  `webBaseUrl()` 도 같다.
- 검증: 웹은 로컬 빌드에서 미인증·인증 두 상태를 화면으로 확인했다(`/identity/me` 응답을 가로채
  미인증을 만들었다). iOS 는 시뮬레이터 Debug 빌드 성공, Android 는 `:app:assembleDebug` 성공.
  **두 앱 모두 화면을 실제로 띄워 보지는 않았다.**
- 다른 세션이 `frontend-story-romance` 에서 iOS/Android `Localizable.strings`·`JapaneseTranslations.kt`
  를 고치고 있다(미커밋). 이 브랜치도 그 파일들에 줄을 더했으니 머지 때 겹칠 수 있다 — 양쪽 다
  줄 추가라 합치면 된다.
- 되돌리기: 두 커밋을 revert. 서버 변경은 없다.
