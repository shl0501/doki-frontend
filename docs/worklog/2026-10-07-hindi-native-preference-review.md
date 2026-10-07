# 힌디어 네이티브 언어 저장과 통화 시작 회귀 수정

이 문서는 기존 Hindi content mapping 구현을 유지하면서 독립 검토에서 발견한 iOS·Android의 언어 저장 경쟁 조건을 수정한 결과를 기록한다. 작업 위치는 `/Users/johnhuh619/projects/frontend`이며, 쓰기 범위는 `IOS/**`, `AND/**`, 이 문서로 제한했다. WEB과 다른 저장소는 수정하지 않았다. commit·push·deploy·운영 데이터 변경·유료 음성 호출은 수행하지 않았다.

## 동작과 소유권

설정에서 언어를 선택하는 순간 선택 순번과 계정 소유권을 기록한다. 최초 `GET /members/me`를 시작한 뒤 선택 또는 세션이 바뀌면 응답을 적용하거나 후속 보정 PATCH를 보내지 않는다. iOS는 최초 GET과 보정 작업을 공유하고, Android는 새 통화 생성 경계에서 계정 언어 복원을 직접 기다린다. 두 플랫폼 모두 Root effect가 아직 복원을 등록하지 않은 cold start에서도 통화 시작 함수가 복원을 직접 시작한다. 이 세션에서 명시한 최신 선택은 서버 응답보다 우선한다.

각 계정은 별도의 저장 작업과 직렬 구간을 사용한다. iOS는 `TokenStore.sessionGeneration`, Android는 `DokiSession.changes`와 토큰을 소유권에 포함한다. 각 PATCH 직전에 소유 계정과 선택 순번을 확인하며, HTTP 요청에도 등록 당시 토큰을 사용한다. 새 계정은 이전 계정의 지연 요청을 기다리지 않는다. 이미 전송한 이전 계정의 첫 PATCH는 그 계정에서 완료될 수 있지만, 이전 선택의 후속 PATCH는 폐기한다.

회원은 `content_locale`을 먼저 저장한 뒤 `preferred_locale`을 별도 요청으로 저장한다. 게스트는 인증 토큰을 붙여 `content_locale`만 저장하고 UI 언어를 기기에 유지한다. 게스트의 초기 복원도 현재 기기 언어를 콘텐츠 언어에 연결한다. 게스트에서 회원 로그인으로 전환하면 새 계정에 저장된 UI 언어를 존중한다.

새 통화 생성은 계정 언어 복원과 콘텐츠 저장이 완료된 뒤에만 POST한다. 저장 실패는 원하는 언어와 미저장 상태를 남기며, 실패한 작업 자체는 큐에서 제거한다. 서버가 복구된 뒤 통화를 다시 시작하면 언어 저장을 재시도한다. 기존 run·turn 복구에는 새 언어를 저장하거나 pin을 교체하는 동작을 추가하지 않았다.

## 이 검토에서 직접 수정한 경로

아래 11개 소스·테스트 파일과 이 문서를 수정했다. 같은 파일에 먼저 존재한 Hindi mapping 변경은 유지했다.

| 경로 | 변경 내용 |
| --- | --- |
| `IOS/dokilabs/Services/LocaleStore.swift` | 선택 순번 검사, 전체 계정 복원 공유, 게스트 동기화와 새 통화 준비를 구현했다. |
| `IOS/dokilabs/Services/MemberAPI.swift` | 계정별 저장 직렬 처리, 고정된 요청 소유권과 실패 저장 재시도를 구현했다. |
| `IOS/dokilabs/Services/TokenStore.swift` | 토큰 또는 게스트 상태 변경 시 세션 세대를 갱신한다. |
| `IOS/dokilabs/Services/CallSessionAPI.swift` | 새 통화 생성 전에 언어 준비를 기다리고, 복구 경로의 pin은 유지한다. |
| `IOS/dokilabs/Views/SettingsDetailView.swift` | 선택 즉시 저장 작업을 등록하고 게스트 콘텐츠 저장을 연결한다. |
| `IOS/dokilabs/dokilabsApp.swift` | 게스트 진입·복원과 회원 전환에서도 언어 동기화를 실행한다. |
| `IOS/dokilabsTests/LocalePreferenceRaceTests.swift` | 지연 응답, 게스트 저장, 계정 전환, 실패 재시도와 새 통화 pin을 검증한다. |
| `AND/app/src/main/java/com/dokilabs/android/network/DokiApiClient.kt` | 저장 및 통화 생성 요청이 등록 당시 인증 토큰을 명시할 수 있게 한다. |
| `AND/app/src/main/java/com/dokilabs/android/network/DokiRepository.kt` | 계정별 직렬 처리와 선택 순번 검사, 게스트 동기화와 통화 전 저장을 구현한다. |
| `AND/app/src/main/java/com/dokilabs/android/MainActivity.kt` | 설정·초기 복원에서 소유권을 확인하고 게스트 언어 저장을 연결한다. |
| `AND/app/src/test/java/com/dokilabs/android/network/MemberLocaleTest.kt` | 기존 7개 테스트에 경쟁 조건과 계정 전환 테스트를 추가했다. |

