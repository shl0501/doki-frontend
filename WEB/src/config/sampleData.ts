/**
 * iOS `Models/Models.swift` 의 `SampleData` 를 그대로 옮긴 목업.
 *
 * 이 값들은 아직 서버가 주지 않는 것들이다(플랜·크레딧 패키지·설정 메뉴).
 * 문구를 임의로 바꾸면 iOS 와 화면이 갈라지므로 **글자 그대로** 유지한다.
 * 서버 API 가 생기면 이 파일 대신 그 응답을 쓰면 되고 화면은 손대지 않는다.
 */

import { PAYMENTS_ENABLED } from './constants.ts'
import type { CurrencyCode } from '../domain/money'
import type { Translate } from '../i18n/locale'

/** 플랜 혜택 한 줄 — 번역 키와 그 자리표시자 값. */
export interface PlanFeature {
  key: string
  params?: Record<string, string | number>
}

/** name·periodLabel·tagline·badge 는 번역 키다(화면이 t() 로 그린다). */
export interface SubscriptionPlan {
  id: string
  name: string
  priceLabel: string
  priceWon: number
  currency: CurrencyCode
  periodLabel: string | null
  tagline: string
  dailyCredits: number
  badge: string | null
  highlight: boolean
  /** iOS Color(hue:) 값. 웹은 이 값으로 hsl 액센트를 만든다. */
  hue: number
  features: PlanFeature[]
}

export interface CreditPackage {
  id: number
  productId: string
  credits: number
  price: string
  priceWon: number
  currency: CurrencyCode
  badge: string | null
}

export interface SettingsMenuItem {
  id: number
  title: string
  subtitle: string | null
  /** Material Symbols 이름 (DESIGN.md §3 매핑) */
  icon: string
  destructive: boolean
}

export interface SettingsDetailItem {
  id: number
  title: string
  subtitle: string | null
  icon: string | null
}

export interface SettingsDetailSection {
  id: string
  title: string
  items: SettingsDetailItem[]
}

/* ---------------------------------------------------------------------------
 * 가격·크레딧 수치는 서버 app_config(price.*)가 원본이다. 상수로 박아 두지 않는다
 * (iOS Models.swift `subscriptionPlans`/`creditPackages` 는 PricingConfig/RemoteConfig 를 읽는다).
 * 순수 함수라 원격 설정 값 맵을 인자로 받는다 — 화면은 `useRemoteConfigStore(s => s.values)` 로 넘긴다.
 * ------------------------------------------------------------------------- */

type ConfigValues = Record<string, string>

function intOf(values: ConfigValues, key: string, fallback = 0): number {
  const raw = values[key]
  if (raw === undefined) return fallback
  const value = Number.parseInt(raw, 10)
  return Number.isFinite(value) ? value : fallback
}

/** `price.*` — 값이 없으면 0(가격을 앱에 박지 않는다는 원칙). */
function priceOf(values: ConfigValues, key: string): number {
  return intOf(values, `price.${key}`)
}

function wonLabel(values: ConfigValues, key: string): string {
  return `₩${priceOf(values, key).toLocaleString('ko-KR')}`
}

/** SampleData.subscriptionPlans */
export function buildSubscriptionPlans(values: ConfigValues): SubscriptionPlan[] {
  const freeDaily = priceOf(values, 'plan_free_daily_credits')
  const previewMinutes = intOf(values, 'plan.call_preview_minutes', 1)
  const freeChatDaily = intOf(values, 'plan.free_chat_daily_messages', 30)
  const freeCharacters = intOf(values, 'plan.free_character_count', 3)
  const lightMinutes = intOf(values, 'plan.light_call_minutes_daily', 10)
  const lightBonus = intOf(values, 'plan.light_signup_bonus')
  const premiumBonus = intOf(values, 'plan.premium_monthly_bonus')
  const lightDaily = priceOf(values, 'plan_light_daily_credits')
  const premiumDaily = priceOf(values, 'plan_premium_daily_credits')
  return [
    {
      id: 'free',
      name: 'common.free',
      priceLabel: '0원',
      priceWon: 0,
      currency: 'KRW',
      periodLabel: null,
      tagline: 'plans.tagline.free',
      dailyCredits: freeDaily,
      badge: null,
      highlight: false,
      hue: 0.0,
      features: [
        { key: 'plans.feature.dailyCredits', params: { n: freeDaily } },
        { key: 'plans.feature.callPreview', params: { n: previewMinutes } },
        { key: 'plans.feature.chatDaily', params: { n: freeChatDaily } },
        { key: 'plans.feature.characters', params: { n: freeCharacters } },
      ],
    },
    {
      id: 'light',
      name: 'plans.plan.light',
      priceLabel: wonLabel(values, 'plan_light_monthly'),
      priceWon: priceOf(values, 'plan_light_monthly'),
      currency: 'KRW',
      periodLabel: 'plans.perMonth',
      tagline: 'plans.tagline.light',
      dailyCredits: lightDaily,
      badge: 'common.popular',
      highlight: false,
      hue: 0.55,
      features: [
        { key: 'plans.feature.dailyCredits', params: { n: lightDaily } },
        { key: 'plans.feature.signupBonus', params: { n: lightBonus.toLocaleString('ko-KR') } },
        { key: 'plans.feature.callDaily', params: { n: lightMinutes } },
        { key: 'plans.feature.unlimitedChat' },
        { key: 'plans.feature.allCharactersHd' },
        { key: 'plans.feature.noAds' },
      ],
    },
    {
      id: 'premium',
      name: 'plans.plan.premium',
      priceLabel: wonLabel(values, 'plan_premium_monthly'),
      priceWon: priceOf(values, 'plan_premium_monthly'),
      currency: 'KRW',
      periodLabel: 'plans.perMonth',
      tagline: 'plans.tagline.premium',
      dailyCredits: premiumDaily,
      badge: 'plans.badge.recommended',
      highlight: true,
      hue: 0.78,
      features: [
        { key: 'plans.feature.dailyCredits', params: { n: premiumDaily } },
        { key: 'plans.feature.monthlyBonus', params: { n: premiumBonus.toLocaleString('ko-KR') } },
        { key: 'plans.feature.unlimitedCalls' },
        { key: 'plans.feature.unlimitedChat' },
        { key: 'plans.feature.exclusiveCharacters' },
        { key: 'plans.feature.hdVoice' },
        { key: 'plans.feature.noAds' },
      ],
    },
  ]
}

