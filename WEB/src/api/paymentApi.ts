import { apiFetch } from './client'

export type PurchasableKind = 'credit' | 'subscription'

export interface PaymentCustomer {
  id?: string | null
  name?: string | null
  email?: string | null
  phone_number?: string | null
}

/** 서버가 가격표를 검증하고 채번한 결제 주문. 브라우저가 금액을 정본으로 만들지 않는다. */
export interface PaymentOrder {
  order_id: string
  payment_id: string
  order_name: string
  total_amount: number
  currency: 'KRW'
  customer?: PaymentCustomer | null
}

export interface PaymentCompletion {
  payment_id: string
  status: 'paid' | 'pending' | 'failed' | 'cancelled' | 'refunded'
  order_name: string
  amount: number
  credit_balance?: number | null
  message?: string | null
}

export interface PaymentHistoryItem {
  payment_id: string
  order_name: string
  amount: number
  status: PaymentCompletion['status']
  paid_at?: string | null
  created_at: string
  refundable?: boolean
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
  /** 상품 ID만 보낸다. 금액·주문명·paymentId는 서버 가격표에서 만든다. */
  createOrder: (productId: string, signal?: AbortSignal) =>
    apiFetch<PaymentOrder>('/api/v1/payments/orders', {
      method: 'POST',
      body: { product_id: productId, product_type: 'credit' satisfies PurchasableKind },
      auth: 'required',
      signal,
    }),

  /** 서버가 포트원 단건 조회로 상태·금액을 검증하고 멱등하게 크레딧을 지급한다. */
  complete: (paymentId: string, signal?: AbortSignal) =>
    apiFetch<PaymentCompletion>(`/api/v1/payments/${encodeURIComponent(paymentId)}/complete`, {
      method: 'POST',
      auth: 'required',
      timeoutMs: 30_000,
      signal,
    }),

  history: (signal?: AbortSignal) =>
    apiFetch<PaymentHistoryItem[]>('/api/v1/payments', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),

  requestRefund: (paymentId: string) =>
    apiFetch<PaymentHistoryItem>(`/api/v1/payments/${encodeURIComponent(paymentId)}/refunds`, {
      method: 'POST',
      auth: 'required',
      timeoutMs: 30_000,
    }),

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
