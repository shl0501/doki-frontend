# 힌디어 UI와 계정 콘텐츠 언어 연결

`frontend`의 `codex/hindi-locale`에서 작업했다. WEB·IOS·AND에 이미 있는 힌디어 번역과 언어 선택 화면은 유지했다. API의 최신 `origin/main`은 `be66f13`이며, `preferred_locale: hi-IN`과 migration114가 이미 있다는 전제를 반영했다. 이 변경은 계정의 `content_locale` 연결을 보완한다.

## 동작

세 플랫폼은 같은 매핑을 사용한다.

| UI locale | 계정 content_locale |
| --- | --- |
| `ko-KR` | `ko` |
| `en-US` | `en` |
| `ja-JP` | `ja` |
| `hi-IN` | `hi` |

기존 언어 저장 호출은 먼저 `PATCH /api/v1/members/me/preferences`에 `{"content_locale":"hi"}`를 보내고, 성공하면 같은 endpoint에 `{"preferred_locale":"hi-IN"}`을 보낸다. 서버는 한 요청에 한 언어 필드만 허용하므로 두 필드를 같은 body에 넣지 않는다. 콘텐츠 저장이 실패하면 UI 선호 저장 요청을 보내지 않고 기존 호출자에게 실패를 전달한다. 두 요청은 별도의 저장이므로 하나의 원자적 변경은 아니다.

로그인·세션 복원 때 서버에 UI 선호가 없으면 현재 기기 언어를 두 필드에 기록한다. 서버에 `hi-IN`이 저장되어 있으나 콘텐츠 언어가 예전 `ko`로 남아 있으면 콘텐츠 언어만 `hi`로 보정한다. 두 값이 이미 맞으면 저장 요청을 생략한다. Android는 설정 화면뿐 아니라 기존 로그인·복원 진입 경로에서도 이 동기화를 수행한다. 가입 프로필 화면은 기존 언어 저장 API를 그대로 호출하므로 같은 매핑이 적용된다.

스토리를 포함한 캐릭터 상세 조회는 선택한 UI 언어를 콘텐츠 언어로 변환하여 `GET /api/v1/characters/{id}?locale=hi`로 요청한다. 최신 API의 query 이름은 `locale`이며, `localize` 플래그는 사용하지 않는다. query를 명시하면 게스트도 선택한 언어로 스토리를 요청할 수 있다. 게스트도 인증된 계정을 가지므로 대화 언어는 `content_locale`로 저장할 수 있다. 기존 인증·캐시 무효화 설정은 유지한다.

## 변경 경로

WEB에서 다음 파일을 변경하거나 추가했다.

- `WEB/src/i18n/contentLocale.ts`에 콘텐츠 언어 타입과 매핑을 추가했다.
- `WEB/src/api/memberApi.ts`에 두 언어의 순차 저장과 초기 계정 동기화를 연결했다.
- `WEB/src/api/types.ts`에 계정 응답의 `content_locale`을 추가했다.
- `WEB/src/App.tsx`에서 로그인 동기화 경로를 연결했다.
- `WEB/src/api/characterApi.ts`에서 스토리 조회의 `locale` query를 연결했다.
- `WEB/src/api/memberApi.test.js`에서 실제 API·HTTP client를 실행하는 회귀 테스트를 추가했다.

IOS에서 다음 파일을 변경하거나 추가했다.

- `IOS/dokilabs/Services/LocaleStore.swift`에 매핑과 기존 계정의 콘텐츠 언어 보정을 추가했다.
- `IOS/dokilabs/Services/MemberAPI.swift`에 계정 응답 필드와 두 언어의 순차 저장을 추가했다.
- `IOS/dokilabs/Services/CharacterProfileAPI.swift`에 스토리 조회의 `locale` query를 연결했다.
- `IOS/dokilabsTests/MemberLocaleTests.swift`에 실제 저장 요청을 실행하는 테스트를 추가했다.
- `IOS/dokilabsTests/CharacterProfileAPITests.swift`에서 힌디어 query와 기존 인증·캐시 계약을 검증했다.

AND에서 다음 파일을 변경하거나 추가했다.

- `AND/app/src/main/java/com/dokilabs/android/data/ContentLocale.kt`에 매핑을 추가했다.
- `AND/app/src/main/java/com/dokilabs/android/data/Models.kt`에 계정 응답의 `contentLocale`을 추가했다.
- `AND/app/src/main/java/com/dokilabs/android/network/DokiRepository.kt`에 두 언어의 순차 저장·초기 동기화·스토리 query를 연결했다.
- `AND/app/src/main/java/com/dokilabs/android/MainActivity.kt`에서 기존 로그인·복원 및 설정 동기화 경로를 연결했다.
- `AND/app/src/test/java/com/dokilabs/android/network/MemberLocaleTest.kt`에 실제 HTTP client와 repository를 실행하는 테스트를 추가했다.
- `AND/app/build.gradle`에 기존 OkHttp와 같은 버전의 테스트 전용 `mockwebserver:4.12.0` 의존성을 추가했다.

