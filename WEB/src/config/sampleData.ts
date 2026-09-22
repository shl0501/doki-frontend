/**
 * iOS `Models/Models.swift` 의 `SampleData` 를 그대로 옮긴 목업.
 *
 * 이 값들은 아직 서버가 주지 않는 것들이다(플랜·크레딧 패키지·설정 메뉴).
 * 문구를 임의로 바꾸면 iOS 와 화면이 갈라지므로 **글자 그대로** 유지한다.
 * 서버 API 가 생기면 이 파일 대신 그 응답을 쓰면 되고 화면은 손대지 않는다.
 */

import { PAYMENTS_ENABLED } from './constants'
import type { CurrencyCode } from '../domain/money'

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
  features: string[]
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
      name: '무료',
      priceLabel: '0원',
      priceWon: 0,
      currency: 'KRW',
      periodLabel: null,
      tagline: '가볍게 시작하기',
      dailyCredits: freeDaily,
      badge: null,
      highlight: false,
      hue: 0.0,
      features: [
        `출석 크레딧 매일 ${freeDaily}`,
        `영상통화 미리보기 ${previewMinutes}분`,
        `채팅 하루 ${freeChatDaily}메시지`,
        `기본 캐릭터 ${freeCharacters}명`,
      ],
    },
    {
      id: 'light',
      name: '라이트',
      priceLabel: wonLabel(values, 'plan_light_monthly'),
      priceWon: priceOf(values, 'plan_light_monthly'),
      currency: 'KRW',
      periodLabel: '/월',
      tagline: '매일 즐기는',
      dailyCredits: lightDaily,
      badge: '인기',
      highlight: false,
      hue: 0.55,
      features: [
        `출석 크레딧 매일 ${lightDaily}`,
        `가입 보너스 +${lightBonus.toLocaleString('ko-KR')}`,
        `영상통화 하루 ${lightMinutes}분`,
        '채팅 무제한',
        '전체 캐릭터 · HD 화질',
        '광고 제거',
      ],
    },
    {
      id: 'premium',
      name: '프리미엄',
      priceLabel: wonLabel(values, 'plan_premium_monthly'),
      priceWon: priceOf(values, 'plan_premium_monthly'),
      currency: 'KRW',
      periodLabel: '/월',
      tagline: '제한 없이 전부',
      dailyCredits: premiumDaily,
      badge: '추천',
      highlight: true,
      hue: 0.78,
      features: [
        `출석 크레딧 매일 ${premiumDaily}`,
        `월 보너스 +${premiumBonus.toLocaleString('ko-KR')}`,
        '영상통화 무제한 · 우선연결',
        '채팅 무제한',
        '전체 + 독점 캐릭터',
        'HD 화질 + 보이스',
        '광고 제거',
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
      badge: index === 2 ? '인기' : index === 4 ? '베스트' : null,
    }
  })
}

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
        { id: 0, title: '결제 내역', subtitle: '크레딧 충전 및 사용 내역', icon: 'credit_card', destructive: false },
      ]
    : []),
  { id: 3, title: '고객문의', subtitle: '문의하기 · 자주 묻는 질문', icon: 'help', destructive: false },
]

/** SampleData.settingsDetailSections */
export const settingsDetailSections: SettingsDetailSection[] = [
  {
    id: 'account',
    title: '알림 및 계정',
    items: [
      { id: 0, title: '알림 설정', subtitle: '마케팅 수신, 푸시 알림 관리', icon: 'notifications' },
      { id: 1, title: '계정 설정', subtitle: '프로필 수정, 로그아웃, 회원 탈퇴', icon: 'person' },
      { id: 9, title: '본인인증', subtitle: '연령 확인 및 계정 보호', icon: 'verified_user' },
      { id: 2, title: '개인정보 보호', subtitle: '개인정보처리방침 확인', icon: 'settings' },
      { id: 3, title: '차단 목록', subtitle: '차단한 캐릭터 관리', icon: 'close' },
    ],
  },
  {
    id: 'support',
    title: '지원',
    items: [
      { id: 4, title: '공지사항', subtitle: '최신 업데이트 및 이벤트', icon: 'star' },
      { id: 5, title: '고객센터', subtitle: '문의 및 지원', icon: 'chat_bubble' },
    ],
  },
  {
    id: 'appInfo',
    title: '앱 정보',
    items: [
      { id: 7, title: '앱 정보', subtitle: null, icon: null },
      { id: 8, title: '약관 및 정책', subtitle: null, icon: null },
    ],
  },
]

/** SampleData.initialRecents */
export const initialRecents = ['Vivian', 'Iris', 'Noir']
