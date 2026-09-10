import * as PortOne from '@portone/browser-sdk/v2'
import type { PaymentOrder, SubscriptionSetup } from '../api/paymentApi'
import {
  PORTONE_IDENTITY_CHANNEL_KEY,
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

function identityConfig() {
  if (!PORTONE_STORE_ID || !PORTONE_IDENTITY_CHANNEL_KEY) {
    throw new PortOneConfigurationError('identity')
  }
  return { storeId: PORTONE_STORE_ID, channelKey: PORTONE_IDENTITY_CHANNEL_KEY }
}

function portOneCustomer(customer: PaymentOrder['customer'] | SubscriptionSetup['customer']) {
  if (!customer) return undefined
  return {
    customerId: customer.id ?? undefined,
    fullName: customer.name ?? undefined,
    email: customer.email ?? undefined,
    phoneNumber: customer.phone_number ?? undefined,
  }
}

/** undefined는 PG가 현재 페이지를 리디렉션해 Promise 결과가 돌아오지 않는 정상 케이스다. */
export async function requestCreditPayment(order: PaymentOrder): Promise<'completed' | 'redirected'> {
  const response = await PortOne.requestPayment({
    ...paymentConfig(),
    paymentId: order.payment_id,
    orderName: order.order_name,
    totalAmount: order.total_amount,
    currency: 'KRW',
    payMethod: 'CARD',
    customer: portOneCustomer(order.customer),
    redirectUrl: new URL('/payments/return', window.location.origin).toString(),
    customData: { orderId: order.order_id },
  })
  if (!response) return 'redirected'
  if (response.code) throw new PortOneFlowError(response.message ?? '결제가 완료되지 않았습니다.', response.code)
  return 'completed'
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
): Promise<'completed' | 'redirected'> {
  const response = await PortOne.requestIdentityVerification({
    ...identityConfig(),
    identityVerificationId,
    redirectUrl: new URL('/identity-verification/return', window.location.origin).toString(),
  })
  if (!response) return 'redirected'
  if (response.code) {
    throw new PortOneFlowError(response.message ?? '본인인증이 완료되지 않았습니다.', response.code)
  }
  return 'completed'
}
