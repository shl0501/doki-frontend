# 2026-10-21 Android 통화 크레딧 규칙 · 특별행동 여자친구 잠금 · 입력줄 버그

## 무엇을 바꿨나
feat/android-call-credit 브랜치(커밋 해시는 PR 참조). 서버(api-svc)와 함께 맞춘 크레딧 계약을 Android 쪽에서 구현했고, iOS 통화 입력줄 한 곳을 고쳤다.

## 왜
대표 지시: 스테이지 도전 30크레딧, 가입 보너스 200, 여자친구 통화는 1분에 30, 크레딧이 떨어지면 입력과 응답을 막고 충전하도록 안내.
특별행동은 여자친구 전에는 전부 잠그고, 여자친구가 되면 애교·상호작용·매력은 무료, 프라이빗은 1개당 10크레딧.
경로·코드·필드명은 서버와 같은 계약을 따른다: 402 `INSUFFICIENT_CREDIT`, `POST /api/v1/calls/{id}/tick`, `billing`, `locked_reason`, 403 `GIRLFRIEND_REQUIRED`.

## 지금 진행 중인 것
- 서버(api-svc) 구현이 함께 진행 중이다. 서버가 배포되기 전에는 `billing` 이 오지 않아 tick 이 돌지 않는다(예전 동작 그대로).
- iOS·웹의 크레딧 규칙은 다른 세션이 맡는다. 이 브랜치의 iOS 변경은 VideoCallView.swift 의 inputBar 한 곳뿐이다.

## 다음 세션이 알아야 할 것
- tick 은 화면이 보일 때(Lifecycle STARTED)만 돈다. 백그라운드에서는 사지 않는다.
- 기기 시계가 서버보다 빠르면 0초 간격으로 tick 이 반복될 수 있어서 최소 간격 5초를 두었다(`CallTickSchedule.MIN_GAP_MS`).
- 크레딧이 떨어진 상태(`creditExhausted`)에서는 받는 소리를 음소거해 둔다. 해제하는 곳은 recheckCredit 이 200 을 받았을 때 하나뿐이다.
- 통화 화면 함수가 DEX 메서드 한도에 가깝다. 새 UI 는 CallCreditViews.kt 에 따로 두었다.
- 되돌리기: 이 PR 을 revert 하면 된다. 서버의 새 필드가 없을 때는 앱이 예전처럼 동작한다.
