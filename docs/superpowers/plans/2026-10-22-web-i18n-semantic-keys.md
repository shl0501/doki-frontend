# WEB 번역 의미 키 이전 Implementation Plan

> **For agentic workers:** 각 Task 는 독립적으로 `npm run lint && npm test && npm run build` 를 통과해야 하고 커밋 하나가 된다. 체크박스(`- [ ]`)로 진행을 적는다. 설계 규칙은 `../specs/2026-10-22-i18n-semantic-keys-design.md` 가 정본이다.

**Goal:** WEB 의 한국어 원문 키 약 720건과 `locale === '…'` 삼항 33개 파일을 의미 키 + `t(key, params)` 로 옮기고, 한국어 사전을 필수로 만들며, 다섯 사전의 키 집합이 같음을 테스트로 고정한다. 한국어 화면은 전과 같아야 한다.

**Architecture:** 사전을 `src/i18n/locale.{ko,en,ja,hi,es}.ts` 로 나누고 `locale.ts` 에는 로케일 상태·`translate`·`format` 만 둔다. 도메인은 키를 돌려주고 키 목록을 내보낸다. 이전 중에는 `keyCoverage.test.js` 의 `REMAINING_LEGACY_KEYS` 래칫이 남은 한글 키 수의 상한을 잡고, 마지막 Task 에서 래칫·임시 폴백을 걷고 정규식 가드를 켠다. 한국어 원문 키 rename 은 TS AST 기반 일회용 스크립트(저장소 밖)로 원자적으로 하고, 삼항 분기와 도메인 모듈은 손으로 옮긴다.

**Tech Stack:** React 19, Vite, TypeScript, `node:test`, TypeScript compiler API(테스트·스크립트)

**Spec:** `../specs/2026-10-22-i18n-semantic-keys-design.md`

## Global Constraints

- 작업 공간은 worktree `frontend-i18n`, 브랜치 `feat/web-i18n-semantic-keys`(`origin/main` 기준).
- `IOS/`·`AND/` 는 수정하지 않는다. 새 런타임 의존성을 추가하지 않는다. 한국어 문구 자체를 바꾸지 않는다.
- Task 마다 `WEB/` 에서 `npm run lint`(에러 0), `npm test`, `npm run build` 통과. 래칫 값은 실제 남은 한글 키 수로 내린다.
- 커밋 메시지는 `feat(web): i18n 의미 키 — <슬라이스>`. push·PR 은 사용자 승인 뒤.
- 브라우저 확인: `API_PROXY_TARGET=https://dev.dokilabs.com GATEWAY_PROXY_TARGET=https://dev.dokilabs.com/gateway npm run dev` 로 띄운 `http://localhost:5173` 에서 MY → 언어 전환으로 ko·en·ja·hi·es 를 돈다. 콘솔 `window.__missingI18n` 이 비어 있고 화면에 `xxx.yyy` 점 표기가 없어야 한다. 신고 제출·결제·소셜 로그인 완료는 하지 않는다.

## 남겨 두는 로케일 분기(번역이 아님)

`domain/dates.ts`(Intl 날짜), `domain/money.ts`(통화 표시), `domain/serverErrorMessage.ts`(한국어는 서버 문장 그대로), `domain/callVoiceLanguage.ts`(서버 필드). 마지막에 `grep -rE "locale === '" src` 는 이 넷과 `src/i18n/` 만 남아야 한다.

## File Map

| 파일 | 변경 | Task |
|---|---|---|
| `WEB/src/i18n/locale.ts` | 사전 분리, `translate(locale, key, params)`, `format`, `setMissingKeyHandler`, `스테이지 N` 특례 제거 | 1, 9 |
| `WEB/src/i18n/locale.ko.ts`, `locale.en.ts` | 신설(기존 `korean`·`english` 이동) | 1 |
| `WEB/src/i18n/LocaleProvider.tsx` | `t(key, params)`, `document.title` 키 | 1 |
| `WEB/src/i18n/keyCoverage.test.js` | import 로 사전 읽기, ko 포함, 래칫 → 정규식 가드·5사전 동일성·자리표시자 | 1, 9 |
| `WEB/src/i18n/locale.test.js` | vm 컨텍스트에 사전 주입, 자리표시자 정규식, 의미 키 단언 | 1, 9 |
| `WEB/src/main.tsx` | DEV 누락 키 핸들러 | 1 |
| `WEB/src/api/client.ts`, `domain/callStoryline.ts`, `call/openVideoCall.ts`, `components/PageErrorBoundary.tsx`, `domain/callActionCategory.ts` | 훅 밖 번역 시그니처 | 1 |
| `WEB/src/components/*` | `common.*`·`nav.*` 및 삼항 제거 | 2 |
| `WEB/src/domain/*`, `api/*`, `config/sampleData.ts` | 키 반환·`*_KEYS` export | 3 |
| `WEB/src/call/*`, `pages/call/*` | 가장 큰 슬라이스 | 4 |
| `WEB/src/pages/my/*` | | 5 |
| `WEB/src/pages/payment/*` | | 6 |
| `WEB/src/pages/{profile,chat,explore,shorts}/*` | | 7 |
| `WEB/src/pages/*.tsx`, `pages/dev/*` | 루트 페이지·개발 미리보기 | 8 |
| `WEB/README.md` | §4 에 `i18n/` 과 규칙 | 9 |
| `docs/worklog/2026-10-22-web-i18n-semantic-keys.md` | 작업 기록 | 9 |

