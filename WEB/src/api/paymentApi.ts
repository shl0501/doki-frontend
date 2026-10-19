import { apiFetch } from './client'
import type { CurrencyCode } from '../domain/money'

export type PurchasableKind = 'credit' | 'subscription'

export interface PaymentCustomer {
  id?: string | null
  name?: string | null
  email?: string | null
  phone_number?: string | null
}

/**
 * 결제수단. 서버가 접속 국가로 정한다(KR → card, 해외 → paypal).
 * 웹은 국가를 직접 판정하지 않고 이 값을 따른다.
 */
export type PaymentMethod = 'card' | 'paypal'

/** 서버가 가격표를 검증하고 채번한 결제 주문. 브라우저가 금액을 정본으로 만들지 않는다. */
export interface PaymentOrder extends OverseasPaymentOrderFields {
  store_id: string
  /** 국내는 KG이니시스 카드 채널, 해외는 PayPal 채널 키. */
  channel_key: string
  payment_id: string
  order_name: string
  /** 화면 표시용 금액(원화 1000, 달러 0.99). */
  total_amount: number
  currency: CurrencyCode
  redirect_url: string
  customer_email?: string | null
  customer_name?: string | null
}

/**
 * ─── 해외(PayPal) prepare 응답 추가 필드 ───────────────────────────────
 * 서버 PR 이 필드명을 확정하면 **이 블록과 아래 resolve 함수만** 맞추면 된다.
 * 옛 서버는 이 필드를 보내지 않으며, 그때는 카드 결제로 동작한다.
 */
export interface OverseasPaymentOrderFields {
  /** 'paypal' 이면 PayPal 버튼(loadPaymentUI)을 그린다. 없으면 card. */
  payment_method?: PaymentMethod | null
  /** 포트원 loadPaymentUI 의 uiType. 없으면 'PAYPAL_SPB'. */
  ui_type?: string | null
  /** 카드 결제창(requestPayment)의 payMethod. 지금은 참고용. */
  pay_method?: string | null
  /**
   * 포트원에 넘길 금액(통화 최소 단위 정수, USD 0.99 → 99).
   * 없으면 total_amount 를 최소 단위로 환산한다.
   */
  portone_total_amount?: number | null
  /** 서버가 정한 국가(ISO 3166-1 alpha-2). 포트원 country 로 넘긴다. */
  country?: string | null
  /**
   * 결제창을 여는 쪽. 'paypal' 이면 포트원을 거치지 않고 PayPal JS SDK 버튼을 그린다
   * (`paypal_client_id` 로 SDK 를 불러 `paypal_order_id` 를 createOrder 로 돌려준다).
   * 승인되면 서버 complete 가 capture 한다. 없으면 'portone'.
   */
  provider?: 'portone' | 'paypal' | null
  paypal_order_id?: string | null
  paypal_client_id?: string | null
}

/** 주문의 결제수단. prepare 응답 → 가격표 응답 → card 순으로 정한다. */
export function resolveOrderPaymentMethod(order: PaymentOrder | null, fallback: PaymentMethod): PaymentMethod {
  return order?.payment_method === 'paypal' || order?.payment_method === 'card' ? order.payment_method : fallback
}

/** 가격표 응답 전체. 새 필드가 없으면 card·결제 가능으로 본다. */
export interface CreditPackageCatalog {
  packages: CreditPackageOffer[]
  paymentMethod: PaymentMethod
  paymentAvailable: boolean
  /** 서버가 판정한 접속 국가("KR", "US" …). 화면 판단은 paymentMethod 로 한다. */
  country: string | null
  /** 해외 접속자 무료. true 면 충전·가격·결제 진입점을 감춘다. 옛 서버는 보내지 않는다(false). */
  freeAccess: boolean
}

interface CreditPackagesResponse {
  packages?: CreditPackageOffer[]
  payment_method?: string | null
  payment_available?: boolean | null
  country?: string | null
  free_access?: boolean | null
}

export interface PaymentCompletion {
  payment_id: string
  status: 'paid' | 'pending' | 'failed' | 'cancelled' | 'refunded'
  order_name: string
  amount: number
  currency: CurrencyCode
  credit_balance?: number | null
  message?: string | null
}

export interface PaymentHistoryItem {
  id: number
  transaction_type: string | null
  change_amount: number | null
  paid_amount: number | null
  free_amount: number | null
  created_at: string
  expires_at: string | null
  /** 무엇을 샀는지/어디에 썼는지("상품 구매: …", "사진 해금: …"). 옛 서버는 보내지 않는다. */
  description?: string | null
  /** 이 거래 직후의 잔여 크레딧. 잔액 기록 이전의 옛 내역은 null. */
  balance_after?: number | null
}

export interface CreditPackageOffer {
  id: number
  credits: number
  price: number | null
  currency: CurrencyCode
}

