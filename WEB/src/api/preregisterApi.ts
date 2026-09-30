import { apiFetch } from './client'
import type { CreditPackageOffer } from './paymentApi'
import { OFFER_CODE } from '../domain/preregisterOffer'

interface PreregistrationResponse {
  id: number
  already_registered: boolean
  /** 약속하는 보너스 수량. 0 이면 보너스가 없다. */
  bonus_credits: number
  /** 휴대폰 번호로 신청해서, 나중에 그 번호로 본인인증하면 보너스를 받을 수 있는가. */
  bonus_eligible: boolean
}

/** 앱 출시 알림 사전신청과 그 창의 특가 상품. */
export const preregisterApi = {
  /**
   * 연락처를 남긴다. 로그인하지 않아도 되고, 로그인했다면 회원과 이어 둔다.
   * 같은 연락처를 다시 적어도 서버는 한 줄만 남긴다.
   */
  submit: (
    input: { contact: string; marketingAgreed: boolean; locale: string },
    signal?: AbortSignal,
  ) =>
    apiFetch<PreregistrationResponse>('/api/v1/preregistrations', {
      method: 'POST',
      body: {
        contact: input.contact,
        privacy_agreed: true,
        marketing_agreed: input.marketingAgreed,
        source: 'web_banner',
        locale: input.locale,
      },
      auth: 'optional',
      signal,
    }),

  /** 특가 창 전용 상품. 창이 닫혀 있으면 빈 목록이다. */
  offers: async (signal?: AbortSignal): Promise<CreditPackageOffer[]> => {
    const response = await apiFetch<{ packages: CreditPackageOffer[] }>(
      `/api/v1/credits/offers/${OFFER_CODE}`,
      { auth: 'none', cache: 'no-store', signal },
    )
    return (response.packages ?? []).filter((offer) => (offer.price ?? 0) > 0 && offer.credits > 0)
  },
}
