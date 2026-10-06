import { apiFetch } from './client'
import type { CurrencyCode } from '../domain/money'

export type PurchasableKind = 'credit' | 'subscription'

export interface PaymentCustomer {
  id?: string | null
  name?: string | null
  email?: string | null
  phone_number?: string | null
}

/** 서버가 가격표를 검증하고 채번한 결제 주문. 브라우저가 금액을 정본으로 만들지 않는다. */
export interface PaymentOrder {
  store_id: string
  channel_key: string
  payment_id: string
  order_name: string
  total_amount: number
  currency: CurrencyCode
  redirect_url: string
  customer_email?: string | null
  customer_name?: string | null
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
  packages: async (signal?: AbortSignal): Promise<CreditPackageOffer[]> => {
    const response = await apiFetch<{ packages: CreditPackageOffer[] }>('/api/v1/credits/packages', {
      auth: 'none',
      cache: 'no-store',
      signal,
    })
    return response.packages ?? []
  },

  /** 패키지 ID만 보낸다. 금액·주문명·PortOne 공개 설정은 서버가 만든다. */
  createOrder: (creditPackageId: number, idempotencyKey: string, signal?: AbortSignal) =>
    apiFetch<PaymentOrder>('/api/v1/payments/prepare', {
      method: 'POST',
      body: { credit_package_id: creditPackageId },
      auth: 'required',
      headers: { 'Idempotency-Key': idempotencyKey },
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
