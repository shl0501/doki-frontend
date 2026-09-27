# 웹 성인 콘텐츠 흐림(모자이크) 처리 (2026-09-27)

## 무엇을 바꿨나

한 커밋(WEB만). 인증 전의 ADULT 항목을 숨기는 대신 흐림 + 19 배지 + 성인인증
안내로 그린다. 탐색 카드·숏츠 격자·숏츠 플레이어·프로필 갤러리 네 화면.

- `stores/audienceStore` — `identity/me` 로 성인인증 여부를 들고 있는다(fail closed)
- `hooks/useAdultLock` — 잠금 판정 + 클릭 시 `/identity-verification?returnTo=…`
  (게스트는 GuestGate 처럼 signOut 후 `/login`)
- `components/AdultLockOverlay` — backdrop-blur 막. compact 는 격자 타일용
- 서버 짝: api-svc `feat/platform-audience-gate` 의 a532107 (웹 목록에 ADULT 포함)

## 왜

사용자 결정: "앱에서만 가리고, 웹은 다 보이되 인증 전에는 모자이크. 누르면
성인인증으로." 서버가 목록에 `audience_rating` 을 내려 주고(웹 한정), 소비는
서버 게이트가 막으므로 흐림은 안내 장치다.

## 다음 세션이 알아야 할 것

- **dev.dokilabs.com 의 api 는 아직 이전 정책**(웹도 인증 전이면 목록에서 제외)이라
  이 UI 는 서버 a532107 배포 전에는 발동할 일이 없다. 배포 순서는 서버 먼저·웹
  나중이든 반대든 안전하다 — 서버가 옛날이면 잠길 항목이 안 내려올 뿐이다.
- 게스트 인증 유도는 로그인으로 보낸다(본인인증이 회원 귀속이라). 로그인 후 보던
  화면으로 돌아온다(state.from).
- X-Client-Platform 헤더 커밋(9f9f764, main 체리픽)이 전제다 — 헤더가 없으면
  서버가 웹을 앱으로 취급해 목록 자체가 빈다.
