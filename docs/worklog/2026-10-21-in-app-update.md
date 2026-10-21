# 2026-10-21 앱 업데이트 안내 (Android 인앱 업데이트 + iOS 안내)

## 무엇을 바꿨나

Android 는 Google Play 인앱 업데이트(`df75e28`), iOS 는 "새 버전이 있어요" 알림과 강제 화면 App Store 링크 고정(`5fdecb7`).
브랜치 `feat/in-app-update`.

## 왜

새 버전을 알릴 길이 강제 게이트(`app.min_version`)뿐이었고, 그마저 스토어로 보내기만 했다. iOS 강제 화면 버튼은
`app.store_url` 이 비면 아무 일도 안 했다.

## 운영이 올리는 값 (app_config)

| 키 | 값 | 설명 |
|---|---|---|
| `android.in_app_update_enabled` | `true`/`false` | 유연(FLEXIBLE) 안내 스위치. 키 없으면 켜짐. 강제(IMMEDIATE)는 영향 없음 |
| `app.min_version[.android/.ios]` | `"1.0.35"` 등 | 기존 그대로. 이보다 낮으면 Android IMMEDIATE → 실패 시 강제 화면, iOS 강제 화면 |
| `app.latest_version.ios` | `"1.1"` 또는 `"1.1.41"` | **iOS 릴리스마다 올린다.** 비었거나 "0" 이면 안내 없음 |
| `app.update_message.ios` | 문자열(선택) | 안내 본문. 언어별이 아니다 — 비우면 앱 번역 문구 |

`app.latest_version.ios` 형식: 마케팅 버전(`MARKETING_VERSION`)만 쓰거나, 끝에 빌드 번호(`CURRENT_PROJECT_VERSION`)를
붙인다. 서버 값이 마케팅 버전보다 한 자리 길면 마지막 자리를 빌드로 본다(설치 1.1 / 빌드 36 → "1.1.36" 과 비교).

## 지금 진행 중인 것

- Play 인앱 업데이트는 Play 에서 설치한 빌드에서만 확인할 수 있다(내부 테스트 트랙 + 내부 앱 공유로 검증 가능).
  이 PR 에서는 단위 테스트까지만 했고 실기기 흐름은 보지 않았다.

## 다음 세션이 알아야 할 것

- Android 판단 로직은 `data/InAppUpdatePolicy.kt`(순수), Play 호출은 `update/InAppUpdates.kt`. "하루 한 번" 기록은
  SharedPreferences `dokilabs.in_app_update`.
- iOS [나중에] 기록은 UserDefaults `dokilabs.softUpdate.dismissedVersion`. 더 새 latest 를 올리면 다시 묻는다.
- 되돌리기: Android 유연 안내는 `android.in_app_update_enabled=false`, iOS 안내는 `app.latest_version.ios` 를 비우면 꺼진다.
