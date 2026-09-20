# 웹 결제 변경사항 중 iOS 반영 필요 목록

작성일: 2026-09-19

이번에 웹에 먼저 반영한 결제·크레딧 관련 변경 중, iOS 앱에 별도로 구현해야 하는 것과
백엔드 공통으로 이미 처리되는 것을 구분한 문서다.

## 결론

백엔드의 크레딧 회수·내역 메타데이터는 플랫폼 공통이다. iOS가 같은 API를 호출하면
자동으로 적용된다. 반면 iOS에는 현재 실제 결제 화면이 없고, `AppConfig.paymentsEnabled`
도 `false`이며 `SettingsView`의 충전 UI는 샘플 크레딧을 로컬에서 더하는 상태다.

따라서 iOS에서 실제 결제까지 제공하려면 아래 네 가지를 구현해야 한다.

1. 결제 시작과 결제 결과 확인
2. 결제·환불 내역 화면
3. 결제 약관 동의 화면
4. 크레딧 유효기간 표시

## 이미 백엔드 공통으로 처리된 것

- 포트원 결제 금액 사전등록 및 서버 검증
- 결제 완료 시 크레딧 적립
- 포트원 관리자/외부 환불 웹훅 수신
- 외부 환불 시 누적 취소액만큼 크레딧 회수
- 중복 웹훅·중복 환불에 대한 멱등 처리
- `credit_history.created_at`, `credit_history.expires_at` 저장
- 사용한 크레딧은 잔액까지만 회수하고 초과분은 로그로 남김

관련 API:

```text
GET  /api/v1/members/me/credits
GET  /api/v1/members/me/payments
POST /api/v1/payments/prepare
POST /api/v1/payments/{orderId}/complete
POST /api/v1/payments/{orderId}/cancel
```

## iOS에서 필요한 구현

### 1. 실제 결제 진입

현재 대상 파일:

```text
IOS/dokilabs/Theme/AppConfig.swift
IOS/dokilabs/Views/SettingsView.swift
IOS/dokilabs/Models/Models.swift
```

현재 `SettingsView.rechargeSheet`는 `SampleData.creditPackages`를 보여주고,
구매 버튼이 로컬 `creditBalance += package.credits`만 수행한다.

필요한 흐름은 웹과 동일하다.

```text
패키지 조회
  → POST /payments/prepare
  → 결제창 호출
  → paymentId로 POST /payments/{id}/complete
  → GET /members/me/credits로 잔액 갱신
```

단, iOS 디지털 콘텐츠 결제는 App Store 정책 검토가 필요하다. 포트원 웹 결제창을
앱 안에서 직접 여는 방식으로 확정하기 전에, 앱 결제 정책에 맞는 방식(웹 결제 유도,
StoreKit, 별도 웹뷰 정책)을 결정해야 한다.

### 2. 결제 내역 화면

현재 iOS에는 결제 내역 API 모델/화면이 없다. 아래 응답을 Codable 모델로 추가한다.

```json
{
  "id": 123,
  "transaction_type": "충전",
  "change_amount": 110,
  "paid_amount": 110,
  "free_amount": 0,
  "created_at": "2026-09-19T06:28:05Z",
  "expires_at": null
}
```

표시 형식:

```text
크레딧 충전
+110 크레딧
2026. 9. 19. 오후 3:28 · 유효기간 없음
```

대상 위치 예시:

```text
IOS/dokilabs/Services/CreditAPI.swift       새 파일
IOS/dokilabs/Views/PaymentHistoryView.swift 새 파일
IOS/dokilabs/Views/SettingsView.swift       메뉴 연결
```

### 3. 결제 약관 동의

iOS에 `TermsConsentView`와 `ConsentAPI`는 이미 있지만, 웹의 결제 화면처럼
결제 직전 필수 동의 항목을 별도로 묶은 UI는 확인되지 않는다.

필수 항목:

- 결제 서비스 이용약관
- 개인정보 수집·이용 동의
- 개인정보 제3자 제공 동의

동의하지 않으면 결제창을 호출하지 않아야 한다. 약관 본문은 기존 `TermsAPI`/
`TermsConsentView`를 재사용하고, 결제 화면에 한 줄 동의 행과 상세 시트를 붙인다.

### 4. 유효기간

유상 크레딧은 현재 정책상 `유효기간 없음`으로 표시한다. 보너스 크레딧에
`expires_at`이 내려오면 해당 날짜를 표시한다. 서버 설정
`credit_bonus_expire_days`가 0이면 계속 `없음`이다.

## iOS에 반영할 필요가 없는 웹 전용 변경

- React `RechargeSheet`의 결제 동의 시트/CSS
- 웹 `PaymentHistoryPage` 레이아웃
- 웹 `ProfilePage`의 3단계 이후 직접 통화 진입 보강
- 웹 PortOne 브라우저 SDK와 redirect 페이지

통화 단계 판정과 외부 환불 회수는 서버 데이터가 원본이므로, iOS는 기존
`CharacterProfileAPI`/통화 진입 코드가 최신 `stage`와 잔액을 다시 읽는지만 확인하면 된다.

## 구현 순서

1. iOS 결제 정책 결정(StoreKit인지 웹 결제인지)
2. `CreditAPI`와 결제 내역 화면 추가
3. 약관 동의 UI 추가
4. 결제 시작/완료/잔액 갱신 연결
5. 시뮬레이터에서 결제창을 제외한 API·내역·약관 흐름 검증
6. 실제 결제는 테스트 채널에서 검증 후 운영 채널 전환

