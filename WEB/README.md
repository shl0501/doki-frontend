# frontend/WEB — dokilabs 웹 클라이언트

`frontend/IOS`(SwiftUI)에 대응하는 웹 버전이다. **iOS 코드는 진실의 원천이고 절대 수정하지 않는다.**
API 호출과 이벤트 처리(스와이프·더블탭·무한스크롤·스냅 페이징·WebRTC·TTS·클립 재생)가
iOS 와 같게 동작하도록 옮겼다.

스택: React 19 + Vite + TypeScript. 런타임 의존성은 `react`, `react-dom`,
`react-router-dom`, `zustand` 넷뿐이다 — 스냅 페이징·제스처·애니메이션은 전부 CSS 와
Pointer Events 로 한다.

---

## 1. 실행

### 1.1 백엔드부터 띄운다

웹 혼자서는 아무것도 못 한다. 최소 backend2 가 떠 있어야 하고, 통화까지 보려면
게이트웨이·다리도 필요하다.

```bash
# Platform API (:8000) — 로그인·탐색·채팅·통화 기록 전부 여기로 간다
cd dokilabs-platform/backend2
docker compose up -d

# 통화(음성)까지 볼 때만 — gateway(:8090), voice(:8787) 등
cd dokilabs-platform/services
docker compose -f compose.yaml up -d
```

backend2 의 `.env` 에서 `CORS_ORIGINS` 에 `http://localhost:5173` 이 들어 있는지 확인한다.
(dev 에서는 vite 프록시를 타므로 없어도 대개 동작하지만, 프록시를 끄고 절대 주소를 쓰면 필요하다.)

### 1.2 웹을 띄운다

```bash
cd frontend/WEB
cp .env.example .env      # 그대로 둬도 게스트 로그인까지는 동작한다
npm install
npm run dev               # http://localhost:5173
```

### 1.3 빌드 게이트

```bash
npm run build             # tsc -b && vite build — 이게 통과해야 한다
npm run lint              # oxlint (경고는 허용, 에러는 0)
```

### 1.4 shl0501.store 정적 웹 배포

빌드의 `dist/`를 tar.gz로 묶어 서버 `/tmp/`에 업로드한 뒤,
`scripts/activate-static-release.sh`를 SSH 표준입력으로 실행한다.

```bash
# RELEASE는 매번 새 이름, ARCHIVE는 업로드한 실제 파일명으로 지정한다.
ssh -i KEY ubuntu@203.0.113.14 \
  'sudo bash -s -- RELEASE /tmp/ARCHIVE.tar.gz' < scripts/activate-static-release.sh
```

이 스크립트는 기존 `config.json`을 유지하고, **이전 릴리스의 해시형 JS/CSS도 함께 제공**한 뒤
`current` 링크만 원자적으로 교체한다. 이전 파일을 빼면 배포 전에 열어 둔 탭에서 개별 쇼츠 등
lazy 화면을 누를 때 404가 나므로, 다른 CD 경로도 동일한 보존 정책을 적용해야 한다.
이전 assets는 자동 삭제하지 않는다. 앱 심사용 백엔드·API·nginx 설정과 서비스는 변경하지 않는다.

웹은 chunk 로딩 실패 시 현재 주소에서 빌드별 한 번만 자동 새로고침한다.
계속 실패하면 로그인 세션을 지우지 않고 재시도 화면을 표시한다.

---

## 2. 환경 변수 (`.env`) — 런타임 설정

값은 **빌드에 굽지 않는다.** 앱은 첫 렌더 전에 `/config.json` 을 한 번 읽는다(`src/config/env.ts`).
로컬에서는 vite dev 서버가 process.env(compose `env_file`) 또는 `WEB/.env` 에서 그 파일을 만들어 주고
(`vite.config.ts` 의 `runtimeConfigServer`), 배포에서는 CD(deployments `deploy_web`)가 `.env` 레포
`<env>/frontend/.env` 를 `serving/<env>/config.json` 으로 게시한다. 번들은 환경 무관 한 벌이라 dev 와
prod 가 같은 릴리스를 쓴다. 못 읽으면(파일 없음·형식 오류) 소셜 버튼 없이 게스트 모드로 뜬다.

| 키 | 기본값 | 설명 |
|---|---|---|
| `API_BASE_URL` | 빈 값 | 앱과 공유하는 API 주소. **비워 두면 same-origin** 이라 vite 프록시(`/api`→`127.0.0.1:8000`)를 탄다. |
| `GOOGLE_WEB_CLIENT_ID` | 빈 값 | 없으면 구글 버튼이 아예 안 뜬다(게스트는 그대로 동작). |
| `KAKAO_JS_KEY` | 빈 값 | 없으면 카카오 버튼이 안 뜬다. |
| `PORTONE_STORE_ID` | 빈 값 | 포트원 V2 상점 ID. 브라우저 공개 가능 식별값이다. |
| `PORTONE_PAYMENT_CHANNEL_KEY` | 빈 값 | KCP 결제·빌링키 발급 채널 키. |
| `PORTONE_IDENTITY_CHANNEL_KEY` | 빈 값 | KCP 본인인증 채널 키. |
| `API_PROXY_TARGET` / `GATEWAY_PROXY_TARGET` | `127.0.0.1:8000` / `:8090` | (선택) dev 프록시 대상. |

`PORTONE_API_SECRET`과 `PORTONE_WEBHOOK_SECRET`은 서버 전용이다. 공개되는 `/config.json`이나
프론트엔드 `.env`에 넣으면 안 된다.

오디오 다리(`/bridge`)·`VITE_TTS_DELIVERY`·`VITE_SPEECH_BRIDGE_POLL`·`VOICE_API_TOKEN` 은 없어졌다 —
iOS 0f4b819 가 다리를 걷어냈고, 남은 발화 판단·끼어들기는 게이트웨이가 원래 갖고 있던 창구
(`GET /api/sessions`·`POST /api/session/{id}/flush`)를 쓴다.

### 테마

기본은 **라이트(iOS `AppTheme` 패리티)** 다. 홈 상단·데스크톱 사이드바·설정 화면의 스위치로
라이트/다크를 전환하며 선택은 `localStorage['dokilabs.theme']` 에 저장된다. `?theme=dark` 쿼리도
지원한다(`src/theme/theme.ts`). 사진·영상 위 조작부처럼 항상 흰 글자와 어두운 스크림이 필요한
몰입 화면(로그인·탐색·숏츠·프로필·통화 등)은 콘텐츠 가독성을 위한 다크 톤을 유지한다.

### 프록시가 필수인 이유

`vite.config.ts` 가 두 대상을 같은 오리진으로 끌어온다.

