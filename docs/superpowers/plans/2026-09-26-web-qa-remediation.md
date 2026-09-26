# 웹 QA 결함 해결 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 2026-09-26 웹 QA에서 확인한 발견 사항 16건(F-15 철회) 가운데 웹 코드 11건과 CloudFront 설정 2건을 고치고, 저장소 밖 결정이 필요한 4건은 담당과 완료 조건을 정해 넘깁니다.

**Architecture:** 판단 로직(주소 파라미터 검증, 채팅방 진입 허용)은 `WEB/src/domain`의 순수 함수로 빼서 `node:test`로 고정합니다. 네트워크 요청 순서, CSS, 포인터 이벤트처럼 단위 테스트로 잡히지 않는 동작은 로컬 Vite를 dev API에 연결한 브라우저 점검으로 확인하며, 기대 결과를 각 단계에 적습니다. CloudFront 변경은 infra 저장소 Terraform에서 응답 헤더 정책 두 개로 처리합니다.

**Tech Stack:** React 19, Vite 8, TypeScript 6, react-router-dom 7, zustand 5, `node:test`, Terraform(AWS CloudFront)

**Spec:** `../../qa/2026-09-26-dokilabs-web-qa.md` (발견 사항 F-01~F-17과 재현 근거)

## Global Constraints

- 실행을 시작할 때 `superpowers:using-git-worktrees`로 최신 `frontend` `origin/main`(작성 시점 `431488d`)에서 격리 작업 공간을 만듭니다. 이 PC의 로컬 `main`은 원격보다 뒤처져 있어 기준으로 쓰지 않습니다. 브랜치는 `codex/web-qa-remediation`입니다.
- `IOS/`와 `AND/`는 수정하지 않습니다(`WEB/README.md`: iOS 코드는 진실의 원천).
- 새 런타임 의존성을 추가하지 않습니다.
- 새 사용자 문구는 `t()`로 감싸고, 같은 커밋에서 `WEB/src/i18n/locale.ts`(en)와 `WEB/src/i18n/locale.ja.ts`(ja)에 번역을 넣습니다.
- 작업마다 `WEB/`에서 `npm run build`, `npm run lint`(에러 0), `npm test`를 통과시킵니다.
- 커밋 메시지는 저장소 관례 `fix(web): <한국어 요약>`을 따릅니다. push, PR 생성, 배포, `terraform apply`, Cloudflare 변경, CloudFront 무효화는 사용자 승인 뒤에 합니다.
- 브라우저 점검 환경: `WEB/`에서 `API_PROXY_TARGET=https://dev.dokilabs.com GATEWAY_PROXY_TARGET=https://dev.dokilabs.com/gateway npm run dev`로 띄운 `http://localhost:5173`을 Chrome 390×844(터치 에뮬레이션)와 1440×900으로 엽니다. 점검마다 사이트 데이터를 비운 창에서 시작합니다. 프록시가 dev 게이트웨이를 통과하지 못하면 통화 관련 확인은 Task 11의 dev 재QA로 넘깁니다.
- dev 서버에 게스트 계정과 대화 기록이 남는 것은 허용합니다. 신고 제출, 결제, 소셜 로그인 완료는 하지 않습니다.

## Review Focus

1. 게스트 발급이 진행 중일 때 나간 `optional` 요청: 발급이 끝나기를 기다렸다가 새 토큰을 싣습니다. Task 1 Step 4(d)가 확인합니다.
2. 배너를 8px 미만으로 움직였다 뗀 탭, 그리고 스와이프 도중 포인터가 배너 밖으로 나간 경우: 탭은 이동하고, 스와이프는 슬라이드만 넘깁니다. Task 2 Step 3이 확인합니다.
3. `/characters/2abc`, `/characters/0`, `/chat/-1`처럼 숫자로 시작하거나 양수가 아닌 주소: 요청 없이 "찾을 수 없는 캐릭터"가 됩니다. 지금은 `Number.parseInt('2abc')`가 2를 돌려줍니다. Task 3 Step 1의 테스트가 고정합니다.
4. 여자친구 단계 회원이 `/chat/:id`를 새로고침으로 바로 연 경우: 단계 확인 전에는 첫 인사 요청이 나가지 않고, 확인 뒤 정상으로 들어갑니다. Task 4 Step 5가 확인합니다.
5. 통화 중 메뉴 드로어에서 다른 탭을 누른 경우: 메뉴 버튼 위치를 옮긴 뒤에도 "통화를 끝낼까요?" 확인창이 뜹니다. Task 6 Step 4가 확인합니다.

## 발견 사항별 처리

