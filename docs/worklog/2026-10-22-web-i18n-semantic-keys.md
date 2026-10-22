# 웹 화면 번역 — 한국어 원문 키 → 의미 키

## 무엇을 바꿨나

- WEB 화면 번역 키를 한국어 원문(`t('닫기')`)에서 의미 키(`t('common.close')`)로 전부 옮겼다 — 브랜치
  `feat/web-i18n-semantic-keys`. 규칙 정본은 `docs/superpowers/specs/2026-10-22-i18n-semantic-keys-design.md`,
  실행 계획은 `docs/superpowers/plans/2026-10-22-web-i18n-semantic-keys.md`.
- 커밋(`git log --oneline a70d78f..HEAD`):
  - `74a208e` docs: i18n 의미 키 설계서·WEB 실행 계획
  - `04369f2` 인프라(사전 분리·`t(key, params)`·조사 토큰·누락 보고·래칫)
  - `2221edc` 공용·내비·components 슬라이스
  - `f92976f` 도메인·API·설정 슬라이스
  - `5a03152` 통화 화면 슬라이스(call/·pages/call/)
  - `ccf7f78` MY·설정·결제 슬라이스(pages/my/·pages/payment/)
  - `a9205e9` 프로필·채팅·탐색·숏츠·루트 페이지 슬라이스
  - (마지막 커밋) 마무리 — 폴백·래칫 제거, 가드, 옛 사전 키 삭제, 문서
- 수치: 사전 다섯 개가 각각 의미 키 974개(키 집합 동일). 바꾼 호출부 약 1000곳, 화면 코드의
  `locale === '…'` 삼항 사슬 약 70개 제거. 원문 키 래칫 636 → 476 → 412 → 298 → 116 → 0.
- 마무리에서 한 일:
  - `translate` 는 모든 언어 `dict[key] ?? missing(key)`. 한국어 원문 키 임시 규칙과 ja/hi/es 의 영어 폴백을 걷었다.
  - en/ja/hi/es 에 남아 있던 원문 키 줄(en·hi·es 81, ja 85)을 지웠다 — `src` 어디에서도 키로 부르지 않음을 확인한 뒤.
  - `keyCoverage.test.js` 래칫 → 가드 다섯 개: (a) 화면 키는 의미 키 꼴 (b) 다섯 사전에 모두 있음 (c) 키 집합 동일
    (d) 키마다 자리표시자 집합·`\n` 수 동일 (e) 한국어 외 값에 한글 없음. 그리고 어디서도 부르지 않는 키는 경고만 찍는다.
  - `t(서버 문자열)` 을 걷었다(아래 「다음 세션」의 규칙).
  - 랜딩 배너 정의를 `src/domain/landingBanners.ts` 로 옮기고 `LANDING_BANNER_KEYS` 를 내보냈다.
- 번들(`dist/assets/*.js` 합계): main(`a70d78f`) 1,213,037 B → 1,196,973 B (−16,064 B, −1.3%).

## 왜

- 한국어 문구 하나를 고치면 네 언어 사전의 키를 다 바꿔야 했다(`a70d78f` 가 세 플랫폼 14개 파일).
- 한국어는 `korean[key] ?? key` 로 폴백해 누락이 안 보였고, 이름·숫자가 든 문장은 화면 코드에 다섯 언어
  삼항으로 박혀 있었다. 이제 문장은 사전 한 곳에만 있고 누락은 테스트와 개발 빌드(`window.__missingI18n`)가 잡는다.

정한 것:

- **서버 문자열은 번역하지 않는다.** 서버 단계 이름·캐릭터 이름·서버 오류 문장·주문 상품명은 그대로 그린다.
  예외 하나: 구독 `plan_name` 이 로컬 플랜과 같은 한국어 이름("라이트"·"프리미엄")이면 그 플랜 키로 그린다
  (`config/sampleData.ts serverPlanName`, 모르는 이름은 그대로). 옛 사전이 이 두 낱말을 번역하고 있었고,
  iOS 도 `LocaleStore.text("라이트")` 를 쓴다. 서버 `/api/v1/subscriptions` 는 api-svc 에 아직 없어 실제 이름은 확인하지 못했다.
- **원문 키는 지웠다.** 다섯 사전에는 의미 키만 있다.
- **한국어 값 = 옛 키.** 그래서 한국어 화면은 전과 같다.
- **조사는 한국어 값의 `{name|이|가}` 토큰**으로(`withParticle`). 다른 언어 값에는 `|` 가 없다.
- `AccountDeletionPage` 본문은 화면 언어를 따르고, 하단 영어 요약은 스토어 심사용으로 그대로 둔다.
- Google 로그인 버튼 언어는 `api/socialLogin.ts` 의 로케일 표(`googleButtonLocale`)로 고른다(사전 밖).