```
/api      → http://127.0.0.1:8000   (rewrite 없음 — 실제 경로가 /api/v1/...)
/gateway  → http://127.0.0.1:8090   (접두어 제거)
```

backend2 에는 CORS 미들웨어가 있지만 **streaming-gateway 에는 없다.**
브라우저가 직접 부르면 preflight 에서 막힌다. 그래서 dev 프록시가 선택이 아니라 필수다.
프로덕션에 통화를 올릴 때도 같은 오리진 뒤에 두거나 게이트웨이에 CORS 를 추가해야 한다.
스트림 재수신이 쓰는 `x-chat-turn-id` 응답 헤더는 same-origin 이면 그냥 읽히지만, 다른 오리진이면
api-svc CORS 의 `Access-Control-Expose-Headers` 에 넣어야 한다.

심사 중인 iOS 앱이 쓰는 `shl0501.store`는 운영 경로 그대로 유지한다. 웹은 `dokilabs.com`을
dev CloudFront에 별도 커스텀 도메인으로 연결하고 다음 same-origin 경로를 그대로 제공한다.

```text
/api/*       → dev api-svc       (경로 유지: /api/v1/...)
/gateway/*   → dev gateway       (경로 유지: /gateway/api/...)
/config.json → 프론트 정적 origin     (JSON, SPA fallback 금지)
그 외         → 프론트 정적 origin     (없는 경로만 /index.html SPA fallback)
```

이때 `config.json`의 `API_BASE_URL`은 비워 둔다. 그러면 `dev.dokilabs.com`과
`dokilabs.com`이 같은 번들과 `/api`, `/gateway` 경로를 그대로 쓴다.

소셜 로그인도 dev API의 서버 설정과 audience/app이 같아야 한다. 따라서 `dokilabs.com`은 dev
`config.json`과 같은 Google Web Client ID와 Kakao JavaScript 키를 쓰고, 각 공급자 콘솔에서
`https://dokilabs.com`(카카오는 `/login` redirect 포함)을 기존 dev 클라이언트에 추가한다.

`/api/*`나 `/gateway/*`의 404를 `/index.html`로 바꾸면 JSON 대신 HTML이 와서 앱이 고장 난다.
프로덕션 `config.json`의 `API_BASE_URL`은 위처럼 same-origin 프록시를 쓸 때 빈 값이어야 한다.

---

## 3. 소셜 로그인 셋업 요건

게스트 로그인은 아무 설정 없이 동작한다. 나머지는 **콘솔 작업이 선행돼야 한다.**

### 구글 (GIS)

1. GCP 콘솔 → 사용자 인증 정보 → OAuth 클라이언트 ID → **웹 애플리케이션** 유형으로 새로 만든다.
   (iOS 가 쓰는 클라이언트는 iOS 유형이라 웹에서 못 쓴다.)
2. "승인된 자바스크립트 원본"에 `http://localhost:5173` 을 넣는다.
3. 발급된 ID 를 `.env` 의 `GOOGLE_WEB_CLIENT_ID` 와 서버(backend2)의
   `GOOGLE_WEB_CLIENT_ID` 에 **같은 값으로** 넣는다. 서버가 이 값으로 `id_token` 의
   audience 를 검증하므로 다르면 401 이 난다. (서버 설정 키는 이미 존재한다.)

화면은 GIS 가 그리는 **공식 버튼**을 쓴다. 직접 만든 버튼에서 `prompt()` 를 부르면
서드파티 쿠키가 막힌 환경에서 조용히 실패한다.

### 카카오

1. 개발자콘솔 → 내 애플리케이션 → **앱 키의 JavaScript 키**를 쓴다.
   현재 저장소에 있는 건 iOS 네이티브 앱 키라 웹에서 못 쓴다.
2. 플랫폼 → **Web** 에 `http://localhost:5173` 을 등록한다.
3. 카카오 로그인 → Redirect URI 에 `http://localhost:5173/login` 을 등록한다.
4. **Client Secret 은 "사용 안 함"** 으로 둔다. 브라우저에서 code→token 교환을 하는
   public client 흐름이라 secret 이 켜져 있으면 그 교환이 막힌다.
5. `.env` 의 `KAKAO_JS_KEY` 에 넣는다.

흐름: `Kakao.Auth.authorize({ prompt: 'select_account' })` → `/login?code=...` 로 복귀 →
브라우저에서 kauth 토큰 교환 → `POST /api/v1/auth/kakao`.

로그아웃은 우리 세션만 지우고 카카오계정 세션(kauth.kakao.com 쿠키)은 끊지 않는다.
그래서 재로그인 때 `select_account` 로 계정 선택 화면을 띄운다 — 없으면 남은 카카오
세션으로 화면 없이 같은 계정에 바로 로그인된다.

### 애플

Service ID + 도메인 검증 + 서버 콜백이 필요해 범위 밖이다. 버튼을 넣지 않았다.
서버 엔드포인트(`POST /api/v1/auth/apple`)와 `authApi.exchangeAppleIdToken` 은 이미 있으므로,
Service ID 가 생기면 `src/api/socialLogin.ts` 에 provider 하나만 추가하면 된다. 붙일 때 "요청이
진행 중이면 다른 소셜 버튼도 잠근다"(iOS e3b2971 `isRequestInProgress`)를 `LoginPage` 의 `busy` 에
합류시킬 것 — 구글 GIS 렌더 버튼만은 못 잠근다.

---

## 4. 구조

```
src/
  main.tsx  App.tsx          라우트 테이블 + AuthGate + AppShell
  config/                    env · 상수 · SampleData 목업(iOS 문구 그대로)
  theme/                     CSS 커스텀 프로퍼티 토큰 + 전역 스타일
  api/                       wire 어댑터(snake_case 그대로) + client 파사드
  stores/                    zustand — auth · stage · shorts(팩토리) · morningCall · toast
  domain/                    순수 TS — React/fetch 무의존, 단위 테스트가 가장 쉬운 계층
  hooks/                     제스처·스냅·무한스크롤 재사용 행위
  components/                도메인 무지(dumb) 공용 UI
  i18n/                      화면 번역 — locale.ts(로케일·translate·format) · locale.<lang>.ts 사전 다섯 · LocaleProvider
  call/                      실시간 계층 (자체 경계를 가진 feature 모듈)
    rtc/                     rtcVoiceSession(전략) · speechActivity(옵저버) · audioContext
    media/                   callMediaCache(싱글턴+LRU) · CallVideoStage
    useCallTurn.ts           턴 상태머신
    useVoiceReplay.ts        지나간 턴 다시 듣기(회선 밖 <audio> 체인)
  pages/                     화면 조립
```

### 번역