| 발견 사항 | 처리 | 발견 사항 | 처리 |
|---|---|---|---|
| F-01 첫 방문 게스트 발급 | Task 1 | F-10 캐시 헤더 없음 | Task 10 |
| F-02 배너 클릭 불가 | Task 2 | F-11 보안 헤더 없음 | Task 10 |
| F-03 채팅 잠금 우회 | Task 4 + C-1 | F-12 내부 시안 공개 | Task 9 |
| F-04 모바일 빈 버튼 | Task 5 | F-13 확대 막힘 | Task 8 |
| F-05 없는 캐릭터 빈 화면 | Task 3 | F-14 빈 추천 섹션 | Task 5 |
| F-06 메뉴 버튼 겹침 | Task 6 | F-15 소개 카드 Esc | 철회, 조치 없음 |
| F-07 콘텐츠 현지화 | C-2 | F-16 모바일 홈 버튼 없음 | Task 7 |
| F-08 구글 버튼 흰 띠 | Task 7 | F-17 사업자 표시 | C-4 |
| F-09 302 이동 | C-3 | | |

## File Map

| 파일 | 변경 | 발견 사항 |
|---|---|---|
| `WEB/src/api/guestSession.ts` | 진행 중 발급만 기다리는 `awaitInFlight()` 추가 | F-01 |
| `WEB/src/api/client.ts` | `optional` 요청이 발급을 시작하지 않게 변경 | F-01 |
| `WEB/src/pages/LandingPage.tsx` | 배너 포인터 캡처 시점 변경 | F-02 |
| `WEB/src/domain/routeParams.ts` (+test) | 캐릭터 id 파라미터 검증 | F-05, F-03 |
| `WEB/src/pages/profile/ProfilePage.tsx`·`.css` | 404·오류 상태, 아이콘 선택자, 추천 섹션 제거 | F-05, F-04, F-14 |
| `WEB/src/domain/chatAccess.ts` (+test) | 채팅방 진입 허용 판단 | F-03 |
| `WEB/src/pages/chat/ChatRoomPage.tsx` | 단계 확인 뒤에만 이력·첫 인사 요청 | F-03 |
| `WEB/src/components/AppShell.tsx` | 메뉴 버튼을 `.app-canvas` 안으로 이동 | F-06 |
| `WEB/src/pages/shorts/ShortsGridPage.css` | 좁은 화면 상단 여백 | F-06 |
| `WEB/src/pages/LoginPage.css` | GIS iframe 색 체계, 모바일 홈 버튼 | F-08, F-16 |
| `WEB/index.html`, `WEB/src/theme/global.css` | 확대 허용, 터치 기기 입력 글자 16px | F-13 |
| `WEB/public/preview-dev-features.html`, `WEB/public/robots.txt` | 시안 파일을 `docs/prototypes/`로 이동 | F-12 |
| `infra/terraform/envs/dev/20-platform/web-cdn.tf` | 응답 헤더 정책 2개, `/assets/*` behavior | F-10, F-11 |

작업 사이의 순서 의존은 Task 3 → Task 4 하나입니다. 높음 등급인 Task 1·2를 먼저 끝내면 따로 PR로 낼 수 있습니다.

---

### Task 1: 랜딩 구경만으로 게스트 세션을 만들지 않는다 (F-01)

**Files:**
- Modify: `WEB/src/api/guestSession.ts` (파일 끝의 `guestSession` 객체)
- Modify: `WEB/src/api/client.ts:15-35` (`RequestOptions.auth` 설명), `WEB/src/api/client.ts:184-186` (`sendAuthenticated` 사전 단계)

**Interfaces:**
- Produces: `guestSession.awaitInFlight(): Promise<void>`. 진행 중인 발급·회전(`issuing`)이 있으면 그것을 기다리고, 없으면 바로 끝납니다. 스스로 발급을 시작하지 않습니다.

지금은 `sendAuthenticated`가 `optional` 요청에서도 `guestSession.ensure()`를 불러 토큰이 없으면 게스트를 발급합니다. 랜딩의 캐릭터·숏츠 조회가 `optional`이라 모든 방문자가 게스트 레코드를 만듭니다. `client.ts`는 확장자 없는 import를 써서 `node:test`로 직접 불러올 수 없으므로, 이 작업은 브라우저 네트워크 기록으로 검증합니다.

- [ ] **Step 1: 결함을 재현합니다**

사이트 데이터를 비운 창에서 `http://localhost:5173/home`을 엽니다. Network에 `POST /api/v1/auth/guest`가 1건 있고, 새로고침하면 상단 `로그인` 링크가 사라지는 것을 확인합니다.

- [ ] **Step 2: `guestSession.awaitInFlight()`를 추가합니다**

`issuing ?? Promise.resolve()`를 돌려줍니다. 주석에 "`optional` 요청이 쓴다. 발급을 시작하지 않는다"를 적습니다.

- [ ] **Step 3: `sendAuthenticated`의 사전 단계를 인증 모드별로 나눕니다**

`required`는 지금처럼 `guestSession.ensure()`, `optional`은 `guestSession.awaitInFlight()`, `none`은 아무것도 하지 않습니다. `RequestOptions.auth`의 `optional` 설명을 "토큰이 있으면 붙인다. 발급은 시작하지 않고 진행 중인 발급만 기다린다. 401 재시도 없음."으로 고칩니다.

