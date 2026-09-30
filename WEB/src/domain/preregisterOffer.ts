/**
 * 앱 사전신청과 그 뒤에 한 번 열리는 특가 창의 상태.
 *
 * 창에는 "닫으면 다시 볼 수 없다"고 적는다. 그 말이 사실이 되도록, 특가를 **보여 준 순간**
 * 기록한다 — 닫기 버튼을 누를 때 적으면 새로고침이나 탭 닫기로 빠져나간 사람에게는
 * 다시 열린다.
 *
 * 상품을 고른 사람만 예외다. 로그인·본인인증을 다녀오는 동안 고른 상품을 들고 있어야
 * 결제를 끝낼 수 있다. 그 약속에는 기한을 둔다.
 *
 * 순수 TS + localStorage. 저장소를 막은 브라우저에서는 메모리로 떨어진다 — 그 탭을
 * 닫으면 잊는다.
 */

export const OFFER_CODE = 'preregister'

/** 고른 상품으로 결제를 끝낼 수 있는 시간. 본인인증을 다녀올 여유를 둔다. */
export const CLAIM_TTL_MS = 24 * 60 * 60 * 1000

const KEY = 'dokilabs.preregister'

export interface PreregisterState {
  /** 사전신청을 마친 시각(ms). 없으면 아직 신청 전이다. */
  registeredAt: number | null
  /** 특가를 화면에 띄운 시각(ms). 값이 있으면 다시 띄우지 않는다. */
  offerShownAt: number | null
  /** 특가 창에서 고른 상품. 결제를 끝내거나 기한이 지나면 사라진다. */
  claim: { packageId: number; claimedAt: number } | null
}

const EMPTY: PreregisterState = {
  registeredAt: null,
  offerShownAt: null,
  claim: null,
}

const memory = new Map<string, string>()

function readRaw(): string | null {
  try {
    return window.localStorage.getItem(KEY)
  } catch {
    return memory.get(KEY) ?? null
  }
}

function writeRaw(value: string): void {
  try {
    window.localStorage.setItem(KEY, value)
  } catch {
    memory.set(KEY, value)
  }
}

function timestamp(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : null
}

export function parseState(raw: string | null): PreregisterState {
  if (!raw) return { ...EMPTY }
  try {
    const parsed = JSON.parse(raw) as Record<string, unknown> | null
    if (!parsed || typeof parsed !== 'object') return { ...EMPTY }
    const claim = parsed.claim as Record<string, unknown> | null | undefined
    const packageId = claim && typeof claim.packageId === 'number' ? claim.packageId : null
    const claimedAt = claim ? timestamp(claim.claimedAt) : null
    return {
      registeredAt: timestamp(parsed.registeredAt),
      offerShownAt: timestamp(parsed.offerShownAt),
      claim:
        packageId !== null && Number.isInteger(packageId) && packageId > 0 && claimedAt !== null
          ? { packageId, claimedAt }
          : null,
    }
  } catch {
    return { ...EMPTY }
  }
}

/** 창을 열었을 때 무엇을 보여 줄지. */
export type PreregisterView = 'form' | 'offer' | 'registered' | 'checkout'

export function viewFor(state: PreregisterState, now: number): PreregisterView {
  if (activeClaim(state, now) !== null) return 'checkout'
  if (state.registeredAt === null) return 'form'
  return state.offerShownAt === null ? 'offer' : 'registered'
}

/** 아직 유효한 선택. 기한이 지났으면 null. */
export function activeClaim(state: PreregisterState, now: number): number | null {
  if (!state.claim) return null
  return now - state.claim.claimedAt < CLAIM_TTL_MS ? state.claim.packageId : null
}

/** 정가(크레딧당 값)에 비해 몇 % 싼가. 싸지 않으면 0 — 할인이라고 적지 않는다. */
export function discountPercent(
  offer: { credits: number; price: number },
  regular: { credits: number; price: number } | null,
): number {
  if (!regular || regular.credits <= 0 || regular.price <= 0) return 0
  if (offer.credits <= 0 || offer.price <= 0) return 0
  const regularUnit = regular.price / regular.credits
  const offerUnit = offer.price / offer.credits
  const percent = Math.floor((1 - offerUnit / regularUnit) * 100)
  return percent > 0 ? percent : 0
}

export const preregisterOffer = {
  read(): PreregisterState {
    return parseState(readRaw())
  },
  markRegistered(now: number = Date.now()): void {
    const state = parseState(readRaw())
    writeRaw(JSON.stringify({ ...state, registeredAt: state.registeredAt ?? now }))
  },
  markOfferShown(now: number = Date.now()): void {
    const state = parseState(readRaw())
    writeRaw(JSON.stringify({ ...state, offerShownAt: state.offerShownAt ?? now }))
  },
  claim(packageId: number, now: number = Date.now()): void {
    const state = parseState(readRaw())
    writeRaw(
      JSON.stringify({
        ...state,
        offerShownAt: state.offerShownAt ?? now,
        claim: { packageId, claimedAt: now },
      }),
    )
  },
  /** 결제를 끝냈거나 그만두기로 했을 때. 특가는 다시 열리지 않는다. */
  clearClaim(): void {
    const state = parseState(readRaw())
    if (!state.claim) return
    writeRaw(JSON.stringify({ ...state, claim: null }))
  },
  activeClaim(now: number = Date.now()): number | null {
    return activeClaim(parseState(readRaw()), now)
  },
}