- 화면은 **의미 키**만 넘긴다: `area.item` 또는 `area.group.item`, 각 단 lowerCamel(`common.close`,
  `call.result.profileHint`). 규칙 정본은 `docs/superpowers/specs/2026-10-22-i18n-semantic-keys-design.md`.
- 사전은 언어마다 파일 하나 — `src/i18n/locale.{ko,en,ja,hi,es}.ts`. 다섯 파일의 키 집합은 같고,
  조회는 `dict[key] ?? 키` 다(다른 언어로 폴백하지 않는다).
- 호출은 `t(key, params)`(훅 밖 모듈은 `Translate` 꼴 함수를 인자로 받는다). 값 안의 `{id}` 를 params 로
  바꾸고, 한국어 값에만 `{name|이|가}` 조사 토큰을 적는다(받침 보고 하나를 고른다). 화면 코드는 로케일을
  비교하지 않는다.
- **새 문구 = 의미 키 + 같은 커밋에서 다섯 사전 모두.** 한국어 값이 화면 문구다.
- 도메인·API·스토어는 문장 대신 키를 돌려주고, 변수로 넘기는 키 목록을 `*_KEYS` 로 내보낸다
  (`keyCoverage.test.js` 가 펼친다). 서버가 준 문자열(캐릭터·상품·서버 오류 문장)은 번역하지 않는다 —
  키와 서버 문장이 한 상태에 섞이면 `displayText(t, x)` 로 키만 번역한다.
- `keyCoverage.test.js` 가 막는 것: 의미 키 꼴이 아닌 키, 다섯 사전 중 하나라도 빠진 키, 사전끼리 다른
  키 집합, 언어마다 다른 자리표시자·줄바꿈 수, 한국어 외 사전 값의 한글.
- 개발 빌드는 사전에 없는 키를 `console.error('[i18n] missing', key)` 와 `window.__missingI18n` 에 남긴다.
- 이 규칙은 예전의 "한국어 문장을 `t()` 로 감싸고 en·ja 사전에 추가" 규칙을 대체한다.

의존 방향은 항상 안쪽(도메인)으로 향한다:
`pages → features/components → hooks → stores → (domain ← api)`.

주요 패턴: 옵저버(`speechActivity.onTransition`, `rtcVoiceSession.subscribe`),
전략(TTS 경로 선택, variant 선택), 팩토리(`createShortsStore`), 어댑터(`api/*`),
상태머신(`useCallTurn`), 파사드(`api/client.ts`).

### 라우팅

`RootGate` + `AuthGate` 가 iOS `dokilabsApp`/`AppRootView` 의 게이트 순서를 재현한다:
**강제 업데이트**(`web.min_version` 미달, 로그인보다 앞) → 로그인 안 됨 → `/login` →
회원 && 재동의 필요 → 약관 동의 화면 → 회원 && 신규 && 닉네임 없음 → 프로필 설정 → 앱.
강제 업데이트·약관 동의·프로필 설정은 **라우트가 아닌 제자리 게이트**라 딥링크 포함 전 경로를
막는다. 게스트는 동의·프로필을 거치지 않는다. 시작 시 `GET /app/config`·`GET /terms` 를 함께
받아 둔다(둘 다 실패해도 앱은 뜬다). 약관은 동의 화면이 스스로 다시 시도한다(quirk 14).

`/`는 이 게이트 앞의 공개 랜딩이다. 세션이 없는 방문자는 캐릭터 목록을 둘러본 뒤 게스트로
바로 시작하거나 로그인할 수 있고, 기존 회원·게스트는 `/explore`로 곧장 이동한다. 1024px 이상
앱 화면에서는 하단 탭 대신 왼쪽 사이드바를 쓰며, 탐색·숏츠 플레이어·통화처럼 세로 미디어가
중심인 화면만 모바일 폭을 유지한다.

| Route | iOS | 하단바 |
|---|---|---|
| `/` | 공개 웹 랜딩 | – |
| `/login` | LoginView | – |
| `/explore` | .explore | **투명 오버레이**(iOS overlayHeight 74) |
| `/shorts`, `/shorts/player?start=` | .shorts, .shortsPlayer | 표시 / 숨김 |
| `/chat`, `/chat/:characterId`, `/following` | .chat, .chatRoom, .following | 표시 / 숨김 / 숨김 |
| `/characters/:id` | .profile | 숨김 |
| `/my`, `/my/settings`, `/my/plans`, `/my/morning-call` | .settings 계열 | 표시(plans 만 숨김) |
| `/my/payments`, `/payments/return`, `/payments/billing-return` | 웹 결제 | 숨김 |
| `/identity-verification`, `/identity-verification/return` | 웹 본인인증 | 숨김 |
| `/call/:cid/stage` → `/call/:cid/connecting?stage=N` → **replace** `/call/:cid/video?stage=N` | 통화 3단계 | 숨김 |

### PortOne V2 결제·본인인증

브라우저는 `@portone/browser-sdk/v2`로 KCP 보안창만 연다. 가격·주문번호는 서버가 만들며,
SDK 성공값만 보고 크레딧이나 멤버십을 지급하지 않는다. 복귀 후 서버가 PortOne 단건 조회로
상태·금액·통화를 검증해 멱등하게 확정해야 한다.

프론트가 기대하는 backend2 계약은 다음과 같다.

| Method | Path | 역할 |
|---|---|---|
| `GET` | `/api/v1/credits/packages` | 서버 가격표 조회 |
| `POST` | `/api/v1/payments/prepare` | `credit_package_id`로 주문과 PortOne 공개 설정 생성 |
| `POST` | `/api/v1/payments/{orderId}/complete` | PortOne 조회·금액 검증 후 크레딧 멱등 지급 |
| `GET` | `/api/v1/members/me/payments` | 크레딧 적립·사용 내역 |
| `POST` | `/api/v1/payments/{orderId}/cancel` | 미사용 결제 취소 |
| `GET` | `/api/v1/identity/config` | 본인인증용 PortOne 공개 설정 조회 |
| `POST` | `/api/v1/identity/verify` | PortOne 인증 조회·연령 계산 후 회원 귀속 |
| `GET` | `/api/v1/identity/me` | 현재 회원의 인증 상태 조회 |

결제 이벤트 웹훅은 별도 공개 엔드포인트에서 서명을 검증한 뒤 동일한 멱등 처리기로 합류한다.
모바일 redirect 중 앱이 닫혀도 웹훅이 최종 상태를 맞춘다. 로컬 backend2에는 아직 구독 API가
없으므로 웹도 멤버십 진입점을 숨긴다(`SUBSCRIPTIONS_ENABLED=false`).