- [ ] **Step 4: 게이트를 통과시키고 브라우저로 확인합니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

(a) 빈 창에서 `/home`: `POST /auth/guest` 0건, `GET /api/v1/explore`·`/api/v1/shorts` 200(Authorization 없음), 격자와 숏츠 레일이 보입니다. 새로고침해도 상단 `로그인` 링크가 보입니다.
(b) 이어서 캐릭터 카드를 누르면 `POST /auth/guest`가 정확히 1건 나가고 `/characters/{id}`로 이동하며, 이후 요청에 Authorization이 붙습니다.
(c) 빈 창에서 `/login` → `로그인 없이 둘러보기`: `/explore`의 `GET /api/v1/explore`에 Authorization이 붙습니다.
(d) 게스트 상태에서 localStorage의 `dokilabs.accessToken`만 지우고 `/explore`를 새로고침: `POST /auth/guest` 1건이 끝난 뒤에 나간 `GET /api/v1/explore`에 Authorization이 붙습니다.

- [ ] **Step 5: 커밋합니다**

```bash
git add WEB/src/api/guestSession.ts WEB/src/api/client.ts
git commit -m "fix(web): 랜딩 구경만으로 게스트 세션을 만들지 않는다"
```

### Task 2: 배너를 누르면 해당 화면으로 이동한다 (F-02)

**Files:**
- Modify: `WEB/src/pages/LandingPage.tsx:281-350` (`beginBannerSwipe`, `moveBannerSwipe`, `endBannerSwipe`, `cancelBannerSwipe`)

**Interfaces:**
- Produces: 파일 안 상수 `BANNER_DRAG_SLOP_PX = 8`. 기존 `bannerDidDrag` 판단(`Math.abs(distance) > 8`)도 이 상수를 씁니다.

누르는 즉시 `setPointerCapture`를 걸면 Chrome이 `click`을 버튼이 아니라 트랙에 보내서 버튼의 `onClick`이 실행되지 않습니다. 키보드 Enter로는 이동하므로 버튼 로직은 정상입니다.

- [ ] **Step 1: 포인터 캡처를 끌기 시작한 뒤로 미룹니다**

`beginBannerSwipe`는 시작 위치만 기록하고 `setPointerCapture`를 부르지 않습니다. `moveBannerSwipe`는 이동 거리가 처음 `BANNER_DRAG_SLOP_PX`를 넘는 순간 `bannerDidDrag`를 켜고 `setPointerCapture`를 한 번 부릅니다. 스와이프 판정 기준(`min(100, max(52, width × 0.08))`)과 자동 넘김은 바꾸지 않습니다.

- [ ] **Step 2: 게이트를 통과시킵니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

- [ ] **Step 3: 브라우저로 확인합니다**

1440×900에서는 마우스로, 390×844 터치 에뮬레이션에서는 탭으로 세 배너를 차례로 누릅니다. 각각 `/explore`, `/shorts`, `/identity-verification`으로 이동해야 합니다. 5px만 움직였다 떼도 이동합니다. 배너 폭의 60%를 끌면 슬라이드만 넘어가고 주소는 `/home`에 머뭅니다. 끄는 도중 포인터가 배너 밖으로 나갔다가 떨어져도 슬라이드가 제자리로 돌아옵니다. 키보드 Enter 이동도 그대로 동작합니다. 세 번째 배너로 들어간 게스트가 본인인증 화면에서 안내 없이 막히면 QA 문서에 새 항목으로 적습니다.

- [ ] **Step 4: 커밋합니다**

```bash
git add WEB/src/pages/LandingPage.tsx
git commit -m "fix(web): 랜딩 배너를 누르면 해당 화면으로 이동한다"
```

### Task 3: 없는 캐릭터 주소에서 "찾을 수 없는 캐릭터"를 보여 준다 (F-05)

**Files:**
- Create: `WEB/src/domain/routeParams.ts`, `WEB/src/domain/routeParams.test.js`
- Modify: `WEB/src/pages/profile/ProfilePage.tsx:62` (id 파싱), `:92-106` (프로필 로드), 본문 렌더
- Modify: `WEB/src/pages/profile/ProfilePage.css` (상태 화면)
- Modify: `WEB/src/i18n/locale.ts`, `WEB/src/i18n/locale.ja.ts`

**Interfaces:**
- Produces: `parseCharacterId(value: string | undefined): number | null`. `^[1-9][0-9]*$`에 맞고 `Number.isSafeInteger`인 값만 숫자로 돌려줍니다. Task 4가 씁니다.

- [ ] **Step 1: 실패하는 테스트를 씁니다**

```js
test('캐릭터 id는 양의 정수 문자열만 받는다', () => {
  assert.equal(parseCharacterId('2'), 2)
  assert.equal(parseCharacterId('120'), 120)
  for (const bad of ['2abc', 'abc', '0', '-1', '', ' 3', '3 ', '1.5', '9007199254740993', undefined]) {
    assert.equal(parseCharacterId(bad), null, String(bad))
  }
})
```