---

### Task 1: 인프라 — 사전 분리, `t(key, params)`, 조사 토큰, 누락 보고, 테스트 하네스 (키 rename 없음) — 완료 04369f2

- [x] `locale.ts` 의 `korean` → `locale.ko.ts`, `english` → `locale.en.ts` 로 옮기고 `locale.ts` 에서 import.
- [x] `format(template, params)`: `/\{(\w+)(?:\|([^|}]*)\|([^|}]*))?\}/g` 치환, 조사 토큰은 `withParticle`(`domain/korean.ts`) 적용, params 에 없는 토큰은 유지.
- [x] `translate(locale, key, params?)`: 사전 조회 뒤 `format`. 이전 중 임시 규칙 — 한국어는 `korean[key] ?? (/[가-힣]/.test(key) ? key : missing(key))`, 다른 언어는 `dict[key] ?? english[key] ?? missing(key)`. `스테이지 N` 특례는 Task 3 에서 제거.
- [x] `setMissingKeyHandler(fn)`: 모듈 변수. `main.tsx` 에서 `import.meta.env.DEV` 일 때만 `console.error('[i18n] missing', key)` + `window.__missingI18n` 집합 기록.
- [x] `LocaleProvider.t(key, params)`. `document.title` 의 `'AI 영상통화'` → `app.tagline`(다섯 사전).
- [x] `api/client.ts localized(key, params)`, `callStoryline.ts` 의 `named` 를 `t(key, { name })` 로, `openVideoCall.ts`·`PageErrorBoundary.tsx`·`callActionCategory.ts:129` 시그니처 맞춤.
- [x] `.replace('{…}', …)` 호출부(`CallActionSheet`·`PhotoChatStory`·`VideoCallPage:1800`·`AttendanceCard`·`ProfileFlipCard` 등 12곳) → params.
- [x] `keyCoverage.test.js`: vm 으로 `english` 꺼내는 `english()` 삭제 → `import { english } from './locale.en.ts'`, `korean` 추가. `usedKeys()` 수집 대상에서 `named` 제거(`t` 로 흡수). 래칫 `REMAINING_LEGACY_KEYS` 도입: 사용 키 중 한글 포함 키 수 ≤ 상수.
- [x] `locale.test.js`: `app()` 컨텍스트에 `korean, english` 주입, `export { english }` 덧붙임 삭제. 자리표시자 비교 정규식 `{[a-zA-Z_]+(\|[^}]*)?}` 로 바꾸고 `|…` 제거 뒤 비교. 세 번째 테스트(IOS/AND 파일 교차 검사)는 손대지 않는다.
- [x] `grep -rnE "===\s*t\(|t\([^)]*\)\s*===" src` 로 번역 결과를 비교하는 코드가 없는지 확인하고, 있으면 키 비교로 바꾼다.
- [x] 게이트 통과, 브라우저: 탭 제목이 다섯 언어로 바뀌는지, 출석 카드·사진 채팅 문구의 숫자·이름 치환.

### Task 2: `common.*`·`nav.*` + `components/` — 완료 2221edc (래칫 636→476; `"여자친구"` 옛 키는 Task 3 까지 네 사전에 남김)