## 검증

수정 전에 실제 WEB `memberApi → client → HTTP` 경계를 실행했다. `hi-IN` 저장 뒤 계정의 콘텐츠 언어가 `ko`로 남고, 콘텐츠 저장 실패도 감지하지 못하는 테스트 실패를 확인했다. 최신 스토리 계약에 맞춘 `locale=hi` 요청 테스트도 수정 전에 실패를 확인했다. 수정 후 두 경계의 테스트가 통과했다. 테스트는 네트워크만 대체하며 운영 서버나 실제 계정에는 요청하지 않는다.

- `WEB`의 최종 `npm test`는 192개가 모두 통과했다.
- `WEB`의 `npm run build`는 TypeScript 검사와 Vite 빌드를 통과했다.
- `WEB`의 `npm run lint`는 오류 없이 종료했다. 수정 파일에는 경고가 없으며, 다른 파일에서 경고 46개를 보고했다.
- iOS Simulator의 최종 전체 테스트 109개가 모두 통과했다. 이 실행에서 앱과 테스트 target도 빌드했다.
- `AND`의 최종 `:app:testDebugUnitTest`는 locale 테스트 17개를 포함한 113개가 모두 통과했다.
- `AND`의 `:app:assembleDebug`는 성공했다.
- `git diff --check`는 통과했다.

## 추가 수정 여부와 연동 범위

추가 번역이나 언어 선택 UI 수정은 필요하지 않다. 세 플랫폼의 기존 지원 목록과 선택 UI가 이미 `hi-IN`을 제공하며, 기존 번역 커버리지 테스트에서 WEB·iOS·Android의 힌디어 리소스를 검증한다. 가입 프로필 화면도 기존 저장 API를 재사용하므로 별도의 화면 변경이 필요하지 않다.

실제 서버 연동은 API 담당 작업의 `content_locale: hi` 지원에 의존한다. 이 작업에서는 그 계약에 맞춘 frontend 요청을 검증했으며, 서버 migration·데이터베이스·통화 생성까지 포함한 실제 연동 테스트는 실행하지 않았다. `frontend` 외부 파일을 수정하지 않았고, commit·push·deploy는 실행하지 않았다.

## 독립 검토 후 웹 보완

이전 `hi-IN/ko`를 읽은 계정 복원 응답이 지연된 사이 사용자가 `ja-JP`를 저장하면, 늦은 복원이
다시 `hi`를 저장하는 실패를 재현했다. `memberApi`는 언어 저장 의도를 기억하고 복원 응답이
오래됐는지 서버에 PATCH하기 전에 확인한다. 두 언어 PATCH는 하나의 순차 작업으로 처리하므로
빠른 연속 선택도 최종 UI·콘텐츠 언어 쌍을 뒤섞지 않는다.

게스트의 설정과 초기 복원도 계정 콘텐츠 언어를 저장한다. 게스트의 UI 선호는 기기에 유지한다.
`callApi.start`는 게스트의 현재 콘텐츠 언어 저장과 대기 중인 설정 저장이 완료된 뒤 통화를 요청한다.
저장 실패 시 통화 요청을 보내지 않는다. 기존 run의 언어 pin은 서버의 재진입 계약을 따른다.

늦은 GET 응답, 빠른 연속 저장, 게스트 신규 통화, 회원의 저장 중 통화 시작과 게스트 저장 실패를
실제 HTTP 경계 테스트로 검증했다. 웹의 최종 build와 lint도 통과했으며 기존 경고 46개는 동일하다.
네이티브의 같은 경계에 대한 후속 수정·검증은 별도 작업 보고서에 기록한다.

추가 검토에서 복원의 GET 완료 전에 통화가 시작되는 실패, 저장 503이 이후 통화 재시도를 계속
막는 실패, 이전 계정의 대기 중인 PATCH가 새 계정의 토큰으로 전송되는 실패를 재현했다.
이제 계정별 문맥이 GET을 포함한 전체 복원을 추적하고, 실패한 저장의 원하는 언어를 보존하여
통화 시작 때 재시도한다. 계정 전환·로그아웃은 이전 문맥을 취소하며 각 PATCH 전에 소유자를
확인한다. 취소된 저장은 이후 통화를 막지 않는다. 자식 통화 effect가 부모 복원 effect보다
먼저 실행되면 통화 경로가 복원을 직접 시작한다. 추가 회귀를 포함한 locale HTTP 테스트 18개와
전체 웹 테스트 192개가 통과했다. 네이티브의 최종 검증은
`docs/worklog/2026-10-07-hindi-native-preference-review.md`에 기록했다.