- [ ] **Step 2: 테스트가 실패하는지 확인합니다**

Run: `cd WEB && node --test src/domain/routeParams.test.js`
Expected: FAIL (모듈 없음)

- [ ] **Step 3: `parseCharacterId`를 구현하고 테스트를 통과시킵니다**

Run: `cd WEB && node --test src/domain/routeParams.test.js`
Expected: PASS

- [ ] **Step 4: 프로필 화면에 로드 상태를 붙입니다**

`numericId`를 `parseCharacterId(characterId)`로 바꾸고 `profileState: 'loading' | 'ready' | 'notFound' | 'error'`를 둡니다. id가 `null`이면 요청 없이 `notFound`입니다. `characterApi.profile`이 `ApiError`(`status === 404`)로 실패하면 `notFound`, 취소가 아닌 다른 실패는 `error`입니다. `notFound`이면 갤러리도 요청하지 않습니다. `notFound`·`error`에서는 뒤로가기 헤더만 남기고 통화 카드, 관심·채팅 버튼, 게시물 탭을 그리지 않습니다.

| 상태 | 제목 | 설명 | 버튼 |
|---|---|---|---|
| `notFound` | 찾을 수 없는 캐릭터예요 | 삭제되었거나 주소가 잘못되었어요. | 탐색으로 가기 → `navigate('/explore', { replace: true })` |
| `error` | 프로필을 불러오지 못했어요 | 연결을 확인하고 다시 시도해 주세요. | 다시 시도 → 로드 effect 재실행 |

새 번역: `찾을 수 없는 캐릭터예요` → en `Character not found`, ja `キャラクターが見つかりません`. `삭제되었거나 주소가 잘못되었어요.` → en `It may have been removed, or the link is wrong.`, ja `削除されたか、URLが正しくありません。`. `프로필을 불러오지 못했어요` → en `Couldn't load this profile`, ja `プロフィールを読み込めませんでした`. 나머지 세 문구는 이미 번역이 있습니다.

- [ ] **Step 5: 게이트를 통과시키고 브라우저로 확인합니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

`/characters/999999`는 `notFound` 화면이고 관심·통화 버튼이 없습니다. `/characters/abc`와 `/characters/2abc`는 `notFound`이고 Network에 `/api/v1/characters/*` 요청이 없습니다. DevTools를 오프라인으로 두고 `/characters/2`를 열면 `error` 화면이 뜨고, 온라인으로 돌린 뒤 `다시 시도`를 누르면 프로필이 뜹니다. 정상 캐릭터 화면은 전과 같습니다.

- [ ] **Step 6: 커밋합니다**

```bash
git add WEB/src/domain/routeParams.ts WEB/src/domain/routeParams.test.js WEB/src/pages/profile WEB/src/i18n
git commit -m "fix(web): 없는 캐릭터 주소에서 찾을 수 없는 캐릭터 화면을 보여 준다"
```

### Task 4: 여자친구 단계 전에는 채팅방에 들어갈 수 없다 (F-03, 웹)

**Files:**
- Create: `WEB/src/domain/chatAccess.ts`, `WEB/src/domain/chatAccess.test.js`
- Modify: `WEB/src/pages/chat/ChatRoomPage.tsx` (id 파싱, 프로필·이력·첫 인사 로드 effect, 입력창 비활성 조건)
- Modify: `WEB/src/i18n/locale.ts`, `WEB/src/i18n/locale.ja.ts`

**Interfaces:**
- Consumes: `parseCharacterId` (Task 3), `GIRLFRIEND_STAGE`(`WEB/src/config/constants.ts:48`, 값 3), `CHAT_LOCKED_TOAST`(`constants.ts:54`), `showToast(message, icon?)`(`WEB/src/stores/toastStore.ts:45`), `useStageStore((s) => s.stages[characterId])`
- Produces: `chatRoomAccess(serverStage: number | undefined, cachedStage: number | null): 'allowed' | 'locked'`. 두 값 중 큰 쪽이 `GIRLFRIEND_STAGE` 이상일 때만 `allowed`입니다. 프로필 화면 `effectiveStage`와 같은 규칙입니다.

프로필의 채팅 버튼과 통화 목록의 `대화 기록` 버튼은 여자친구 단계에서만 채팅방을 여는데, 주소로 직접 들어오면 이 검사가 없어 첫 인사가 생성되고 메시지도 오갑니다.

- [ ] **Step 1: 실패하는 테스트를 씁니다**

```js
test('여자친구 단계부터 채팅방에 들어간다', () => {
  assert.equal(chatRoomAccess(3, null), 'allowed')
  assert.equal(chatRoomAccess(undefined, 3), 'allowed')
  assert.equal(chatRoomAccess(1, 3), 'allowed')
  assert.equal(chatRoomAccess(0, null), 'locked')
  assert.equal(chatRoomAccess(2, 2), 'locked')
  assert.equal(chatRoomAccess(undefined, null), 'locked')
})
```

- [ ] **Step 2: 테스트가 실패하는지 확인합니다**