- [x] 스크립트 `extract` 로 `components/` 의 한글 키와 두 영역 이상에서 쓰는 키(`닫기` 24 · `확인` 15 · `크레딧` 9 · `다시 시도` 9 · `뒤로` 7 · `영상통화` 6 …)를 뽑아 `mapping.json` 에 이름을 붙인다.
- [x] `apply` 로 호출부·네 사전 키 교체 + `locale.ko.ts` 에 새 키 추가(값 = 옛 한국어 키).
- [x] `QuickLoginSheet`·`PreregisterDialog`·`BlockConfirmDialog`·`DesktopSidebar`·`MobileNavigationDrawer` 의 삼항·`t(item.title)` 를 키로.
- [x] 래칫 내림, 게이트 통과. 브라우저: 하단 탭·사이드바·드로어·토스트·차단 확인·사전등록·빠른 로그인.

### Task 3: `domain/`·`api/`·`config/sampleData.ts` — 완료 (래칫 476→412; 서버 단계 이름은 t() 를 거치지 않고 폴백만 번역, `stageDisplayName`)

- [x] `callMission.ts`: `missionObjective`·`missionReward` 가 키를 돌려준다(`call.mission.*`). `stageBadgeText` 삭제 → 화면은 `t('stage.badge', { n: stageIndex(...) })`. `translate` 의 `스테이지 N` 정규식 특례 제거. `VideoCallPage:268`·`:1373` 의 `스테이지` 접두 치환 제거(서버 이름은 그대로, 폴백만 키). `callMission.test.js` 단언 갱신.
- [x] `serverErrorMessage.ts`(`error.*`), `webDailyLimit.ts`, `appOnlyFeature.ts`, `reportReasons.ts`, `callActionCategory.ts`, `callActionAccess.ts`, `callStage.ts`, `callStoryline.ts`, `profileCard.ts`, `creditPolicyCopy.ts`, `stores/morningCallStore.ts`: 키 반환 + `*_KEYS` export.
- [x] `termsDocuments.ts`: 제목 키(`terms.title.*`), `unavailable` 안내는 `terms.unavailable` + `{title}`.
- [x] `businessInfo.ts`: 라벨은 `business.*` 키, 회사명·대표자·번호·주소·메일은 params.
- [x] `config/sampleData.ts` 메뉴 title/subtitle 키, `PlansPage`/`RechargeSheet` 의 동의 항목 상수 키.
- [x] `keyCoverage.test.js` 의 `variableKeys()` 를 모듈이 내보낸 `*_KEYS` 펼치기로 축소. `'스테이지 {n}'` 항목 삭제.
- [x] 래칫 내림, 게이트 통과. 브라우저: 네트워크 끊고 API 오류 토스트(ko 는 서버 문장), 신고 사유 시트, 특별행동 카테고리, 약관 목록, 랜딩 하단 사업자 정보.

### Task 4: `call/` + `pages/call/` — 완료 (래칫 412→298; 삼항 25개 제거; 통화 화면 ko·en 로컬 확인)

- [x] `VideoCallPage`(삼항 64) · `CallStagePickerPage`(26) · `AffinityMeter`(12) · `CallResultView` · `WardrobeSheet` · `GirlfriendPerksSheet` · `CallActionSheet` 등 — 삼항은 다섯 사전 + `t(key, params)`.
- [x] `CallResultView` 실패 안내: `call.result.profileHint` 에 `{name|이|가}`. `girlfriendBenefits` 는 서로 다른 키 네 쌍(React `key` 로도 쓰이므로).
- [x] 필요하면 4a(`pages/call`) / 4b(`src/call`) 두 커밋. → 한 번에 끝냄(래칫 412→298), 브라우저 확인은 남음.
- [x] 래칫 내림, 게이트 통과. 브라우저: 스테이지 선택·소개 시트·통화 화면(배지·턴 카운터·호감도 aria)·결과(받침 있는 이름과 없는 이름 두 캐릭터)·여자친구 공개·의상 시트. 회선이 안 붙으면 회선 없이 열리는 화면까지만 보고 나머지는 dev 배포 뒤.

### Task 5: `pages/my/` — 완료 (Task 6 과 한 커밋; 래칫 298→116; 설정·고객센터 ko·es 로컬 확인) — 완료 (Task 6 과 한 번에; 래칫 298→116; 삼항 14개 제거; 플랜 문구는 sampleData `PLAN_KEYS`)

- [x] `ProfileForm`(12) · `PlansPage`(9) · `MorningCallPage`(8) · `MyPage` · `AccountSettingsSheet` · `BlockedListSheet` · `RechargeSheet` · `SettingsDetailPage` 등.
- [x] 래칫 내림, 게이트 통과(브라우저 확인은 남음). 브라우저: MY·설정 상세 8행·프로필 폼 검증 문구·플랜·모닝콜·차단 목록·충전 시트.