interface LocalPaymentResponse {
  order_id: string | null
  status: string | null
  amount: number | null
  currency: CurrencyCode | null
  goods_name: string | null
  result_msg: string | null
  granted_credit: number | null
}

function paymentStatus(value: string | null): PaymentCompletion['status'] {
  switch ((value ?? '').toLowerCase()) {
    case 'paid':
    case 'completed':
      return 'paid'
    case 'cancelled':
    case 'canceled':
      return 'cancelled'
    case 'refunded':
      return 'refunded'
    case 'failed':
      return 'failed'
    default:
      return 'pending'
  }
}

function completionOf(response: LocalPaymentResponse, fallbackId: string): PaymentCompletion {
  return {
    payment_id: response.order_id ?? fallbackId,
    status: paymentStatus(response.status),
    order_name: response.goods_name ?? '크레딧 충전',
    amount: response.amount ?? 0,
    currency: response.currency ?? 'KRW',
    message: response.result_msg,
  }
}

export interface SubscriptionSetup {
  issue_id: string
  plan_id: string
  plan_name: string
  display_amount: number
  customer?: PaymentCustomer | null
}

export interface SubscriptionSummary {
  plan_id: string
  plan_name: string
  status: 'active' | 'cancel_pending' | 'cancelled' | 'past_due'
  next_payment_at?: string | null
  amount: number
}

export const paymentApi = {
  /** 로컬 backend2가 공개하는 가격표. 화면의 원격 설정값보다 이 응답을 우선한다. */
  packages: async (signal?: AbortSignal): Promise<CreditPackageOffer[]> =>
    (await paymentApi.catalog(signal)).packages,

  /** 가격표와 함께 이 접속자의 결제수단·결제 가능 여부를 받는다. */
  catalog: async (signal?: AbortSignal, devPayPalKr = false): Promise<CreditPackageCatalog> => {
    const response = await apiFetch<CreditPackagesResponse>('/api/v1/credits/packages', {
      auth: 'none',
      cache: 'no-store',
      signal,
      headers: devPayPalKr ? { 'X-Dev-Payment-Method': 'paypal' } : undefined,
    })
    return {
      packages: response.packages ?? [],
      paymentMethod: response.payment_method === 'paypal' ? 'paypal' : 'card',
      paymentAvailable: response.payment_available !== false,
      country: response.country ?? null,
      freeAccess: response.free_access === true,
    }
  },

  /** 패키지 ID만 보낸다. 금액·주문명·PortOne 공개 설정은 서버가 만든다. */
  createOrder: (creditPackageId: number, idempotencyKey: string, signal?: AbortSignal, devPayPalKr = false) =>
    apiFetch<PaymentOrder>('/api/v1/payments/prepare', {
      method: 'POST',
      body: { credit_package_id: creditPackageId },
      auth: 'required',
      headers: {
        'Idempotency-Key': idempotencyKey,
        ...(devPayPalKr ? { 'X-Dev-Payment-Method': 'paypal' } : {}),
      },
      signal,
    }),

  /** 서버가 포트원 단건 조회로 상태·금액을 검증하고 멱등하게 크레딧을 지급한다. */
  complete: async (orderId: string, signal?: AbortSignal) => {
    const response = await apiFetch<LocalPaymentResponse>(`/api/v1/payments/${encodeURIComponent(orderId)}/complete`, {
      method: 'POST',
      auth: 'required',
      timeoutMs: 30_000,
      signal,
    })
    return completionOf(response, orderId)
  },

  history: async (signal?: AbortSignal): Promise<PaymentHistoryItem[]> => {
    const response = await apiFetch<{ items: PaymentHistoryItem[] }>('/api/v1/members/me/payments', {
      auth: 'required',
      cache: 'no-store',
      signal,
    })
    return response.items ?? []
  },

  requestRefund: async (orderId: string, reason = '고객 요청') => {
    const response = await apiFetch<LocalPaymentResponse>(`/api/v1/payments/${encodeURIComponent(orderId)}/cancel`, {
      method: 'POST',
      body: { reason },
      auth: 'required',
      timeoutMs: 30_000,
    })
    return completionOf(response, orderId)
  },

  createSubscriptionSetup: (planId: string) =>
    apiFetch<SubscriptionSetup>('/api/v1/subscriptions/billing-key-orders', {
      method: 'POST',
      body: { plan_id: planId },
      auth: 'required',
    }),

  activateSubscription: (issueId: string, billingKey: string) =>
    apiFetch<SubscriptionSummary>('/api/v1/subscriptions', {
      method: 'POST',
      body: { issue_id: issueId, billing_key: billingKey },
      auth: 'required',
      timeoutMs: 30_000,
    }),

  subscription: (signal?: AbortSignal) =>
    apiFetch<SubscriptionSummary | null>('/api/v1/subscriptions/me', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),

  cancelSubscription: () =>
    apiFetch<SubscriptionSummary>('/api/v1/subscriptions/me/cancel', {
      method: 'POST',
      auth: 'required',
    }),
}
