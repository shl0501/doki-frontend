import * as PortOne from '@portone/browser-sdk/v2'
import type { PaymentCustomer, PaymentOrder, SubscriptionSetup } from '../api/paymentApi'
import type { IdentityVerificationConfig } from '../api/identityVerificationApi'
import { toMinorUnits } from '../domain/money'
import { renderPayPalDirectButtons } from './paypalDirect'
import {
  PORTONE_PAYMENT_CHANNEL_KEY,
  PORTONE_STORE_ID,
} from '../config/env'

export class PortOneConfigurationError extends Error {
  constructor(kind: 'payment' | 'identity') {
    super(
      kind === 'payment'
        ? '결제 채널 설정이 아직 완료되지 않았습니다.'
        : '본인인증 채널 설정이 아직 완료되지 않았습니다.',
    )
    this.name = 'PortOneConfigurationError'
  }
}

export class PortOneFlowError extends Error {
  readonly code: string | null

  constructor(message: string, code?: string) {
    super(message)
    this.name = 'PortOneFlowError'
    this.code = code ?? null
  }
}

function paymentConfig() {
  if (!PORTONE_STORE_ID || !PORTONE_PAYMENT_CHANNEL_KEY) {
    throw new PortOneConfigurationError('payment')
  }
  return { storeId: PORTONE_STORE_ID, channelKey: PORTONE_PAYMENT_CHANNEL_KEY }
}

function portOneCustomer(customer: PaymentCustomer | SubscriptionSetup['customer']) {
  if (!customer) return undefined
  return {
    customerId: customer.id ?? undefined,
    fullName: customer.name ?? undefined,
    email: customer.email ?? undefined,
    phoneNumber: customer.phone_number ?? undefined,
  }
}

/** 로컬 웹이 운영 도메인으로 튕기지 않도록 서버 URL은 같은 origin일 때만 사용한다. */
function sameOriginRedirect(candidate: string | null | undefined, fallbackPath: string): string {
  const fallback = new URL(fallbackPath, window.location.origin).toString()
  if (!candidate) return fallback
  try {
    const resolved = new URL(candidate, window.location.origin)
    return resolved.origin === window.location.origin ? resolved.toString() : fallback
  } catch {
    return fallback
  }
}

/** undefined는 PG가 현재 페이지를 리디렉션해 Promise 결과가 돌아오지 않는 정상 케이스다. */
export async function requestCreditPayment(
  order: PaymentOrder,
  customer: PaymentCustomer,
): Promise<'completed' | 'redirected'> {
  const response = await PortOne.requestPayment({
    storeId: order.store_id,
    channelKey: order.channel_key,
    paymentId: order.payment_id,
    orderName: order.order_name,
    totalAmount: order.total_amount,
    // PortOne V2 결제 통화 코드는 ISO 4217 값으로 전달한다.
    // KG이니시스 원화 결제는 `KRW`이며 `CURRENCY_KRW`는 유효한 값이 아니다.
    currency: order.currency as PortOne.Entity.Currency,
    payMethod: 'CARD',
    // 포인트 충전 업종은 신용카드 단건 결제만 허용된다(KG이니시스 입점 조건).
    // 카드 결제창 안의 간편결제 버튼을 PC·모바일 모듈 양쪽에서 숨긴다.
    bypass: {
      inicis_v2: {
        acceptmethod: ['noeasypay'],
        P_RESERVED: ['noeasypay=Y'],
      },
    },
    customer: portOneCustomer(customer),
    redirectUrl: sameOriginRedirect(order.redirect_url, '/payments/return'),
    // 콘솔의 테스트/실연동 웹훅 설정과 무관하게 이 거래의 결과는 현재 환경 API로 보낸다.
    // PortOne은 requestPayment의 noticeUrls가 있으면 콘솔의 공통 URL보다 우선 사용한다.
    noticeUrls: [new URL('/api/v1/payments/portone/webhook', window.location.origin).toString()],
  })
  if (!response) return 'redirected'
  if (response.code) throw new PortOneFlowError(response.message ?? '결제가 완료되지 않았습니다.', response.code)
  return 'completed'
}

/** PayPal 버튼이 그려질 자리. 포트원 SDK 가 이 클래스를 가진 요소를 찾는다. */
export const PORTONE_UI_CONTAINER_CLASS = 'portone-ui-container'

export interface PayPalCallbacks {
  /** 구매자가 PayPal 창에서 승인을 마쳤다. 이어서 서버 complete 를 부른다. */
  onSuccess: (paymentId: string) => void
  /** 구매자가 PayPal 창을 닫았거나 결제가 실패했다. */
  onFail: (error: PortOneFlowError) => void
}

