# 화면 번역 의미 키 설계

**상태:** 승인됨 (WEB 적용 완료 2026-10-22; iOS·Android 는 후속)

**작성일:** 2026-10-22

**대상 저장소:** `frontend` (WEB · IOS · AND)

## 배경

세 클라이언트의 화면 번역은 **한국어 원문을 키로** 쓴다. WEB 은 `t('닫기')`, iOS 는 `LocaleStore.text("닫기")`
와 SwiftUI `Text("닫기")`, Android 는 `LocaleStore.text("닫기", "Close")` 꼴이고, 영어·일본어·힌디어·스페인어
사전이 그 한국어 문장을 키로 삼는다.

이 구조의 문제는 네 가지다.

1. 한국어 문구 하나를 고치면 네 언어 사전의 키를 전부 바꿔야 한다. 2026-10-22 스테이지 성공 문구 수정
   (`a70d78f`)이 세 플랫폼 14개 파일을 건드렸다.
2. WEB 의 `translate` 가 한국어에서 `korean[key] ?? key` 로 폴백하므로 한국어 사전 누락이 드러나지 않는다.
   Android 는 영어가 사전이 아니라 호출부 인자라 영어 누락이라는 개념 자체가 없다.
3. 이름·숫자가 들어가는 문장은 사전에 넣을 수 없어 화면 코드에 `locale === 'ko-KR' ? … : locale === 'ja-JP' ? …`
   삼항으로 다섯 언어 문장이 박혀 있다. WEB 에서 i18n 밖 33개 파일, iOS 23곳, Android 9곳이다.
4. 같은 문구의 영어가 플랫폼마다 다르게 갈린다(스테이지 성공 문구가 그랬다).

2026-10-05 사진 채팅 화면(`docs/specs/2026-10-05-stage-photo-chat.md` §번역 키)부터 `storyIntro.*` 같은
**의미 키**를 쓰기 시작했고, WEB 에는 98개가 있다. 이 문서는 그 꼴을 전체 규칙으로 세운다.

## 목표

- 화면은 **의미 키만** 넘긴다. 문장은 언어별 사전 한 곳에만 있다.
- 로케일은 한 곳(WEB `LocaleProvider`, iOS `LocaleStore.preferred`, Android `LocaleStore.selectedLanguage`)에서
  받고, 화면 코드는 로케일을 비교하지 않는다.
- 한국어도 사전이다. 어느 언어든 키가 빠지면 테스트가 막는다.
- 이름·숫자·조사는 사전 값의 자리표시자로 처리한다.
- 세 플랫폼이 같은 키 이름과 같은 자리표시자 문법을 쓴다.

## 비목표

- 문구 자체(한국어 원문)는 바꾸지 않는다. 이전 뒤 한국어 화면은 전과 같아야 한다.
- 새 언어를 추가하지 않는다. 지원 언어는 `ko-KR · en-US · ja-JP · hi-IN · es-ES` 그대로.
- 사전 지연 로딩, 서버에서 내려주는 번역, 복수형 엔진은 넣지 않는다.
- 서버가 주는 문자열(캐릭터 이름, 스테이지 이름, 약관 제목, 서버 오류 문장)은 번역 대상이 아니다.
- 이 문서는 세 플랫폼의 규칙을 정한다. 실행은 WEB 부터이고(`docs/superpowers/plans/2026-10-22-web-i18n-semantic-keys.md`),
  iOS·Android 는 별도 계획으로 뒤따른다.

## 규칙

### 1. 키 이름

- `area.item` 또는 `area.group.item`. 2~3단, 각 단은 lowerCamel.
  정규식 `^[a-z][a-zA-Z0-9]*(\.[a-z][a-zA-Z0-9]*){1,2}$`.
- `area` 는 **기능(폴더) 단위**다. 화면 이름이 아니다.

  `common nav app landing login terms profileSetup explore profile shorts chat call stage my settings plans
  recharge payment identity morningCall error report business storyIntro paid adultGate callCredit callLanguage
  attendance action affinity`

  (뒤의 아홉 개는 이미 쓰고 있는 영역이다.)
- 두 영역 이상에서 쓰는 문구는 `common.*` 로 올린다: `common.close` `common.confirm` `common.cancel`
  `common.retry` `common.back` `common.later` `common.credit` `common.login` …
- 한국어 원문 하나에 키 하나. 같은 한국어가 여러 화면에 있어도 키는 하나다. 영어가 달라져야 하는 자리가
  생기면 그때 키를 둘로 나눈다.