connecting→video 가 `replace` 라 history 는 픽커 경유 `[원래 화면, 픽커, 통화]`, 여자친구 직행
`[원래 화면, 통화]` 가 된다. 통화 종료 시 **`navigate(-1)` 이 픽커로**(직행은 온 자리로) 돌아간다
(iOS `videoCallReturnScreen = .callStagePicker` — 재도전·다음 단계를 바로 잇기 위해). `direct=1` 은
새로고침으로 히스토리가 비었을 때의 폴백 목적지(직행 `/chat`, 아니면 픽커)만 가른다.
연결 화면은 `voice=<key>` 로 열어 둔 회선을 통화 화면에 넘긴다(`src/call/voiceSessionHandoff.ts`).

**여자친구는 픽커를 건너뛴다**(iOS `openVideoCall`): `src/call/openVideoCall.ts` 가 관계 캐시와
서버 단계를 `routeForCall` 로 병합하고(둘 다 없으면 프로필을 기다린다 — 콜드 스타트), 서버
카탈로그의 열린 단계 중 직전 것을 뺀 하나를 뽑아(`lastCallStage`) 바로 `/connecting?stage=N&direct=1`
로 간다. 카탈로그 검증 실패는 픽커 폴백이 아니라 토스트(fail-closed).

---

## 5. 통화(실시간) 계층 요약

```
진입   GET /characters/{id} (no-cache, 15s) → 서버 stages[] 카탈로그(검증·정렬·nextPlayable, fail-closed)
      → 연결 화면: 회선 connect() ‖ 미디어 [인사, idle(good), speaking, 행동, (여친) 타 단계 idle]
        를 fetchNow 로 한 편씩(마감 15s / 여친 40s, 최소 2.5s), 남은 것은 startDraining
      → 회선을 voiceSessionHandoff 로 통화 화면에 넘긴다

연결   GET /gateway/api/config
      → RTCPeerConnection + addTransceiver("audio", recvonly)   ← 마이크 안 씀, 권한 프롬프트 없음
      → non-trickle ICE 대기(complete 또는 첫 후보 + 500ms, 상한 5s)
      → POST /gateway/api/session {sdp, type:"offer", client_id}
      → setRemoteDescription(answer)
      → ontrack: <audio muted> 부착 + WebAudio(Source→Analyser→Gain→destination)

첫 마디 POST /conversations/{id}/calls 성공 → 회선 최대 2s 대기
      → POST /conversations/{ref}/opening:stream
        (tts_client_id 는 회선이 붙었으면 항상 실음)
      → 저작 첫 마디: output_ready 한 프레임(accepted 없음), 소리는 회선으로(서버가 발행본을 흘린다)
      → 생성 첫 마디: 일반 턴과 같은 accepted → draft → output_ready, 소리는 회선으로

턴    send() → stopSpeech()(끼어들기: setMuted(true) + POST /gateway/api/session/{sid}/flush + noteRemaining(0))
      ① 스트리밍 우선: POST /conversations/{ref}/messages:stream (SSE, 바이트 경계 파싱)
         runConversationTurn: POST 최대 4회(0.5/1/2s+jitter, 상한 10s), 끊기면 2s 뒤
         GET …/turns/{id}/events + Last-Event-ID 재수신. accepted/draft seq/attempt 는
         domain/conversationTurnState 가 검증(위반 → 초안 폐기 + 복구)
         accepted    → setMuted(false)
         draft_delta → StreamTextPacer 가 **글자 단위 20자/초**(220자 밀리면 최대 2배, 문장 경계 0.35s 쉼)로
                       흘리고, 문장 경계(종결부호 뒤 공백)마다 버블 하나(ID 추적) + 꼬리는 provisional
         output_ready → finishInput · followup-clip 선택 · drain 뒤 정본을 문장으로 재분할해
                        **추적 중인 ID만** 정합 · speechDispatchDone · onReplyLanded(턴 소진 판정)
      ② 404 ‖ CHAT_STREAM_NOT_AVAILABLE ‖ OPENING_NOT_AVAILABLE 만 기존 POST 로 폴백
         (409 ASSESSMENT_BACKLOG 등은 재시도). 부분 수신 뒤 오류면 재전송하지 않는다.
      → 연결됨 ? 서버 사슬이 접수한 소리가 WebRTC 로 : 응답 audio_url 을 <audio> 로 재생
        스피커 OFF 는 음소거만 — 회선 Gain 0 · 파일 <audio muted>; 서버 합성·발송·원장은 그대로(다시 듣기 가능)
      → POST /characters/{id}/followup-clip {reply_text, user_message, stage} (8s)
           kind "speaking" → 즉시 1.0배속, 무음 0.8s + 발송 완료 후 컷, 틈 사이 재발화 시 되살림
           kind "emotion"  → **고른 즉시** 1.4배속
      → 남은 발화 판단: 200ms 마다 GET /gateway/api/sessions 의 busy ‖ queue_len>0 → noteRemaining(0.4/0)

종료   턴 소진 → 자막 끝 → 5s → "N번의 대화를 모두 썼어요" 팝업 [결과 보기]
      → 결과 보기 → "대화가 끝났어요" 덮개 → POST /calls/{id}/end (60s)
      → final_dialogue 를 같은 페이서로 흘린 뒤 결과 → 성공이면 프로필 재조회 + catalog.nextPlayable
      정산 없이 나가기(헤더 뒤로 → 확인창 · "나중에 보기" · 게스트 벽) → POST /calls/{id}/abandon (응답 안 기다림)
      여자친구 자유 통화는 확인창 없이 바로 abandon. 통화 id 를 받은 뒤 GET …/messages 로 지난 통화
      (call_id 있는 행, 사진 제외)를 받아 대화 기록 패널 앞에 "이번 통화" 구분선과 함께 붙인다 — 턴 수·
      오프닝·자막은 이번 통화 메시지만 본다

회선   connectionState failed/closed → teardown → 1·2·4·8·8…s 백오프로 connect 반복(같은 client_id,
      이전 세션 DELETE 없음 — 게이트웨이 1분 유예). disconnected 는 방치. 백오프 구간의 턴은 mp3 폴백.

정리  speechActivity.detach · 타이머 clear · 재연결 타이머 clear · callMediaCache.stopDraining
      · DELETE /gateway/api/session/{id} · pc.close · AudioContext.close   (탭 종료는 pagehide 에서 keepalive DELETE)
```