## 지금 진행 중인 것

- WEB 이전은 끝났다(브랜치 `feat/web-i18n-semantic-keys`, push·PR 전). lint 에러 0(경고 48 그대로), `npm test` 243 통과, `npm run build` 통과.
- 마지막 확인은 로컬 브라우저로 했다: ko 홈·프로필·스테이지 선택 본문이 `main` 과 글자 단위로 같고, 다섯 언어 설정 화면에서
  점 표기 없음·`window.__missingI18n` 빈 집합·`document.title` 다섯 언어 확인. dev 배포 뒤 실제 도메인에서 한 번 더 본다.
- 검수(#205 병합 뒤 후속): 사용자 지시로 원어민 대신 언어별 Claude(Opus) 검수자가 아래 키를 한국어와 대조해 실제 오류만 고쳤다 —
  en 12건(`profile.gate.*`·`profile.gatedBannerCount` 의 "여자친구가 되면" 주어 오역, 결제 안내 "환불"→"취소", 법정 보관 문구의 "등" 누락),
  ja 23건(`terms.unavailable` 에 제목을 끼우면 비문이 되던 것을 「{title}」の最新版… 꼴로, 동의 제목을 …への同意 명사형으로 통일, 本人認証→本人確認,
  요금제 혜택 목록 꼴 통일), hi 13건(명령형 혜택 문구, 청약철회 오역, 용어 통일), es 10건(`common.girlfriendOnly`·`profile.gate.*`·`profile.gatedBanner*`
  주어 오역, escenarios→etapa, 법정 보관 문구). 사람 원어민 확인은 아직 없다.
- 에이전트가 쓴 번역이라 원어민 확인이 필요한 키(검수 완료, 참고용):
  - Task 1 결제 안내 3개
  - Task 5 `plans.feature.*` 7개
  - Task 7 `profile.failure.identityBody`, `profile.gate.*` 의 es 5개
  - `account.deletion.*` 의 ja/hi/es 26개
- 옮기면서 보인 비한국어 화면 차이: ja 약관 제목 표현, hi `profile` 배지 표현, es 여자친구 게이트 시트가 이제
  스페인어(전에는 영어 폴백), `call.preparing` 문구.
- 어디서도 부르지 않는 의미 키 3개가 경고로 뜬다: `storyIntro.following`, `loginAge.message`, `loginAge.underage`
  (이번 이전 전부터 있던 키 — 지울지는 따로 정한다).

## 다음 세션이 알아야 할 것

- **`t(서버 문자열)` 금지.** 상태 하나가 키와 서버 문장을 함께 담을 수 있으면 규칙은 "모듈이 정한 문구는 키,
  서버·`Error` 에서 온 문장은 표시 글 그대로"이고, 화면은 `displayText(t, x)`(`src/i18n/locale.ts`, 의미 키 꼴이면
  번역·아니면 그대로)로 그린다. 지금 쓰는 곳: 로그인 오류(`authStore.errorMessage`), 통화 마이크 오류·턴 오류,
  결제 복귀 상품명. 항상 키만 담는 상태(`useVoiceReplay` 의 `call.replay.*`, 모닝콜 `morningCall.*`)는 그냥 `t()`.
- 새 문구는 의미 키 + 같은 커밋에 다섯 사전. 변수로 키를 넘기는 모듈은 `*_KEYS` 를 내보내고
  `keyCoverage.test.js variableKeys()` 에 펼친다.
- iOS 이전(별도 계획): `LocaleStore.text(key, params)`, 의미 키는 WEB 과 같은 이름, `{ko,en,ja,hi,es}.lproj/Localizable.strings`
  를 의미 키로 다시 쓰고 `%@` 대신 `{id}`, SwiftUI `Text("한국어")` 암묵 조회 금지, 전역 커버리지 테스트 신설.
- Android 이전(별도 계획): 영어 사전 신설(`EnglishTranslations.kt`), `text(ko, en)` 폐지 → `text(key, params)`,
  `TranslationCoverageTest.kt` 를 의미 키·다섯 사전 기준으로.
- 키 이름을 세 플랫폼이 같이 쓰려면 WEB 사전(`WEB/src/i18n/locale.ko.ts`)이 출발점이다.
