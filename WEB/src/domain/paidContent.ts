/** 유료 콘텐츠 한 편을 사는 데 필요한 값. 서버가 상품을 안 줬으면 살 수 없다. */
export interface PaidOffer {
  productId: number
  priceVersion: number
  price: number
}

interface PaidFields {
  is_paid?: boolean
  locked?: boolean
  product_id?: number | null
  price_version?: number | null
  unlock_cost?: number | null
}

/** 아직 안 산 유료 콘텐츠인가. 상품 정보가 모자라도 잠긴 것은 잠긴 것이다. */
export function isPaidLocked(item: PaidFields): boolean {
  return Boolean(item.is_paid && item.locked)
}

/** 잠긴 유료 콘텐츠의 상품. 이미 샀거나 무료면 null, 상품 정보가 모자라도 null. */
export function paidOfferOf(item: PaidFields): PaidOffer | null {
  if (!item.is_paid || !item.locked) return null
  const { product_id: productId, price_version: priceVersion, unlock_cost: price } = item
  if (!productId || !priceVersion || !price || price <= 0) return null
  return { productId, priceVersion, price }
}

/** 구매 실패를 화면이 할 일로 바꾼다. */
export type PurchaseFailure =
  | { kind: 'insufficient'; required: number | null; available: number | null }
  | { kind: 'login' }
  | { kind: 'verify' }
  | { kind: 'minor' }
  | { kind: 'priceChanged' }
  | { kind: 'other'; message: string | null }

/** `ApiError` 모양(status·code·payload). 클래스를 직접 들이면 도메인 테스트가 네트워크 계층까지 끌고 온다. */
interface ApiErrorLike {
  status: number
  code: string | null
  payload: Record<string, unknown>
  message: string
}

function isApiError(error: unknown): error is ApiErrorLike {
  return error instanceof Error && typeof (error as Partial<ApiErrorLike>).status === 'number'
}

export function purchaseFailureOf(error: unknown): PurchaseFailure {
  if (!isApiError(error)) return { kind: 'other', message: error instanceof Error ? error.message : null }
  switch (error.code) {
    case 'INSUFFICIENT_CREDIT': {
      const detail = error.payload as { required?: number; available?: number }
      return { kind: 'insufficient', required: detail.required ?? null, available: detail.available ?? null }
    }
    case 'IDENTITY_VERIFICATION_REQUIRED':
    // 해외 접속: 성인 잠금 안내(18세 이상 확인·지역 차단)로 보낸다 — useAdultLock 이 갈라 준다.
    case 'ADULT_SELF_DECLARATION_REQUIRED':
    case 'REGION_RESTRICTED':
      return { kind: 'verify' }
    case 'ADULT_REQUIRED':
      return { kind: 'minor' }
    case 'PRICE_CHANGED':
      return { kind: 'priceChanged' }
  }
  if (error.status === 401) return { kind: 'login' }
  if (error.status === 409) return { kind: 'priceChanged' }
  return { kind: 'other', message: error.message }
}

/** 한 번 누른 구매를 다시 눌러도 한 번만 사게 하는 키. 시트를 열 때마다 새로 만든다. */
export function newPurchaseKey(): string {
  return `shorts-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`
}