`CharacterProfileAPI`, 기존 `MemberLocaleTests`, Android `ContentLocale`·`Models`·테스트 의존성에는 이 검토의 추가 변경을 넣지 않았다. 기존 `docs/worklog/2026-10-07-hindi-content-locale.md`는 최초 구현 기록이며, 네이티브의 추가 수정 및 검증 결과는 이 문서를 따른다.

## 실패 재현과 검증 범위

URLProtocol과 MockWebServer가 HTTP 응답을 대체하며, 실제 MemberAPI·DokiRepository·통화 생성 함수를 실행한다. 지연된 GET은 요청 시점의 계정 응답을 보관하고, 언어 PATCH 또는 통화 POST와 의도적으로 순서를 교차시킨다. 테스트 서버는 통화 POST 시점의 저장된 콘텐츠 언어를 기록하므로 잘못된 `ko` pin을 실제 요청 경계에서 확인할 수 있다.

- 첫 회귀 테스트는 수정 전에 iOS 6개 중 5개, Android 11개 중 4개가 실패했다. 오래된 GET의 언어 덮어쓰기, 게스트 저장 누락, 늦은 이전 저장의 역전, 저장 전 통화의 `ko` pin을 재현했다.
- 추가 회귀 테스트는 수정 전에 Android의 느린 초기 GET 뒤 `ko` 통화 생성과 이전 계정 선택을 새 계정 토큰으로 보내는 문제를 재현했다.
- iOS는 실패한 preference 작업으로 통화 재시도가 계속 거절되는 문제와 새 계정의 저장이 이전 계정 작업 뒤에 대기하는 문제를 재현했다.
- iOS는 계정 GET 실패를 무시하고 기기 언어 `en`으로 통화를 생성하는 문제도 별도 테스트에서 재현했다.
- iOS는 새 언어 저장이 끝난 뒤 오래된 GET을 폐기하면 정상 통화를 잘못 차단하는 문제를 재현했다. 폐기된 응답과 네트워크 실패를 구분하여 새 조회로 이어 간다. 이 수정 도중 공유 작업 정리 순서로 `testFreshCallContinuesWithLatestChoiceAfterDiscardingOlderAccountGET`가 끝나지 않는 실행을 중단했다. 완료된 복원 작업을 결과 반환 전에 정리하고 작업 순번으로 새 복원의 포인터를 보호한 뒤 전체 테스트를 다시 실행했다. 이후 한 실행에서 cold start 관련 2개 테스트가 이전 테스트의 선택을 읽는 실패를 보였다. 중단된 시뮬레이터에 남은 test token을 각 사례가 재사용한 것이 원인이므로, 각 테스트에 독립적인 테스트 인증 token을 생성하여 계정 상태를 격리했다.

최종 검증에서는 iOS Simulator 전체 109개와 Android 전체 단위 테스트 113개가 모두 통과했다. 두 실행 모두 failure·error·skip은 0개다. iOS는 새 경쟁 조건 테스트 12개를 포함하며 앱·테스트 target을 함께 빌드했다. Android는 locale 테스트 17개를 포함하며 `:app:assembleDebug`도 성공했다. `git diff --check`도 통과했다.

최종 iOS 실행에는 경고가 없었다. 이전 전체 컴파일에서는 기존 `SharedComponents`와 `VideoCallView`의 Swift 6 관련 경고 등이 출력됐으며, Android에서도 기존 deprecation·name shadow 경고가 출력됐다. 이 수정에서 해당 기존 경고를 해결했다고 주장하지 않는다.

검증 산출물은 다음 위치에 보관되어 있다.

- iOS 최종 결과는 `/Users/johnhuh619/Library/Developer/XcodeBuildMCP/workspaces/relationship-quest-chat-160dadb58f2f/result-bundles/test_sim_2026-10-07T14-10-34-513Z_pid25704_dc171ced.xcresult`에 기록되어 있다.
- iOS 최종 빌드·테스트 로그는 `/Users/johnhuh619/Library/Developer/XcodeBuildMCP/workspaces/relationship-quest-chat-160dadb58f2f/logs/test_sim_2026-10-07T14-10-34-512Z_pid25704_d0928212.log`에 기록되어 있다.
- Android의 최종 실행 로그는 `/Users/johnhuh619/projects/frontend/AND/build/hindi-native-full.log`에 기록되어 있다.
- Android XML 결과는 `/Users/johnhuh619/projects/frontend/AND/app/build/test-results/testDebugUnitTest/`에 기록되어 있다.
- Android debug APK는 `/Users/johnhuh619/projects/frontend/AND/app/build/outputs/apk/debug/app-debug.apk`에 생성되어 있다. 시뮬레이터와 단위 테스트는 새 통화 생성 및 기존 turn 복구 코드를 검증하며, 운영 서버나 실제 음성통화의 종단 연동 검증은 수행하지 않았다.