Run: `cd WEB && node --test src/domain/chatAccess.test.js`
Expected: FAIL (모듈 없음)

- [ ] **Step 3: `chatRoomAccess`를 구현하고 테스트를 통과시킵니다**

Run: `cd WEB && node --test src/domain/chatAccess.test.js`
Expected: PASS

- [ ] **Step 4: 채팅방 로드 순서를 바꿉니다**

`access: 'checking' | 'allowed' | 'error'` 상태를 두고, 프로필 응답으로 진입을 먼저 판단합니다.

- id가 `parseCharacterId`에서 `null`이면 `navigate('/explore', { replace: true })`로 보냅니다.
- 프로필이 404이면 ``navigate(`/characters/${characterId}`, { replace: true })``로 보내 Task 3의 `notFound` 화면이 받게 합니다.
- `locked`이면 `showToast(t(CHAT_LOCKED_TOAST), 'lock')` 뒤 같은 프로필 주소로 `replace` 이동합니다.
- 그 밖의 실패는 `error`입니다. 헤더 아래에 "프로필을 불러오지 못했어요"와 `다시 시도`를 보이고 입력창을 비활성화합니다.
- 대화 이력(`conversationApi.messages`)과 첫 인사(`opening:stream`) effect는 `allowed`일 때만 실행합니다. `checking` 동안 입력창과 보내기 버튼은 비활성입니다.

새 번역: `여자친구가 되면 채팅할 수 있어요` → en `You can chat once she's your girlfriend`, ja `彼女になるとチャットできます`. 지금 이 토스트는 번역이 없어 en·ja 화면에서도 한국어로 뜹니다.

- [ ] **Step 5: 게이트를 통과시키고 브라우저로 확인합니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

0단계 게스트로 `/chat/5`를 열면 프로필로 바뀌고 토스트가 뜨며, Network에 `/conversations/5/messages`·`opening:stream`이 0건입니다. 브라우저 뒤로가기는 `/chat/5`로 돌아가지 않습니다. `/chat/abc`는 `/explore`로, `/chat/999999`는 찾을 수 없는 캐릭터 화면으로 갑니다. 여자친구 단계 계정이 있으면 `/chat/{id}`를 새로고침으로 열어 프로필 응답 뒤에 이력과 첫 인사가 오는지 확인합니다. dev에 그런 계정이 없으면 이 확인은 SKIP으로 PR 설명에 적습니다.

- [ ] **Step 6: 커밋합니다**

```bash
git add WEB/src/domain/chatAccess.ts WEB/src/domain/chatAccess.test.js WEB/src/pages/chat/ChatRoomPage.tsx WEB/src/i18n
git commit -m "fix(web): 여자친구 단계 전에는 채팅방 주소로 들어갈 수 없다"
```

서버 쪽 차단은 아래 C-1에서 다룹니다.

### Task 5: 프로필의 빈 버튼과 빈 추천 섹션을 정리한다 (F-04, F-14)

**Files:**
- Modify: `WEB/src/pages/profile/ProfilePage.css:1144-1147` (`@media (max-width: 639px)`), `:1184-1187` (`@media (min-width: 640px) and (max-width: 760px)`)
- Modify: `WEB/src/pages/profile/ProfilePage.tsx:326-335`, `ProfilePage.css`의 `.profile__recommended*` 규칙 전부(218·1035·1476·1581행 부근)
- Modify: `WEB/src/i18n/locale.ts:160`, `WEB/src/i18n/locale.ja.ts:120`

- [ ] **Step 1: 라벨만 숨기도록 선택자를 좁힙니다**

두 media 블록의 `.profile__heart span, .profile__chat span`을 `span:not(.ms)`로 바꿉니다. 지금은 아이콘 `span.ms`까지 숨겨 버튼이 빈 상자로 보입니다.

- [ ] **Step 2: 빈 추천 섹션을 지웁니다**

JSX 블록, `.profile__recommended*` CSS, 번역 키 `이런 캐릭터는 어때요?`를 지웁니다. 코드 주석대로 서버가 아직 추천을 주지 않습니다. 추천 데이터가 생기면 iOS `recommendedSection`을 기준으로 다시 만듭니다.

- [ ] **Step 3: 게이트를 통과시키고 브라우저로 확인합니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

390px와 700px에서 하트(관심 중이면 채워진 분홍)와 자물쇠 아이콘이 보이고 라벨은 없습니다. 768px 이상에서는 `관심 중`·`채팅` 라벨이 그대로입니다. 라이트·다크 모두 확인합니다. 관심을 누른 뒤 제목만 있는 섹션이 생기지 않습니다.

- [ ] **Step 4: 커밋합니다**

```bash
git add WEB/src/pages/profile WEB/src/i18n
git commit -m "fix(web): 모바일 프로필 버튼 아이콘을 보이고 빈 추천 섹션을 뺀다"
```

### Task 6: 메뉴 버튼이 뷰어·시트·체험 벽을 가리지 않는다 (F-06)

