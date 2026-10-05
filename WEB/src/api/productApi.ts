import { apiFetch } from './client'
import type { ProductPurchaseResponse } from './types'

export const productApi = {
  /**
   * POST /api/v1/products/{id}/purchase — 크레딧으로 상품(유료 숏츠 한 편)을 산다.
   *
   * 본 가격·가격 버전을 같이 보낸다. 그 사이 서버 가격이 바뀌었으면 409 로 막혀 모르는 값에
   * 결제되지 않는다. 같은 키로 다시 보내면 한 번만 산다(두 번 눌러도 이중 차감 없음).
   */
  purchase: (
    productId: number,
    expectedCreditPrice: number,
    expectedPriceVersion: number,
    idempotencyKey: string,
  ) =>
    apiFetch<ProductPurchaseResponse>(`/api/v1/products/${productId}/purchase`, {
      method: 'POST',
      body: { expected_credit_price: expectedCreditPrice, expected_price_version: expectedPriceVersion },
      auth: 'required',
      headers: { 'Idempotency-Key': idempotencyKey },
    }),
}