### Task 6: `pages/payment/` — 완료 (Task 5 와 한 커밋; 결제 복귀 화면은 로컬 미확인) — 완료 (Task 5 와 한 번에)

- [x] `BillingReturnPage` · `IdentityVerificationPage` · `PaymentHistoryPage` · `PaymentReturnPage`.
- [x] 래칫 내림, 게이트 통과(브라우저 확인은 남음). 브라우저: 결제 내역·본인인증 진입 화면(인증은 시작하지 않음)·복귀 페이지 직접 열기.

### Task 7: `pages/{profile,chat,explore,shorts}/` — 완료 (Task 8 과 한 커밋)

- [x] `ProfilePage`(36) · `ProfileFlipCard` · `GirlfriendGateSheet` · `ChatListPage` · `ChatRoomPage` · `ExplorePage` · `ShortsPlayerPage` · `ShortsGridPage`.
- [x] 래칫 내림, 게이트 통과. 브라우저: 프로필(플립 카드·여자친구 전용 안내)·채팅 목록/방·탐색·숏츠(유료 잠금).

### Task 8: 루트 페이지 · `pages/dev` — 완료 (래칫 0; 계정 삭제 페이지 본문은 화면 언어, 하단 영어 요약은 심사용으로 유지)

- [x] `LandingPage`(8 분기) · `LandingPricing` · `LoginPage` · `ProfileSetupPage` · `TermsConsentPage` · `ForceUpdatePage` · `AccountDeletionPage`(t 없는 한·영 병기 → 키) · `pages/dev/*`.
- [x] 래칫 0. 게이트 통과. 브라우저: 랜딩·로그인(연령 게이트)·프로필 설정·약관 동의·강제 업데이트(`web.min_version` 흉내)·계정 삭제·`/dev/*`.

### Task 9: 마무리 — 폴백·래칫 제거, 가드 활성화, 문서 — 완료 (ko 화면을 main 과 글자 단위 비교: 홈·프로필·피커 동일; 다섯 언어 설정 화면 누락 0) — 커밋 전 (원문 키 줄 en·hi·es 81·ja 85 삭제; `t(서버 문자열)` 은 `displayText`·`serverPlanName`; 번들 −16 KB)

- [x] `translate`: 모든 언어 `dict[key] ?? missing(key)`. 임시 한글 폴백·영어 폴백 삭제.
- [x] `keyCoverage.test.js`: 래칫 삭제 → (a) 사용 키 전부 정규식 일치 (b) ko 포함 다섯 사전 커버리지 (c) 다섯 사전 키 집합 `deepEqual` (d) 키마다 `|…` 뗀 자리표시자 집합·`\n` 수 동일 (e) en/ja/hi/es 값에 한글 없음. `locale.test.js` 의 hi/es 키 집합 비교는 (c) 로 흡수하고 `'홈'` 단언은 `nav.home` 으로.
- [x] `grep -rE "locale === '" src` 가 위 네 도메인 파일 + `i18n/` 만 남는지. 미사용 `withParticle`·`locale` import 없음(lint).
- [x] `WEB/README.md` §4 구조에 `i18n/` 줄과 규칙 한 단락(새 문구는 의미 키 + 같은 커밋에 다섯 사전, `t(key, params)`, 조사 토큰, 테스트가 막는 것). 지난 QA 계획의 "t() 로 감싸고 en·ja 추가" 규칙을 대체한다고 적는다.
- [x] `docs/worklog/2026-10-22-web-i18n-semantic-keys.md`: 무엇을/왜/지금 진행 중/다음 세션(iOS·Android 이전 순서, 번들 크기).
- [x] 설계서 상태를 **승인됨** 으로.
- [x] 최종 확인: ko 로케일 주요 화면을 `main` 체크아웃(다른 포트)과 나란히 비교해 차이 0; en/ja/hi/es 에 점 표기 없음; `window.__missingI18n` 빈 집합; `document.title` 다섯 언어; `npm run build` 산출물 크기 기록.

## PR 묶음

PR1 = 문서 + Task 1~3 · PR2 = Task 4 · PR3 = Task 5~8 · PR4 = Task 9. 어느 PR 도 한국어 화면을 바꾸지 않으므로 중간 상태가 main(=dev 배포)에 들어가도 안전하다.