**스피커 토글**은 입력 줄의 장식용 마이크 버튼 뒤에 선다(`volume_up`/`volume_off`,
aria `스피커 끄기`/`스피커 켜기`). 기본 ON 이고 이 통화에만 살며 저장하지 않는다.
**하는 일은 음소거뿐이다** — 회선은 Gain 만 0 으로 내리고(`setSpeakerEnabled` —
`gain = !muted && speakerEnabled ? 1 : 0`. 끼어들기의 `setMuted` 는 그대로 `track.enabled` 를
끈다), 회선 밖 파일 재생은 `element.muted` 로 튼다(껐다 켜면 재생 중이던 파일도 그 자리에서
소리가 돌아온다). `turn.stopSpeech()`(flush·setMuted)를 부르지 않고, 서버로 보내는 것도
달라지지 않는다 — 회선이 붙어 있으면 `tts_client_id` 는 그대로 실린다. 그래서 꺼 둔 동안의
대사도 원장에 남고, 다시 듣기로 들을 수 있다. 재생 중이던 다시 듣기도 끊지 않는다.

**다시 듣기**는 회선으로 지나가 사라진 소리를 서버 원장에서 되받는 경로다.
`GET …/turns/{turnId}/voice` 로 매니페스트(`{turn_no, parts:[{seq,url}]}`)를 받고, 각 파트를
Bearer 로 받아(`apiFetchBlob`) Blob → objectURL → 파트마다 `<audio>` 하나를 `ended` 로 잇는다
(`src/call/useVoiceReplay.ts`, 규칙은 `src/domain/callTurnVoice.ts`). 버튼은 **턴당 하나**
(그 턴의 마지막 캐릭터 문장)로 대화 내용 시트 행과 접힌 최신 자막 버블 옆에 뜨고, 전송 중·
첫 마디 중·자막이 흐르는 중·말하는 중에는 비활성이다. 스피커가 꺼져 있어도 누르면 재생한다
(명시적 제스처). **회선은 건드리지 않는다** — `voice.setMuted`·flush 를 부르지 않고, WebAudio
그래프 밖의 `<audio>` 라 립싱크 클립도 붙지 않는다. 오류는 `VOICE_TURN_NOT_READY` →
"아직 준비 중이에요…", `VOICE_TURN_NOT_FOUND` → "이 대사의 소리는 남아 있지 않아요.",
나머지는 일반 실패 문구다. 비스트리밍 폴백 턴은 턴 id(`x-chat-turn-id`)가 없어 응답
`audio_url` 이 있을 때만 다시 들을 수 있다.

**AudioContext 는 단계 선택 화면의 CTA(사용자 제스처)에서 만든다.** 제스처 밖에서 만들면
`suspended` 로 태어나 WebAudio 그래프가 무음이 된다.

**Chrome 함정**: 원격 스트림을 `HTMLMediaElement` 에 붙이지 않으면 `createMediaStreamSource`
가 무음을 낸다. 그래서 `<audio muted>` 에 붙여 두고 소리는 WebAudio 가 낸다
(`streaming-gateway/eval/web/js/session.js` 에서 검증된 사실).

---

## 6. 알려진 패리티 quirk

의도적으로 iOS 와 맞춘 것들이다. 고치려면 **양쪽을 함께** 고쳐야 한다.

1. **재도전은 서버에 기록되지 않는다.** 결과 화면의 '다시 도전하기'/'다음 미션' 은 화면
   상태만 비우고 `POST /conversations/{id}/calls` 를 다시 부르지 않는다. 그래서 재도전 판에서
   고백해도 단계가 오르지 않는다. iOS `VideoCallView.restartConversation` 과 같은 동작이다.
2. **사진 잠금해제 API 를 부르지 않는다.** 잠긴 사진은 원본 URL 이 그대로 오고 화면이
   블러(22px) + 자물쇠 + "{cost} 크레딧으로 보기" 로 가릴 뿐이다. **표시이지 보호가 아니다.**
   서버가 blurred 본을 따로 내려주면 그때 블러를 걷는다.
3. **크레딧 잔액은 `/members/me`와 결제 완료 응답만 신뢰한다.** 결제창 성공값으로 로컬 잔액을
   더하지 않는다. 서버가 PortOne 상태·금액을 확인하고 멱등 지급한 뒤 돌려준 `credit_balance`로
   갱신한다. `PAYMENTS_ENABLED=false`는 PG 장애·심사 중 진입점을 감추는 긴급 중단 스위치다.
5. **레거시 재생 계획(`playback`)을 읽지 않는다.** reaction→speaking→followup, reverse_url
   부메랑은 iOS `VideoCallView.swift:1093` 의 이른 `return` 뒤에 있는 죽은 코드다.
   실제 엔진은 idle 루프 + 턴당 오버레이 클립 하나다.
6. **목소리는 서버가 정한다.** 세션을 열 때 플랫폼(api-svc)이 캐릭터의 Voice UUID 를 chat-svc run 에
   pin 하고, WEB 은 목소리 식별자를 보내지도 알지도 않는다. iOS 와 같다.
7. **회선이 죽으면 스스로 다시 붙는다(iOS d7b116f).** `RTCPeerConnection.connectionState` 가
   `failed`/`closed` 일 때만 teardown → connect 를 1·2·4·8·8…초 백오프로 반복하고
   (`domain/retryBackoff.voiceReconnectDelayMs`), `disconnected` 는 ICE 자가복구에 맡겨 상태도 바꾸지
   않는다. 사용자가 나간 `close()` 는 재연결을 막는다. 게이트웨이가 세션을 1분 유예로 잡아 두므로 같은
   `client_id` 로 다시 붙으면 서버 발화 경로가 이어진다. 첫 연결 실패는 재연결하지 않는다(iOS 동일).
   백오프 구간의 턴은 mp3 폴백으로 간다(웹만). resume/409 는 여전히 미구현.
8. **액세스 토큰이 만료되면 리프레시로 회전한다.** 401 이면 `POST /auth/refresh` 로 세션을
   살리고 정확히 한 번 재시도한다. **회원 세션은 게스트로 강등되지 않는다** — 리프레시까지
   실패하면 토큰을 지우고 로그인 화면으로 보낸다(iOS 804cd4f 가 예전의 "게스트 강등"을
   로그인이 7일마다 풀리던 버그로 규정). 게스트는 예전처럼 재발급한다.
9. **`GET /conversations/{id}/messages` 의 응답 순서에 기대지 않는다.** 예전 주석은 "최신순으로 오니
   뒤집는다"였는데 실제 응답은 오래된 순이라 방을 다시 열면 거꾸로 쌓였다(iOS f1d734b).
   `domain/conversationHistory.ts` 가 `created_at` 오름차순(동시각은 id, 시각이 비면 받은 순서)으로 정렬한다.
10. **`.divider`(통화 시작/종료 구분선) 버블은 생성되지 않는다.** 라이브 iOS 도 샘플
    픽스처에만 있고 실제로 만들지 않는다 — 렌더 코드만 남겨 뒀다.