**Files:**
- Modify: `WEB/src/components/AppShell.tsx:83-86` (`<MobileNavigationDrawer>` 위치), `:10-17` (파일 상단 주석)
- Modify: `WEB/src/pages/shorts/ShortsGridPage.css` (639px 이하 상단 여백)

`.app-canvas`가 `isolation: isolate`(`WEB/src/theme/global.css:110`)로 자체 층을 만들어서, 그 안의 갤러리 뷰어(z-index 70), 시트(60), 확인창(90)이 본문 밖에 있는 메뉴 버튼(38) 위로 올라가지 못합니다. QA 중 브라우저에서 버튼을 `.app-canvas` 첫 자식으로 옮겨 보니 갤러리 뷰어가 버튼을 덮었고, 일반 프로필 화면에서는 버튼이 보이며 드로어도 열렸습니다.

- [ ] **Step 1: 메뉴 버튼을 본문 층 안으로 옮깁니다**

`<MobileNavigationDrawer>`를 `.app-frame`의 직계 자식에서 `.app-canvas`의 첫 자식으로 옮깁니다. 드로어 패널은 이미 `createPortal`로 `body`에 그려지고, `.app-canvas`에는 `transform`·`contain`·`filter`가 없어 `position: fixed` 기준도 그대로입니다. 상단 주석의 "프로필·통화에서 햄버거까지 숨긴다"는 현재 동작과 달라서, 실제 규칙(`hidesMobileNavigation` 목록, 프로필·통화·숏츠 플레이어는 뒤로가기 오른쪽에 둔다)으로 고칩니다.

- [ ] **Step 2: 숏츠 그리드 첫 칸을 버튼 아래로 내립니다**

`@media (max-width: 639px)`에서 `.shorts-grid`에 `padding-top: calc(max(14px, env(safe-area-inset-top)) + 52px)`를 줍니다(버튼 42px + 여백 10px). 640–1023px에는 이미 76px 여백이 있습니다.

- [ ] **Step 3: 게이트를 통과시킵니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

- [ ] **Step 4: 브라우저로 확인합니다**

390×844에서 버튼 중심 좌표의 `document.elementFromPoint`를 봅니다. 프로필에서는 버튼이고, 갤러리 뷰어·신고 시트·숏츠 체험 벽·통화 체험 벽이 열린 상태에서는 각 오버레이 요소여야 합니다. 프로필·숏츠 그리드·통화 화면에서 버튼을 누르면 드로어가 열립니다. 통화 중 드로어에서 `탐색`을 누르면 "통화를 끝낼까요?"가 뜹니다. 숏츠 그리드 첫 칸의 왼쪽 위를 누르면 그 편의 플레이어가 열립니다. 640px와 1024px 이상 레이아웃은 바뀌지 않습니다.

- [ ] **Step 5: 커밋합니다**

```bash
git add WEB/src/components/AppShell.tsx WEB/src/pages/shorts/ShortsGridPage.css
git commit -m "fix(web): 메뉴 버튼이 전체 화면 뷰어와 시트를 가리지 않게 한다"
```

### Task 7: 로그인 화면의 흰 띠를 없애고 모바일 홈 버튼을 둔다 (F-08, F-16)

**Files:**
- Modify: `WEB/src/pages/LoginPage.css:31-34` (`.login__visual-copy, .login__home` 숨김), `:106-111` (`.login__google-slot`)

- [ ] **Step 1: GIS iframe의 색 체계를 되돌립니다**

`.login__google-slot iframe { color-scheme: normal; }`을 추가합니다. 로그인 화면은 `color-scheme: dark`인데 GIS 문서는 밝은 색 체계라서 Chrome이 iframe 바탕을 흰색으로 칠합니다. QA 중 이 값을 바꾸자 띠가 사라지는 것을 확인했습니다.

- [ ] **Step 2: 모바일에도 홈 버튼을 둡니다**

숨김 규칙에서 `.login__home`을 빼고, 1024px 미만 기본 규칙을 둡니다: `position: absolute; top: max(16px, env(safe-area-inset-top)); left: 16px; display: inline-flex; align-items: center; gap: 6px; min-height: 40px; color: rgba(255, 255, 255, 0.72); font-size: 14px`. 기준 요소는 이미 `position: relative`인 `.login__content`입니다. 1024px 이상 규칙(316–331행)은 그대로 둡니다.

- [ ] **Step 3: 게이트를 통과시키고 브라우저로 확인합니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

390×844와 1440×900에서 구글 버튼 주변에 흰 사각형이 없습니다. 모바일에서 `홈으로`가 로고를 가리지 않고, 누르면 `/home`으로 갑니다.

- [ ] **Step 4: 커밋합니다**

```bash
git add WEB/src/pages/LoginPage.css
git commit -m "fix(web): 로그인 구글 버튼 흰 띠를 없애고 모바일 홈 버튼을 둔다"
```

### Task 8: 화면 확대를 허용한다 (F-13)

