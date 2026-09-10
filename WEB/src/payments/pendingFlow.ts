import type { PaymentOrder, SubscriptionSetup } from '../api/paymentApi'

const PAYMENT_PREFIX = 'dokilabs.pendingPayment.'
const SUBSCRIPTION_KEY = 'dokilabs.pendingSubscription'
const IDENTITY_RETURN_KEY = 'dokilabs.identityReturnTo'

function write(key: string, value: unknown): void {
  try {
    window.sessionStorage.setItem(key, JSON.stringify(value))
  } catch {
    // Safari private mode 등 저장 실패 시에도 포트원 창 자체는 열 수 있다.
  }
}

function read<T>(key: string): T | null {
  try {
    const raw = window.sessionStorage.getItem(key)
    return raw ? (JSON.parse(raw) as T) : null
  } catch {
    return null
  }
}

export const pendingFlow = {
  savePayment(order: PaymentOrder): void {
    write(`${PAYMENT_PREFIX}${order.payment_id}`, order)
  },
  payment(paymentId: string): PaymentOrder | null {
    return read<PaymentOrder>(`${PAYMENT_PREFIX}${paymentId}`)
  },
  clearPayment(paymentId: string): void {
    try {
      window.sessionStorage.removeItem(`${PAYMENT_PREFIX}${paymentId}`)
    } catch {
      // no-op
    }
  },
  saveSubscription(setup: SubscriptionSetup): void {
    write(SUBSCRIPTION_KEY, setup)
  },
  subscription(): SubscriptionSetup | null {
    return read<SubscriptionSetup>(SUBSCRIPTION_KEY)
  },
  clearSubscription(): void {
    try {
      window.sessionStorage.removeItem(SUBSCRIPTION_KEY)
    } catch {
      // no-op
    }
  },
  saveIdentityReturnTo(path: string): void {
    write(IDENTITY_RETURN_KEY, path)
  },
  identityReturnTo(): string {
    return read<string>(IDENTITY_RETURN_KEY) ?? '/my'
  },
  clearIdentityReturnTo(): void {
    try {
      window.sessionStorage.removeItem(IDENTITY_RETURN_KEY)
    } catch {
      // no-op
    }
  },
}