11. **스테이지 목록은 서버 카탈로그가 유일한 원본이다.** `GET /characters/{id}` 의 `stages[]`
    (index/label/kind/unlocked)를 `domain/callStageCatalog.ts` 가 검증해 픽커·옷장·진입·다음 단계가
    전부 그것만 쓴다. 보너스(4+)도 서버가 열었으면 그대로 뽑히고 갈아입힌다. 못 받으면 fail-closed
    (픽커 "다시 시도", 진입 토스트). 예전의 로컬 1..3 생성은 없어졌다(iOS 39c6dd3).
12. **프로필의 하트(팔로우)는 웹이 API 를 부른다.** iOS `ProfileView.toggleFollow` 는
    로컬 상태만 바꾼다(탐색 카드에서는 iOS 도 API 를 부른다). iOS 쪽 누락으로 보고
    웹은 서버 계약을 따른다.
13. **동의 기록의 원본은 서버다.** 웹·iOS 모두 `GET/PUT /api/v1/members/me/consent`와
    `PATCH /api/v1/members/me/consent/marketing`을 사용한다. localStorage/UserDefaults는 네트워크
    장애 때의 폴백 캐시일 뿐이다. 서버 기록이 없는 기존 회원에게도 다시 동의를 받아 시각·버전·
    출처를 남기며, 마케팅 철회와 재동의는 서버 감사 이력에 누적한다.
14. **`GET /api/v1/terms`는 백엔드 DB가 원본이고, `/app/config`는 공개 허용 키만 제공한다. `/notices`는 아직 없다.**
    웹은 iOS 와 같이 약관 API 실패 시 번들 약관으로, 나머지는 빈 설정 → 내장 폴백
    (`game.*` 10/3), 빈 공지로 degrade 한다. `price.*` 는
    폴백이 **0** 이다 — 가격을 앱에 박지 않는다는 iOS 원칙 그대로다(결제가 없는 동안은 quirk 3 이
    가격 자체를 감춘다). 원격 설정은 `localStorage['dokilabs.remoteConfig']` 에 캐시된다.
    약관 동의 화면은 `requiredDocumentsReady` 가 아니면 스스로 `GET /terms` 를 0·1·3초에 세 번
    두드리고(`domain/retryBackoff.termsRetryDelayMs`), 그래도 없으면 '약관을 불러오지 못했어요 · 다시 시도'
    를 띄운다(iOS 035e54b). 본문 없이 동의를 받지는 않는다. `termsStore.refresh` 는 성공 여부를 돌려주고
    동시 호출은 한 요청으로 합친다.
15. **강제 업데이트는 `web.min_version` 만 본다.** `app.min_version` 은 iOS 바이너리 번호라 웹에
    적용하지 않는다. 현재 버전은 빌드타임 `__APP_VERSION__`(package.json) 이고, 미달이면
    로그인보다 앞에서 "새로고침" 전면 화면이 뜬다. 값이 비면 게이트 없음.
16. **루트 게이트 전환(로그인·약관·프로필·앱)은 진짜 크로스페이드가 아니라** 들어오는 게이트의
    0.2s 페이드인이다(iOS `.animation(.easeInOut(0.2))` 근사).
17. **신고·차단은 성패 불리언만 돌려준다.** iOS `ModerationAPI` 와 같이 실패 사유를 구분하지 않는다.
18. **게스트 한도는 앱 전체 한 주머니다.** 통화 3마디(`game.guest_call_turn_limit`)·숏츠 3편은
    캐릭터·통화·세션과 무관하게 `localStorage` 에 누적되고, 로그인·부트스트랩 시 지운다.
19. **엣지 스와이프 뒤로가기 목적지**는 `src/domain/edgeBack.ts` 가 정한다(iOS `edgeBackTarget`).
    `/shorts/player → /shorts` 만 iOS(`.settings`)와 다르다 — 웹은 그리드에서만 진입한다.
    탭 루트·로그인·통화 연결/통화 화면은 받지 않는다.
20. **남은 발화 시간을 초 단위로 모른다.** 다리를 걷어낸 뒤 게이트웨이는 busy/queue_len 만 안다 —
    컷 타이밍에는 충분하지만 "0.3초 남았으니 마무리" 같은 미세 조정은 못 한다(iOS 동일).
21. **`isSending` 은 접수 왕복(전송 → output_ready)만 막는다.** 캐릭터가 말하는 중에는 보낼 수 있고,
    보내는 순간 하던 말을 끊는다(끼어들기). 고백·정산은 자막이 다 흐른 뒤(`subtitlePresenting=false`)에만.
22. **결과 화면의 등장·픽커 카드·옷장 캐러셀·도트의 스프링은 CSS cubic-bezier 근사**다
    (iOS `spring(response:dampingFraction:)`). 진입 소개의 타이핑(`TypedText`)은 글자별 구두점 쉼이 있어
    JS 타이머로 돈다.
23. **숏츠 그리드는 3열 masonry, 피드는 끝이 없다.** 칸 높이는 `width / aspect × 0.82`(비율 [0.45, 1.6]
    클램프, 없으면 9/16)이고 가장 짧은 열에 붙인다(`domain/masonry.ts`, append-only). 서버가
    `has_more=false` 를 주면 같은 목록을 한 바퀴 더 잇는다(`cycles`, 키 `${cycle}-${id}`) — 그리드는
    끝 6칸, 플레이어는 끝 2편 앞에서. 사진 쇼츠(`media_type=image`)는 `<img>` 로 그린다.
24. **프로필 그리드는 갤러리 게시글만이다.** 같은 영상이 게시글·숏츠로 두 번 뜨던 것을 iOS 1152ea9 가
    걷어냈다. 영상 게시글의 타일은 첫 프레임 캡처(`VideoThumbnail`, 실패 시 1/2/4/8s 4회 재시도).
25. **신고·차단 진입점 3곳** — 프로필 헤더 ellipsis(캐릭터), 숏츠 레일 ellipsis(숏츠), 채팅 캐릭터 버블
    롱프레스 500ms(메시지, 원문 snapshot 동봉). 차단하면 숏츠는 피드 재로드, 프로필은 뒤로.
26. **정산 없이 나가면 서버 판도 닫는다(iOS aa36697).** 결과가 나오기 전의 헤더 뒤로가기는 "통화를
    끝낼까요?" 확인창을 거치고(iOS bb517df), [나가기]·wrapup "나중에 보기"·게스트 벽 "돌아가기"는
    `POST /calls/{id}/abandon` 을 응답을 기다리지 않고 쏜 뒤 떠난다. 결과 화면을 본 뒤의 나가기는 그냥
    돌아간다. 브라우저 뒤로가기(popstate)도 라우터 blocker를 통해 같은 확인창과 abandon을 탄다.
    여자친구 자유 통화는 도전이 아니라 전화라서 확인창 없이 바로 abandon 한다.
