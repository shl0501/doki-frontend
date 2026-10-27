# 안드로이드 메타 설치 이벤트 (2026-10-27)

## 무엇을 바꿨나

안드로이드에 메타 SDK(`facebook-core` 18.3.0)를 넣어 설치·앱 실행·가입(`fb_mobile_complete_registration`)을 메타로 보낸다. 커밋은 `feat/android-meta-install` 브랜치의 첫 커밋.

## 왜

메타 광고 5개 캠페인(목표 "앱 설치수 극대화")이 전부 설치 결과 0이었다. 앱에 메타 SDK가 없어서 메타가 설치를 볼 수 없었다. 신호가 없으니 메타는 클릭만 많은 곳(인도)에 예산을 몰았다. 통합 캠페인 클릭 48,370 중 48,327이 인도였고, 한국은 이틀 동안 예산 ₩100,000 중 ₩6,216만 썼다.

## 지금 진행 중인 것

- 키가 없으면 SDK가 꺼진다. `AND/local.properties`에 `META_APP_ID`, `META_CLIENT_TOKEN`을 넣어야 켜진다. 값은 메타 앱 대시보드 → 설정 → 기본 설정(클라이언트 토큰은 설정 → 고급)에 있고, 광고 관리자의 앱 "PING"과 같은 메타 앱이어야 한다. **키 없이 빌드한 릴리스는 아무것도 보내지 않는다.**
- Play Console 데이터 보안 섹션에 "광고 ID·앱 상호작용을 제3자(메타)와 공유"를 추가해야 한다. 개인정보처리방침에도 메타를 넣어야 한다.
- 메타 앱 대시보드의 안드로이드 플랫폼(패키지 `com.dokilabs.android`, 클래스 `com.dokilabs.android.MainActivity`)은 이미 등록돼 있었다. "앱 내 구매 자동 로깅"이 켜져 있어 결제는 SDK가 자동으로 보낸다 — 수동 Purchase 로깅을 추가하면 두 번 집계된다.
- 이 worktree의 `AND/local.properties`에는 두 키가 들어가 있다(2026-10-27). 릴리스 AAB를 다른 사본에서 빌드하면 그 사본의 `local.properties`에도 넣어야 한다.

## 다음 세션이 알아야 할 것

- 권한은 새로 늘지 않는다. AD_ID와 ADSERVICES 권한은 이미 Firebase Analytics가 넣고 있었다.
- 켜고 끄는 것은 매니페스트 플레이스홀더 `META_SDK_ENABLED` 하나다. 되돌리려면 키를 비우고 빌드하면 된다(코드를 되돌릴 필요 없음).
- Kotlin 1.9 프로젝트라 SDK 19.x로 올리기 전에 kotlin-stdlib 버전을 확인해야 한다(18.x는 1.8.20).
- 결제(Purchase) 이벤트는 코드로 보내지 않는다. 메타 앱 설정의 앱 내 구매 자동 로깅이 대신한다.
- `TranslationCoverageTest`는 이 변경 전부터 메인에서 실패한다(18세 확인 문구의 ja/es 누락).