/** PortOne 오류 코드·메시지로 구매자 취소를 가려낸다. */
export function isPortOneCancel(error: PortOneFlowError): boolean {
  return /cancel/i.test(`${error.code ?? ''} ${error.message}`)
}

/**
 * 해외 결제: 포트원 V2 를 거쳐 PayPal 스마트 결제 버튼을 `.portone-ui-container` 에 그린다.
 * requestPayment 와 달리 리디렉션 없이 콜백으로 결과가 온다.
 *
 * totalAmount 는 통화 최소 단위 정수다(USD 0.99 → 99, JPY 120 → 120).
 * 서버가 portone_total_amount 를 주면 그 값을, 아니면 표시 금액을 환산한다.
 */
export async function loadPayPalButtons(
  order: PaymentOrder,
  customer: PaymentCustomer,
  callbacks: PayPalCallbacks,
): Promise<void> {
  if (order.provider === 'paypal' && order.paypal_order_id && order.paypal_client_id) {
    // 서버가 PayPal 에 직접 만든 주문이다. 승인되면 complete 가 capture 한다.
    await renderPayPalDirectButtons(
      `.${PORTONE_UI_CONTAINER_CLASS}`,
      { clientId: order.paypal_client_id, orderId: order.paypal_order_id, currency: order.currency },
      {
        onApprove: () => callbacks.onSuccess(order.payment_id),
        onCancel: () => callbacks.onFail(new PortOneFlowError('PayPal payment was cancelled.', 'PAYPAL_CANCEL')),
        onError: (error) => callbacks.onFail(new PortOneFlowError(error.message, 'PAYPAL_ERROR')),
      },
    )
    return
  }
  const totalAmount = order.portone_total_amount ?? toMinorUnits(order.total_amount, order.currency)
  await PortOne.loadPaymentUI(
    {
      uiType: (order.ui_type ?? 'PAYPAL_SPB') as PortOne.Entity.PaymentUIType,
      storeId: order.store_id,
      channelKey: order.channel_key,
      paymentId: order.payment_id,
      orderName: order.order_name,
      totalAmount,
      currency: order.currency as PortOne.Entity.Currency,
      ...(order.country ? { country: order.country as PortOne.Entity.Country } : {}),
      customer: portOneCustomer(customer),
      noticeUrls: [new URL('/api/v1/payments/portone/webhook', window.location.origin).toString()],
    },
    {
      onPaymentSuccess: (response) => {
        if (response.code) {
          callbacks.onFail(new PortOneFlowError(response.message ?? 'PayPal payment failed.', response.code))
          return
        }
        callbacks.onSuccess(response.paymentId || order.payment_id)
      },
      onPaymentFail: (error) => {
        callbacks.onFail(new PortOneFlowError(error.message ?? 'PayPal payment failed.', error.code))
      },
    },
  )
}

export async function requestSubscriptionBillingKey(
  setup: SubscriptionSetup,
): Promise<{ billingKey: string } | 'redirected'> {
  const response = await PortOne.requestIssueBillingKey({
    ...paymentConfig(),
    billingKeyMethod: 'CARD',
    issueId: setup.issue_id,
    issueName: `${setup.plan_name} 멤버십 정기결제`,
    displayAmount: setup.display_amount,
    currency: 'KRW',
    customer: portOneCustomer(setup.customer),
    redirectUrl: new URL('/payments/billing-return', window.location.origin).toString(),
  })
  if (!response) return 'redirected'
  if (response.code) {
    throw new PortOneFlowError(response.message ?? '결제수단 등록이 완료되지 않았습니다.', response.code)
  }
  return { billingKey: response.billingKey }
}

/** KCP 제약(영문·숫자, 40자 이하)에 맞춘 고유 ID. */
export function createIdentityVerificationId(): string {
  return `identity${crypto.randomUUID().replaceAll('-', '')}`
}

export async function requestIdentityVerification(
  identityVerificationId: string,
  config: IdentityVerificationConfig,
): Promise<'completed' | 'redirected'> {
  const response = await PortOne.requestIdentityVerification({
    storeId: config.store_id,
    channelKey: config.channel_key,
    identityVerificationId,
    redirectUrl: new URL('/identity-verification/return', window.location.origin).toString(),
  })
  if (!response) return 'redirected'
  if (response.code) {
    throw new PortOneFlowError(response.message ?? '본인인증이 완료되지 않았습니다.', response.code)
  }
  return 'completed'
}