27. **턴 소진은 묻는다(iOS 9ebcb96).** 마지막 답의 자막이 끝나고 5초 뒤 "N번의 대화를 모두 썼어요"
    팝업 — [결과 보기]를 눌러야 정산으로 간다. 고백 버튼의 턴 조건(`confess_after_turns`)은 뺐다
    (iOS bb517df) — 몇 마디 만에 고백하는 것도 이 판의 선택이다. 단 `remainingTurns > 0` 은 iOS 그대로
    남아 있어 팝업 뒤에는 고백이 실제로 안 된다(iOS 후속).
28. **스테이지 소개 장의 배경은 영상 한 벌이다(iOS c81d6ec).** `CallStorylineSheet` 가 픽커 카드가 틀던
    `clipUrls[stage]` 를 `stageVideo` 로 받아 소개 장들 뒤에 한 번만 깔고 반복하며, 규칙 장에서는 0.25s 로
    걷고 일시정지한다. 장마다 다른 것은 글자뿐이라 서버 `intro[].image` 는 읽지 않는다. 영상이 없으면
    `stagePhoto` 한 장 고정. 재생 URL 은 시트가 열릴 때 `callMediaCache.playbackUrl` 로 한 번 고정한다 —
    재생 중 원격→로컬로 갈아 끼우면 첫 프레임으로 되감긴다.
29. **고객센터는 시트다(iOS e2a6a62·898f5db).** 설정 상세 '고객센터'와 MY 탭 '고객문의'가 같은
    `SupportSheet` 를 연다 — FAQ 5문답(iOS·AND 와 글자 그대로 같다) 뒤에 메일 카드. 주소는 서버 설정
    `support_email`, 폴백 `owner@example.com`.
30. **숏츠 영상은 `contain` 고정(iOS e76cddd), 사진도 예열한다(iOS 13305c4).** 세로 영상을 꽉 채우면
    잘린 부분이 노치·주소창에 걸린다. 다음 편 예열은 사진이면 `new Image()`, 영상이면 `<video preload>`.
    상단 뒤로·하단 오버레이는 `env(safe-area-inset-*)` 만큼 띄운다. 갤러리·좋아요 뷰어의 나가기도 숏츠와
    같은 좌상단 꺾쇠다(iOS 0002111).

### 웹이라서 다른 것 (의도한 차이)

1. **숏츠·탐색 영상은 음소거로 시작한다.** 브라우저 자동재생 정책이라 피할 수 없다.
   소리는 iOS 와 같은 자리의 레일 음소거 토글로 켠다.
2. **모닝콜은 저장만 된다.** iOS 는 로컬 알림을 실제로 예약하지만 브라우저는 탭이 닫혀
   있으면 아침에 아무 일도 못 한다(Web Push 는 스코프 밖).
3. **미디어 캐시가 메모리다.** iOS 는 디스크에 2GB 까지 두지만 웹은 `fetch → Blob →
   objectURL` 이라 탭이 살아 있는 동안만 유지되고 상한도 훨씬 작다(LRU revoke).
4. **구글 버튼은 GIS 공식 렌더 버튼이다.** iOS 식 흰 캡슐로 못 바꾼다 — 백엔드가 ID
   토큰을 소비하고, 커스텀 버튼 + `prompt()` 는 서드파티 쿠키 차단 환경에서 조용히
   실패하며, 렌더 버튼 재스타일은 브랜딩 약관 위반이다.
5. **알림 설정의 시스템 행이 안내로만 남는다.** iOS 는 OS 설정 딥링크였다. 마케팅 ON 인데
   OS 알림이 꺼져 있을 때의 얼럿, 푸시 토큰 등록(`/me/push-token`)도 웹 푸시가 범위 밖이라 없다.
6. **통화 중 문서 이탈은 브라우저 기본 경고다.** 앱 안의 뒤로가기(popstate)는 기존 통화 종료
   확인창으로 막을 수 있지만, 새로고침·탭 닫기는 브라우저 보안 정책상 커스텀 모달을 띄울 수 없다.
   이 두 동작만 브라우저가 제공하는 기본 이탈 경고를 쓴다.
7. **앱 정보의 오픈소스 목록은 웹 런타임 의존성 4종이다.** iOS 는 SPM 6종. 스토어 버튼 자리는
   "새로고침"이다.
8. **가입 프로필의 생년월일은 브라우저 네이티브 `<input type="date">`** 다(iOS compact DatePicker).
9. **숏츠 플레이어는 활성 ±2편만 DOM 에 두고, 순환은 20바퀴까지다.** iOS 는 `LazyVStack` 이 알아서
   내려놓지만 웹 `<video>` 는 페이지당 하나가 통째로 살아 있어 렌더 윈도(`SHORTS_RENDER_WINDOW`)로
   자른다(밖은 같은 높이 빈 칸). `SHORTS_MAX_CYCLES` 는 무한 스크롤이 무한 DOM 이 되는 걸 막는 웹 가드다.
10. **프로필에서 숏츠를 부르지 않는다.** iOS 는 그리드에서 뺀 뒤에도 `GET /shorts?character_id` 요청이
    미사용으로 남아 있다. 웹은 요청 자체를 없앴다 — 화면은 같고 네트워크 한 줄이 적다.
11. **롱프레스는 Pointer Events 500ms/10px** 로 만든다(iOS `contextMenu`). 브라우저 기본 컨텍스트 메뉴는
    버블 위에서만 막는다.
12. **무음 영상에서 음소거 버튼을 눕히지 않는다.** iOS(b6a82c9)는 오디오 트랙이 없는 영상에서 버튼을
    흐리게 두고 탭을 무시하지만, 브라우저는 오디오 트랙 유무를 믿을 만하게 알려 주지 않는다
    (`audioTracks` 는 Safari 만, `webkitAudioDecodedByteCount` 는 재생이 진행돼야 하고 음소거 시작에선 안 잡힌다).
    사진 쇼츠는 애초에 버튼이 없다.
13. **고객센터 시트는 메일 주소를 글자로 노출한다.** 메일 클라이언트가 없는 브라우저에서 `mailto:` 는
    아무 일도 안 하므로, 선택·복사할 수 있게 둔다.
14. **통화 화면의 스피커 토글과 "다시 듣기"는 웹 전용이다(2026-09-10).** 사용자 결정으로 웹을 먼저
    내고 iOS 는 후속이라, 그때까지는 웹에만 있는 화면이다. 토글은 통화 단위 상태이고 저장하지
    않는다(기본 ON, 페이지가 통화마다 리마운트된다). 토글은 **음소거만** 한다 — 서버 합성·발송은
    그대로라 꺼진 동안의 대사도 다시 듣기가 된다. 다시 듣기는 api-svc 가 중계하는 voice-svc
    저장본이라 회선·스피커 상태와 무관하게 눌린다.