/** SampleData.creditPackages — credit_package_{1..4}_credits / _won */
export function buildCreditPackages(values: ConfigValues): CreditPackage[] {
  return [1, 2, 3, 4].map((index) => {
    const priceWon = priceOf(values, `credit_package_${index}_won`)
    return {
      id: index - 1,
      productId: `credit_package_${index}`,
      credits: priceOf(values, `credit_package_${index}_credits`),
      price: `${priceWon.toLocaleString('ko-KR')}원`,
      priceWon,
      currency: 'KRW',
      badge: index === 2 ? 'common.popular' : index === 4 ? 'recharge.badge.best' : null,
    }
  })
}

/**
 * 서버 구독 이름(`plan_name`)은 서버 문자열이라 번역하지 않는다. 다만 위 플랜과 같은 한국어 이름("라이트"·"프리미엄")이면
 * 그 플랜의 키로 그린다(다른 언어 화면에서 플랜 카드와 같은 이름이 보이게). 모르는 이름은 그대로 둔다.
 */
const SERVER_PLAN_NAME_KEYS: Record<string, string> = {
  라이트: 'plans.plan.light',
  프리미엄: 'plans.plan.premium',
}

export function serverPlanName(t: Translate, name: string): string {
  return Object.hasOwn(SERVER_PLAN_NAME_KEYS, name) ? t(SERVER_PLAN_NAME_KEYS[name]) : name
}

/** 플랜·크레딧 패키지가 `t(plan.name)` 처럼 변수로 넘기는 키 — 커버리지 테스트가 펼친다. */
export const PLAN_KEYS: readonly string[] = [
  ...buildSubscriptionPlans({}).flatMap((plan) => [plan.name, plan.periodLabel, plan.tagline, plan.badge, ...plan.features.map((feature) => feature.key)]),
  ...buildCreditPackages({}).map((pack) => pack.badge),
].filter((key): key is string => key !== null)

/**
 * SampleData.settingsMenuItems — 순서·id 까지 iOS 그대로.
 * 아이콘은 SF Symbols → Material Symbols 로만 갈아 끼웠다(DESIGN.md §3).
 * bolt.fill→bolt / creditcard→credit_card / questionmark.circle→help
 *
 * 결제 기능을 긴급 중단하면 결제 내역 진입점도 감춘다. 무료 크레딧은 아직 별도 기능이 없어
 * 노출하지 않는다.
 */
export const settingsMenuItems: SettingsMenuItem[] = [
  ...(PAYMENTS_ENABLED
    ? [
        { id: 0, title: 'payment.history', subtitle: 'settings.paymentHistorySubtitle', icon: 'credit_card', destructive: false },
      ]
    : []),
  { id: 3, title: 'settings.contact', subtitle: 'settings.contactSubtitle', icon: 'help', destructive: false },
]

/** SampleData.settingsDetailSections */
export const settingsDetailSections: SettingsDetailSection[] = [
  {
    id: 'account',
    title: 'settings.section.account',
    items: [
      { id: 0, title: 'settings.notifications', subtitle: 'settings.notificationsSubtitle', icon: 'notifications' },
      { id: 1, title: 'settings.account', subtitle: 'settings.accountSubtitle', icon: 'person' },
      { id: 9, title: 'identity.title', subtitle: 'settings.identitySubtitle', icon: 'verified_user' },
      { id: 2, title: 'settings.privacy', subtitle: 'settings.privacySubtitle', icon: 'settings' },
      { id: 3, title: 'settings.blocked', subtitle: 'settings.blockedSubtitle', icon: 'close' },
    ],
  },
  {
    id: 'support',
    title: 'settings.section.support',
    items: [
      { id: 4, title: 'settings.notices', subtitle: 'settings.noticesSubtitle', icon: 'star' },
      { id: 5, title: 'settings.support', subtitle: 'settings.supportSubtitle', icon: 'chat_bubble' },
    ],
  },
  {
    id: 'appInfo',
    title: 'settings.appInfo',
    items: [
      { id: 7, title: 'settings.appInfo', subtitle: null, icon: null },
      { id: 8, title: 'settings.terms', subtitle: null, icon: null },
    ],
  },
]

/** 설정 메뉴(MY·설정 상세)가 `t(item.title)` 로 넘기는 키 — 커버리지 테스트가 펼친다. */
export const SETTINGS_KEYS: readonly string[] = [
  ...settingsMenuItems.flatMap((item) => [item.title, item.subtitle]),
  ...settingsDetailSections.flatMap((section) => [section.title, ...section.items.flatMap((item) => [item.title, item.subtitle])]),
].filter((key): key is string => key !== null)

/** SampleData.initialRecents */
export const initialRecents = ['Vivian', 'Iris', 'Noir']
