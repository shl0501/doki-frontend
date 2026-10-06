# 안드로이드 Play 인앱결제(크레딧 소모성 상품)

## 무엇을 바꿨나
AND 앱에 Google Play Billing(`com.android.billingclient:billing:9.1.0`)을 붙여 MY 화면에서 크레딧을 충전한다.
브랜치 `feat/android-play-billing` (커밋 해시는 PR 참조).

## 왜
- 결제는 빌드 상수(`DokiConfig.PAYMENTS_ENABLED=true`)와 서버 스위치 `payment.iap_enabled`, 기존
  `android.store.sells_digital_goods` 셋의 AND 로 연다(`StorePolicy.canTopUp`). 문제가 생기면 서버에서 끈다.
- 플랜·모닝콜 월 요금·무료 크레딧 줄은 구독 결제가 없어 `DokiConfig.PLANS_ENABLED=false`(`StorePolicy.sellsPlans`)로
  따로 닫았다. 예전에는 `canTopUp` 하나에 묶여 있어서, 크레딧 결제를 켜면 눌러도 아무 일 없는 플랜 화면이 같이 열렸다.
- `billing-ktx` 가 아니라 본체를 쓴다. ktx 9.x 는 kotlin-stdlib 2.2 를 끌고 오는데 프로젝트 Kotlin 컴파일러는 1.9.25 다.

## 흐름
- 시트(`billing/CreditTopUpSheet.kt`): 소비 안 된 구매 복구 → `/credits/packages`(`X-Client-Platform: android`)
  → `store_product_id` 있는 항목만 `queryProductDetailsAsync(INAPP)` → 스토어 현지 가격 표시.
- 구매(`billing/PlayBillingManager.kt`): PURCHASED → `POST /payments/iap/google` → granted/already_granted 일 때만 `consumeAsync`.
  서버 실패면 소비하지 않는다. PENDING 은 안내만. 게스트·로그아웃 상태에서는 서버로 보내지 않는다.
- 앱 시작·로그인(`sessionGeneration` 변화) 때 `queryPurchasesAsync(INAPP)` 로 복구.

## 지금 진행 중인 것
- 서버(`/payments/iap/google`, `store_product_id`, `payment.iap_enabled`)는 아직 배포 전. 서버 배포 전에는 스위치가 꺼져 있어 화면에 안 보인다.

## 다음 세션이 알아야 할 것
- 끄는 법: 서버 `app_config` 의 `payment.iap_enabled` 를 false. 빌드에서 빼려면 `PAYMENTS_ENABLED=false`.
- 서버가 영구 거절(예: 위조 토큰)해도 앱은 소비하지 않고 다음 실행 때 다시 보낸다 — 서버는 같은 토큰 재요청을 가볍게 처리해야 한다.
- 상품 ID 는 앱에 하드코딩하지 않는다. 서버가 내려준 `store_product_id` 만 쓴다.