(예전의 웹 전용 추가물 — 탐색 검색 버튼·MY 로그아웃 행·일회성 "소리 켜기" 오버레이·
오디오 기반 "말하는 중" 배지 — 는 iOS 패리티로 제거했다. 마이크 버튼은 iOS 와 같은
장식용 토글이고, 발화 감지는 클립 컷 타이밍에만 쓴다. **예외는 위 14번의 스피커 토글·다시 듣기**
— 제거했던 웹 전용 오디오 UI 를 되살린 것이 아니라, iOS 도 뒤따르기로 하고 웹을 선행시킨
2026-09-10 결정이다.)

---

## 7. 스모크 체크리스트

- 게스트 발급 → 이후 요청에 `Authorization: Bearer` 가 붙는지
- 게스트 토큰을 지우고 요청 → 401 후 게스트 재발급 + **정확히 한 번** 재시도
- 회원 액세스 토큰을 깨뜨리고 요청 → 401 → `POST /auth/refresh` 1회 → 원 요청 재시도 성공, 로그인 유지
- 리프레시 토큰까지 깨뜨리고 요청 → `/login` 으로, 게스트 재발급 **없음**
- 게스트로 MY 탭 → "로그인할까요?" 게이트, `/members/me`·`/likes/*`·`/following` 미호출
- 신규 회원 → 약관 동의 → 프로필 설정(닉네임 없을 때만) → 앱; 서버 동의 기록이 없는 기존 회원도 재동의
- 설정 상세 8행(알림·계정·개인정보·차단·공지·고객센터 시트·앱 정보·약관) 전부 열림, 로그아웃 확인 얼럿
- MY 탭: 멤버십 배너 없음, 크레딧 칩은 눌러도 무반응, 설정 메뉴는 '고객문의' 한 줄 → 고객센터 시트(FAQ 5 + 메일 카드),
  `/my/plans` 직행은 `/my` 로
- 백엔드를 내린 채 신규 회원으로 동의 화면 진입 → `GET /terms` 3회(0·1·3초) → '다시 시도' → 백엔드 올리고 누르면 버튼 활성
- 좌측 가장자리에서 오른쪽 스와이프 → 프로필/채팅방에서 뒤로, 통화 화면·탭 루트에선 무반응
- 스와이프/더블탭 → `POST /explore/{id}/swipe`, `POST /characters/{id}/follow` 발사
- 숏츠 스냅 페이징 → 콘솔에 자동재생 오류 없음, 활성 페이지만 재생
- 채팅 "안녕" 전송 → 7~12초 후 분할 버블(60초 타임아웃 미발동), 잠금 사진 블러
- 통화 진입: Network 에 `characters/{id}`(no-cache) → `call-clips` → `special-clips` 직렬, 연결 화면에서
  `gateway/api/config` → `session` 200, `chrome://webrtc-internals` 에서 connected + inbound audio
- 첫 마디가 `opening:stream` 으로 오고(저작본은 `output_ready` 한 프레임), 소리는 회선으로 온다(2026-09-17 부터 `audioUrl` 없음)
- 자막이 **글자 단위·문장별 버블**로 흐르고, 응답 중 전송하면 즉시 소리가 끊기며 `session/{id}/flush` 200
- `/bridge` 요청 0건, 200ms 마다 `gateway/api/sessions` 폴링, OFF 엣지에 speaking 클립 컷
- `docker compose stop` 으로 gateway 중단 → 다음 턴이 `audio_url` mp3 폴백으로; 다시 올리면 8초 안에
  `POST /gateway/api/session`(같은 client_id, 이전 세션 DELETE 없음) 후 회선 복귀, 백오프 중 나가면 이후 `POST` 0건
- 스피커 OFF → 소리만 안 남; `messages:stream` 요청에 `tts_client_id` 는 그대로 실리고 voice-svc 원장에 delivery 가 남는다(다시 듣기 가능)
- 스피커 OFF + gateway 중단 → 폴백 응답 `audio_url` 은 여전히 채워지고 `<audio>` 는 `muted` 로 재생
- 턴이 끝난(landed) 뒤 "다시 듣기" → `turns/{id}/voice` 매니페스트 + 파트마다 200 `audio/wav`, 재생 중 전송하면 즉시 정지,
  캐릭터가 말하는 중에는 버튼 비활성
- 오프닝(turn 0)도 "다시 듣기" 로 재생되고, 스피커가 꺼져 있어도 누르면 들린다
- 통화 이탈: 헤더 뒤로 → "통화를 끝낼까요?" → [나가기] → `POST /calls/{id}/abandon` + `DELETE /api/session/{id}`
  발사 + 남은 타이머·배경 다운로드 없음
- 턴 소진 → 자막 끝 → 5s → "N번의 대화를 모두 썼어요" → [결과 보기] → "대화가 끝났어요" → 결과 → 뒤로가기가 **픽커**로
- 픽커 카드 → 시트가 카드와 같은 클립을 배경으로 즉시 재생(새 mp4 요청 0건), 장을 넘겨도 배경 끊김 없음,
  규칙 장에서 배경 페이드아웃·일시정지
- 고백 → 결과 → `POST /calls/{id}/end`(60s) → 단계 갱신 → 결과 화면 "다음 스테이지로"가 카탈로그의 다음 열린 단계
- 게스트로 4번째 마디 전송 시 체험 벽, 게스트 통화 횟수 초과(403) 시 "체험 통화를 모두 썼어요"
- 숏츠 그리드 3열 masonry(칸 높이 제각각, 흰 배경, 우상단 사진/재생 배지), 사진 쇼츠가 이미지로 뜸,
  끝까지 내려도 바닥이 없고 DOM 의 `<video>` 는 5개 이하
- 게스트로 숏츠 4편째 → "여기까지가 미리보기예요" 벽, 로그인 버튼 → `/login`
- 탐색 카드를 넘길 때 이름·태그 패널이 카드와 함께 옅어지고 하트/CTA 탭이 드래그를 시작하지 않음
- 프로필 그리드에 숏츠 없음(`/shorts` 요청 0건), 갤러리 뷰어는 하트만(캡션 바 없음)·나가기는 좌상단 꺾쇠,
  헤더 ellipsis → 신고/차단 → 차단 시 뒤로
- 채팅방을 나갔다 다시 열면 이력이 오래된 것부터 아래로(최신이 맨 아래)
- 숏츠 세로 영상이 레터박스로 통째로 보이고, 다음 편이 사진이면 Network 에 그 이미지 요청이 2초 뒤 미리 나감
- 채팅 캐릭터 버블 500ms 롱프레스 → 신고 시트, 내 버블은 무반응
