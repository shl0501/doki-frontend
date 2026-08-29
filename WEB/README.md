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

# 통화(음성)까지 볼 때만 — gateway(:8090), audio-bridge(:8099) 등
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

---

## 2. 환경 변수 (`.env`)

| 키 | 기본값 | 설명 |
|---|---|---|
| `VITE_API_BASE_URL` | 빈 값 | backend2 주소. **비워 두면 same-origin** 이라 vite 프록시(`/api`→`127.0.0.1:8000`)를 탄다. 프로덕션에서는 `https://api.dokilabs.com` 처럼 절대 주소를 넣는다. |
| `VITE_GOOGLE_WEB_CLIENT_ID` | 빈 값 | 없으면 구글 버튼이 아예 안 뜬다(게스트는 그대로 동작). |
| `VITE_KAKAO_JS_KEY` | 빈 값 | 없으면 카카오 버튼이 안 뜬다. |
| `VITE_SPEECH_BRIDGE_POLL` | `0` | `1` 이면 발화 감지에 audio-bridge 폴링을 병행한다(iOS 패리티 비교용 디버그). |
| `VITE_TTS_DELIVERY` | `pull` | TTS 배송 전략. `pull`(기본, `/voice` 제품 API 로 발화 등록) 또는 `bridge`(iOS 원형 — `/bridge/speak`). |
| `VOICE_API_TOKEN` | 빈 값 | `/voice` 프록시가 **서버 사이드에서** 주입하는 Bearer 토큰. `VITE_` 접두어가 없어 번들에 실리지 않는다. |

### 테마

기본은 **라이트(iOS `AppTheme` 패리티)** 다. 기존 몰입형 다크는 토큰 세트로 남아 있어
`localStorage['dokilabs.theme']='dark'` 또는 `?theme=dark` 로 전환된다(`src/theme/theme.ts`).
iOS 에 토글 UI 가 없으므로 웹에도 없다. iOS 가 화면 단위로 다크를 강제하는 곳(로그인·탐색·
숏츠·프로필·통화·연결·결과·다크 시트)은 그 화면 루트의 `data-theme="dark"` 가 같은 일을 한다.

### 프록시가 필수인 이유

`vite.config.ts` 가 네 대상을 같은 오리진으로 끌어온다.

```
/api      → http://127.0.0.1:8000   (rewrite 없음 — 실제 경로가 /api/v1/...)
/gateway  → http://127.0.0.1:8090   (접두어 제거)
/bridge   → http://127.0.0.1:8099   (접두어 제거)
/voice    → http://127.0.0.1:8787   (접두어 제거, Authorization 서버 주입)
```

backend2 에는 CORS 미들웨어가 있지만 **streaming-gateway 와 audio-bridge 에는 없다.**
브라우저가 직접 부르면 preflight 에서 막힌다. 그래서 dev 프록시가 선택이 아니라 필수다.
프로덕션에 통화를 올릴 때도 같은 오리진 뒤에 두거나 게이트웨이/다리에 CORS 를 추가해야 한다.

---

## 3. 소셜 로그인 셋업 요건

게스트 로그인은 아무 설정 없이 동작한다. 나머지는 **콘솔 작업이 선행돼야 한다.**

### 구글 (GIS)

1. GCP 콘솔 → 사용자 인증 정보 → OAuth 클라이언트 ID → **웹 애플리케이션** 유형으로 새로 만든다.
   (iOS 가 쓰는 클라이언트는 iOS 유형이라 웹에서 못 쓴다.)
2. "승인된 자바스크립트 원본"에 `http://localhost:5173` 을 넣는다.
3. 발급된 ID 를 `.env` 의 `VITE_GOOGLE_WEB_CLIENT_ID` 와 서버(backend2)의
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
5. `.env` 의 `VITE_KAKAO_JS_KEY` 에 넣는다.

흐름: `Kakao.Auth.authorize` → `/login?code=...` 로 복귀 → 브라우저에서 kauth 토큰 교환 →
`POST /api/v1/auth/kakao`.

### 애플