- 접근성 전용 문구(aria-label, accessibilityLabel, contentDescription)는 `…Aria` 접미. 화면 글자와 같은 문구면
  접미 없이 같은 키를 쓴다.
- 복수형 엔진은 없다. `{n}` 하나와 수에 중립인 문장으로 쓴다(`{n} turns`, `Turn {n}`). 꼭 갈라야 하면
  `key.one` / `key.other` 두 키를 두고 호출부가 고른다.
- 줄바꿈은 값 안의 `\n`. 화면은 그대로 줄을 바꿔 그린다.

### 2. 자리표시자와 조사

- 토큰은 `{id}`. 호출은 `t('attendance.day', { n: 3 })`.
- 한국어 조사는 **한국어 사전 값에만** `{name|이|가}` 꼴로 적는다. 포맷터가 값의 마지막 글자 받침을 보고
  (`withParticle`) 하나를 고른다. 다른 언어 값에는 `|` 토큰이 없으니 아무 일도 하지 않는다.

  ```
  ko: "프로필에서 {name|이|가} 좋아하는 걸 알아보고,\n그 이야기를 꺼내면 호감을 얻기 훨씬 쉬워요"
  en: "Check {name}'s profile for their interests.\nBringing them up makes it much easier to grow closer."
  ```
- params 에 없는 토큰은 그대로 남긴다(누락이 화면에 보이게).
- 다섯 언어의 같은 키는 `|…` 를 뗀 자리표시자 집합과 `\n` 개수가 같아야 한다.

### 3. 사전과 조회

- 언어마다 파일 하나. 키 집합은 다섯 파일이 완전히 같다.
- 조회는 `dict[locale][key] ?? missing(key)`. 다른 언어로 폴백하지 않는다. `missing` 은 키를 그대로 돌려주고
  개발 빌드에서만 보고한다(WEB: `console.error` + `window.__missingI18n`).
- 키 문자열을 보고 특례를 두지 않는다(WEB 의 `스테이지 N` 정규식 같은 것).

### 4. 도메인·API 계층

- 화면 밖(도메인·API·스토어)이 문구를 정할 때는 **키를 돌려준다**. 문장을 돌려주지 않는다.
- 키를 변수로 넘기는 모듈은 그 키 목록을 함께 내보낸다(WEB `export const MISSION_KEYS: readonly string[]`).
  커버리지 테스트는 그 목록만 펼친다.
- 고유명사(회사명·대표자·주소·메일)는 params 로 넘기고 사전 값에 넣지 않는다. 번역 사전에 한글이 남지 않게.

### 5. 테스트가 막는 것

- 화면이 부르는 모든 키가 규칙 1 의 정규식에 맞는다(한글·공백 금지).
- 모든 키가 다섯 사전에 있고, 다섯 사전의 키 집합이 같다.
- 키마다 자리표시자 집합·줄바꿈 수가 다섯 언어에서 같다.
- 한국어 외 사전 값에 한글이 없다.

### 6. 새 문구를 넣을 때

1. 의미 키를 정한다(규칙 1).
2. 같은 커밋에서 다섯 사전에 넣는다.
3. 화면은 `t(key, params)` 만 부른다. 로케일을 비교하지 않는다.

## 플랫폼별 대응

| | WEB | iOS | Android |
|---|---|---|---|
| 조회 | `t(key, params)` (`LocaleProvider`) / `localized(key, params)` (훅 밖) | `LocaleStore.text(key, params)` | `LocaleStore.text(key, params)` |
| 사전 | `src/i18n/locale.{ko,en,ja,hi,es}.ts` | `{ko,en,ja,hi,es}.lproj/Localizable.strings` | `data/{Korean,English,Japanese,Hindi,Spanish}Translations.kt` |
| 지금과 다른 점 | ko 사전 신설·폴백 제거·`t(key, params)` | 키만 바꿈, SwiftUI `Text("한국어")` 암묵 조회 금지, `%@` 대신 `{id}` | **영어 사전 신설**, `text(ko, en)` 폐지 |
| 가드 | `keyCoverage.test.js` | 신설(전역 커버리지) | `TranslationCoverageTest.kt` 를 의미 키·5사전으로 |

## 확인

- WEB 이전이 끝나면 한국어 화면은 전과 같고(한국어 값 = 옛 키), 다른 언어 화면에 `xxx.yyy` 점 표기가 보이지
  않으며, 개발 빌드의 `window.__missingI18n` 이 비어 있다.
- iOS·Android 는 각자의 계획에서 같은 기준으로 확인한다.