**Files:**
- Modify: `WEB/index.html:7`
- Modify: `WEB/src/theme/global.css` (파일 끝)

- [ ] **Step 1: viewport에서 확대 제한을 뺍니다**

`content`를 `width=device-width, initial-scale=1.0, viewport-fit=cover`로 바꿉니다.

- [ ] **Step 2: 터치 기기에서 입력 글자를 16px로 맞춥니다**

iOS Safari는 글자가 16px보다 작은 입력칸에 포커스하면 화면을 확대하는데, 지금까지는 `maximum-scale`이 이를 막았습니다. 대신 아래 규칙을 둡니다. `!important`는 컴포넌트별 14–15px 규칙(`.videocall__input`, `.chat-room__composer textarea` 등)을 한 곳에서 덮기 위해 씁니다.

```css
@media (hover: none) and (pointer: coarse) {
  input:not([type='checkbox'], [type='radio']), textarea, select { font-size: 16px !important; }
}
```

- [ ] **Step 3: 게이트를 통과시키고 브라우저로 확인합니다**

Run: `cd WEB && npm run build && npm run lint && npm test`

390×844 터치 에뮬레이션에서 채팅 입력창, 통화 입력창, 충전 시트 입력칸의 computed `font-size`가 16px이고, 1440×900 마우스 환경에서는 기존 값입니다. 실제 iPhone이 있으면 채팅 입력칸을 눌러 화면이 확대되지 않는지 확인하고, 없으면 PR 설명에 미확인으로 적습니다.

- [ ] **Step 4: 커밋합니다**

```bash
git add WEB/index.html WEB/src/theme/global.css
git commit -m "fix(web): 화면 확대를 허용하고 터치 기기 입력 글자를 16px로 맞춘다"
```

### Task 9: 내부 시안 파일을 배포에서 뺀다 (F-12)

**Files:**
- Move: `WEB/public/preview-dev-features.html` → `docs/prototypes/2026-09-dev-features-preview.html`
- Modify: `WEB/public/robots.txt:14`

- [ ] **Step 1: 파일을 옮기고 robots 줄을 지웁니다**

`git mv`로 옮기고 `Disallow: /preview-dev-features.html` 줄을 지웁니다. 시안 안의 `/media/login-bg.mp4` 참조는 문서 폴더에서 깨져도 둡니다.

- [ ] **Step 2: 빌드 산출물에서 빠졌는지 확인합니다**

Run: `cd WEB && npm run build && test ! -e dist/preview-dev-features.html && echo OK`
Expected: `OK`

- [ ] **Step 3: 커밋합니다**

```bash
git add -A WEB/public docs/prototypes
git commit -m "fix(web): 내부 시안 페이지를 공개 폴더에서 뺀다"
```

- [ ] **Step 4: 배포 뒤 캐시를 비웁니다(사용자 승인 필요)**

배포 스크립트는 `/index.html`·`/config.json`만 무효화하고 CloudFront 기본 캐시는 24시간이라, 배포 뒤 `/preview-dev-features.html`을 한 번 무효화합니다.
Run: `curl -s https://dev.dokilabs.com/preview-dev-features.html | grep -c 'dev 기능'`
Expected: `0`

### Task 10: CloudFront 정적 응답에 캐시·보안 헤더를 붙인다 (F-10, F-11)

저장소는 `infra`이고, 최신 `origin/main`에서 `codex/web-response-headers` 브랜치를 만듭니다.

**Files:**
- Modify: `terraform/envs/dev/20-platform/web-cdn.tf` (새 리소스 2개, `default_cache_behavior` 164–178행, 새 `ordered_cache_behavior`)

**Interfaces:**
- Produces: `aws_cloudfront_response_headers_policy.web_document`, `aws_cloudfront_response_headers_policy.web_assets`

- [ ] **Step 1: 응답 헤더 정책 두 개를 추가합니다**

두 정책 모두 같은 보안 헤더를 `override = true`로 겁니다: `strict_transport_security`(`access_control_max_age_sec = 31536000`, `include_subdomains = true`, API 응답과 같은 값), `content_type_options`, `frame_options = "SAMEORIGIN"`, `referrer_policy = "strict-origin-when-cross-origin"`. 캐시 헤더는 `custom_headers_config`(`override = true`)로 겁니다: `web_document`는 `Cache-Control: no-cache`, `web_assets`는 `Cache-Control: public, max-age=31536000, immutable`. CSP는 GIS·카카오·포트원 출처 목록을 따로 정리해야 해서 이번에 넣지 않습니다.

- [ ] **Step 2: behavior에 정책을 연결합니다**

`default_cache_behavior`에 `response_headers_policy_id = aws_cloudfront_response_headers_policy.web_document.id`를 넣습니다. `/api/*` behavior 앞에 `path_pattern = "/assets/*"`인 `ordered_cache_behavior`를 추가합니다. `target_origin_id = "web-s3"`, `canonical_host` viewer-request 함수 연결, `redirect-to-https`, GET/HEAD, `compress = true`, 캐시 정책 `658327ea-f89d-4fab-a63d-7e88639e58f6`은 기본 behavior와 같고, 응답 헤더 정책만 `web_assets`로 다릅니다.