Service ID + 도메인 검증 + 서버 콜백이 필요해 범위 밖이다. 버튼을 넣지 않았다.
서버 엔드포인트(`POST /api/v1/auth/apple`)와 `authApi.exchangeAppleIdToken` 은 이미 있으므로,
Service ID 가 생기면 `src/api/socialLogin.ts` 에 provider 하나만 추가하면 된다.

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
  call/                      실시간 계층 (자체 경계를 가진 feature 모듈)
    rtc/                     rtcVoiceSession(전략) · speechActivity(옵저버) · audioContext
    media/                   callMediaCache(싱글턴+LRU) · CallVideoStage
    useCallTurn.ts           턴 상태머신
  pages/                     화면 조립
```

의존 방향은 항상 안쪽(도메인)으로 향한다:
`pages → features/components → hooks → stores → (domain ← api)`.

주요 패턴: 옵저버(`speechActivity.onTransition`, `rtcVoiceSession.subscribe`),
전략(TTS 경로 선택, variant 선택), 팩토리(`createShortsStore`), 어댑터(`api/*`),
상태머신(`useCallTurn`), 파사드(`api/client.ts`).

### 라우팅

`AuthGate` 는 iOS `AppRootView` 의 3-way 게이트를 재현한다: 동의 기록 없는 **회원** →
약관 동의 화면(제자리 렌더, 전 경로 차단) / 회원·게스트 → 앱 / 그 외 → `/login`.

| Route | iOS | 하단바 |
|---|---|---|
| `/login` | LoginView | – |
| `/explore` | .explore | **투명 오버레이**(iOS overlayHeight 74) |
| `/search`, `/search/results?q=` | .search(Results) | 표시 |
| `/shorts`, `/shorts/player?start=` | .shorts, .shortsPlayer | 표시 / 숨김 |
| `/chat`, `/chat/:characterId`, `/following` | .chat, .chatRoom, .following | 표시 / 숨김 / 숨김 |
| `/characters/:id` | .profile | 숨김 |
| `/my`, `/my/settings`, `/my/plans`, `/my/morning-call` | .settings 계열 | 표시(plans 만 숨김) |
| `/call/:cid/stage` → `/call/:cid/connecting?stage=N` → **replace** `/call/:cid/video?stage=N` | 통화 3단계 | 숨김 |

connecting→video 가 `replace` 라 history 는 `[원래 화면, 픽커, 통화]` 가 된다.
통화 종료 시 `navigate(-2)` 가 픽커 이전 화면으로 정확히 돌아간다(iOS `videoCallReturnScreen` 재현).

**여자친구는 픽커를 건너뛴다**(iOS `openVideoCall`): `src/call/openVideoCall.ts` 가
`available_stages` 에서 직전 스테이지를 뺀 하나를 뽑아(`lastCallStage`) 바로
`/connecting?stage=N&direct=1` 로 간다. `direct=1` 은 `/video` 까지 전달돼 뒤로가기가
`-1` 이 된다.

---

## 5. 통화(실시간) 계층 요약

```
연결   GET /gateway/api/config
      → RTCPeerConnection + addTransceiver("audio", recvonly)   ← 마이크 안 씀, 권한 프롬프트 없음
      → non-trickle ICE 대기(complete 또는 첫 후보 + 500ms, 상한 5s)
      → POST /gateway/api/session {sdp, type:"offer", client_id}
      → setRemoteDescription(answer)
      → POST /bridge/session {client_id, session_id, instance_url}
      → ontrack: <audio muted> 부착 + WebAudio(Source→Analyser→Gain→destination)

턴    ① 스트리밍 우선: POST /conversations/{ref}/messages:stream (SSE, fetch 수동 파싱)
         draft_delta → StreamTextPacer 로 자막 한 버블을 어절 단위로 키움(11자/초)
                       + 완성 문장은 즉시 직렬 speechChain 으로 발화
         output_ready → speechDispatchDone · followup-clip 선택 · drain 후 정본 정합
      ② 404/409(미지원)면 기존 POST /conversations/{id}/messages 로 폴백.
         부분 수신 뒤 오류면 재전송하지 않는다(이미 서버에 저장돼 있다).
      → 연결됨 ? 문장별 발화(pull: /voice 등록, bridge: POST /bridge/speak)
               : 응답 audio_url 을 <audio> 로 재생
      → POST /characters/{id}/followup-clip {reply_text, user_message, stage} (8s)
           kind "speaking" → 즉시 1.0배속, 무음 0.8s + 발송 완료 후 컷
           kind "emotion"  → **고른 즉시** 1.4배속(iOS onFirstFrame 즉시 재생)

정리  speechActivity.detach · 타이머 clear · DELETE /gateway/api/session/{id} · pc.close
      · AudioContext.close   (탭 종료는 pagehide 에서 keepalive DELETE)
```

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
3. **크레딧은 `/members/me` 가 유일한 출처다.** 충전 시트에서 카드를 눌러도 로컬 잔액만
   오른다(결제 미연동). Plans·설정 메뉴도 `config/sampleData.ts` 목업이다.
4. **검색 API 가 없다.** 최근검색어만 로컬에서 관리하고 결과 화면은 항상 비어 있다.
   못 찾았을 때 목데이터를 결과인 척 내놓지 않는다.
5. **레거시 재생 계획(`playback`)을 읽지 않는다.** reaction→speaking→followup, reverse_url
   부메랑은 iOS `VideoCallView.swift:1093` 의 이른 `return` 뒤에 있는 죽은 코드다.
   실제 엔진은 idle 루프 + 턴당 오버레이 클립 하나다.
6. **`voice_set:"1-ai"` 가 하드코딩이다.** iOS 와 같다.
7. **재연결이 없다.** WebRTC 세션이 끊기면 그 통화는 mp3 폴백으로 간다(resume/409 미구현).
8. **멤버 토큰 만료 시 게스트로 조용히 강등된다.** 401 을 받으면 게스트 세션을 한 번
   재발급하고 정확히 한 번 재시도한다.
9. **`GET /conversations/{id}/messages` 는 최신순으로 온다.** `api/conversationApi.ts` 가
   뒤집는다(iOS 와 같은 자리).
10. **`.divider`(통화 시작/종료 구분선) 버블은 생성되지 않는다.** 라이브 iOS 도 샘플
    픽스처에만 있고 실제로 만들지 않는다 — 렌더 코드만 남겨 뒀다.
11. **보너스 스테이지(4+)는 반쪽이다.** 여자친구 자동 픽이 1..3 밖을 뽑으면 픽커로
    폴백하고, 옷장의 보너스 카드는 no-op 이다 — iOS `CallStage.all`(1..3 고정)과 같은
    버그까지 맞췄다.
12. **프로필의 하트(팔로우)는 웹이 API 를 부른다.** iOS `ProfileView.toggleFollow` 는
    로컬 상태만 바꾼다(탐색 카드에서는 iOS 도 API 를 부른다). iOS 쪽 누락으로 보고
    웹은 서버 계약을 따른다.
13. **동의 기록은 기기(localStorage)에만 남는다.** iOS `ConsentStore`(UserDefaults)와
    같다 — 백엔드 동의 API 가 생기면 양쪽에서 서버 전송을 추가한다.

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
5. **알림 설정의 시스템 행이 안내로만 남는다.** iOS 는 OS 설정 딥링크였다.

(예전의 웹 전용 추가물 — 탐색 검색 버튼·MY 로그아웃 행·일회성 "소리 켜기" 오버레이·
오디오 기반 "말하는 중" 배지 — 는 iOS 패리티로 제거했다. 마이크 버튼은 iOS 와 같은
장식용 토글이고, 발화 감지는 클립 컷 타이밍에만 쓴다.)

---

## 7. 스모크 체크리스트

- 게스트 발급 → 이후 요청에 `Authorization: Bearer` 가 붙는지
- 토큰을 지우고 요청 → 401 후 게스트 재발급 + **정확히 한 번** 재시도
- 스와이프/더블탭 → `POST /explore/{id}/swipe`, `POST /characters/{id}/follow` 발사
- 숏츠 스냅 페이징 → 콘솔에 자동재생 오류 없음, 활성 페이지만 재생
- 채팅 "안녕" 전송 → 7~12초 후 분할 버블(60초 타임아웃 미발동), 잠금 사진 블러
- 통화: Network 탭에 `config` → `session` → `bridge/session` 200,
  `chrome://webrtc-internals` 에서 connected + inbound audio,
  `/speak` 후 "말하는 중" 배지 개폐, OFF 엣지에 emotion 클립 시작
- `docker compose stop` 으로 gateway 중단 → 다음 턴이 `audio_url` mp3 폴백으로
- 통화 이탈 시 `DELETE /api/session/{id}` 발사 + 남은 타이머 없음
- 고백 → 결과 → `POST /calls/{id}/end` → 단계 갱신 → 픽커에서 다음 스테이지 해금