- [ ] **Step 3: 계획을 확인합니다**

Run: `terraform -chdir=terraform/envs/dev/20-platform init -backend-config=backend.hcl` 뒤 `fmt -check`, `validate`, `plan`
Expected: 정책 2개 추가, `aws_cloudfront_distribution.web` 제자리 변경 1건, 삭제 0건

- [ ] **Step 4: 커밋하고 사용자 승인 뒤 적용합니다**

```bash
git add terraform/envs/dev/20-platform/web-cdn.tf
git commit -m "feat(web-cdn): 정적 응답에 캐시·보안 헤더 정책을 붙인다"
```

- [ ] **Step 5: 적용 뒤 헤더와 로그인·결제 진입을 확인합니다**

```bash
curl -sI -H 'Accept: text/html' https://dev.dokilabs.com/home
curl -sI "https://dev.dokilabs.com/$(curl -s https://dev.dokilabs.com/ | grep -o 'assets/index-[^"]*\.js')"
curl -sI -H 'Accept: text/html' https://dev.dokilabs.com/explore
curl -sI https://dev.dokilabs.com/api/v1/app/config
```

`/home`·`/explore`에는 보안 헤더 네 개와 `cache-control: no-cache`, 자산에는 `immutable`이 있어야 합니다. `/explore`처럼 오류 응답을 `index.html`로 바꾼 경로에서 헤더가 빠지면 결과를 QA 문서에 적습니다. `/api/*` 응답의 기존 헤더는 한 번씩만 있어야 합니다. 이어서 로그인 화면의 카카오 이동과 구글 버튼 표시, 충전 시트의 포트원 결제창 열기(결제하지 않음)가 그대로 되는지 확인합니다.

### Task 11: dev 배포 뒤 재QA하고 문서를 갱신한다

- [ ] **Step 1:** 사용자 승인 뒤 frontend 변경을 기존 deployments `deploy_web` 경로로 dev에 배포합니다.
- [ ] **Step 2:** QA 문서의 A7, A8, A10, B3, B5, B9, C5, C6, D2, D4, D11, D15, E2, E5를 다시 수행하고, 랜딩(B1–B15), 로그인(C1–C4), 통화(D8–D12) 회귀를 확인합니다.
- [ ] **Step 3:** 결과를 `docs/qa/2026-09-26-dokilabs-web-qa.md`에 재검증 날짜와 함께 반영하고, 해결된 발견 사항에 커밋 해시를 적습니다.

---

## 저장소 밖 결정·작업

아래 네 건은 이 계획의 코드 작업으로 끝나지 않습니다. 담당이 먼저 정할 것을 정한 뒤 각 저장소에서 별도 계획으로 진행합니다.

| ID | 발견 사항 | 담당 | 먼저 정할 것 | 완료 조건 |
|---|---|---|---|---|
| C-1 | F-03 서버 차단 | api-svc | 서버는 지금 텍스트 채팅에서 관계 단계를 검사하지 않고, 단계 값도 요청에 실려 옵니다. 먼저 iOS `ChatListView.recentConversationRow`가 도전 중 행에서도 채팅방을 여는지 확인하고, "텍스트 채팅은 여자친구 전용"을 제품 결정으로 확정합니다. 통화 턴(`call_id` 있음)과 텍스트 채팅을 구분해 텍스트 채팅만 막아야 합니다. | 여자친구 전 단계의 텍스트 채팅 `messages`·`messages:stream`·`opening:stream`이 403 `detail.code = "CHAT_LOCKED"`를 돌려주고, 웹은 이 코드를 Task 4와 같은 토스트로 처리합니다. |
| C-2 | F-07 콘텐츠 현지화 | api-svc, backoffice | 캐릭터 이름·직업·소개·태그를 회원 `content_locale`별로 줄지, 한국어로 두고 비한국어 화면에 "캐릭터 정보는 한국어로 제공됩니다"를 보일지 정합니다. 문서 `<title>`과 메타 설명의 언어별 문구도 같이 정합니다. | 정한 방식이 en·ja 브라우저의 `/home`·`/explore`에서 보입니다. |
| C-3 | F-09 302 이동 | 인프라(Cloudflare 콘솔) | 없음. Cloudflare 리다이렉트 규칙은 코드로 관리되지 않습니다. | `http`·`https` × `www`·apex 네 조합이 경로·쿼리를 보존한 301을 돌려주고, 규칙 내용이 infra 문서에 적혀 있습니다. |
| C-4 | F-17 사업자 표시 | 대표자 | 전화번호, 통신판매업 신고번호, 사업장 주소(랜딩과 심사 문서가 서로 다름)를 확정합니다. | api-svc `app_config`의 `company_info`가 갱신되고 `WEB/REVIEW_CHECKLIST.md`의 해당 항목이 닫힙니다. |
