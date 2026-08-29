/**
 * iOS `Models/Models.swift` 의 `SampleData` 를 그대로 옮긴 목업.
 *
 * 이 값들은 아직 서버가 주지 않는 것들이다(플랜·크레딧 패키지·설정 메뉴·최근검색어).
 * 문구를 임의로 바꾸면 iOS 와 화면이 갈라지므로 **글자 그대로** 유지한다.
 * 서버 API 가 생기면 이 파일 대신 그 응답을 쓰면 되고 화면은 손대지 않는다.
 */

export interface SubscriptionPlan {
  id: string
  name: string
  priceLabel: string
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
  credits: number
  price: string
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

/** SampleData.subscriptionPlans */
export const subscriptionPlans: SubscriptionPlan[] = [
  {
    id: 'free',
    name: '무료',
    priceLabel: '0원',
    periodLabel: null,
    tagline: '가볍게 시작하기',
    dailyCredits: 10,
    badge: null,
    highlight: false,
    hue: 0.0,
    features: ['출석 크레딧 매일 10', '영상통화 미리보기 1분', '채팅 하루 30메시지', '기본 캐릭터 3명'],
  },
  {
    id: 'light',
    name: '라이트',
    priceLabel: '₩5,900',
    periodLabel: '/월',
    tagline: '매일 즐기는',
    dailyCredits: 40,
    badge: '인기',
    highlight: false,
    hue: 0.55,
    features: [
      '출석 크레딧 매일 40',
      '가입 보너스 +300',
      '영상통화 하루 10분',
      '채팅 무제한',
      '전체 캐릭터 · HD 화질',
      '광고 제거',
    ],
  },
  {
    id: 'premium',
    name: '프리미엄',
    priceLabel: '₩12,900',
    periodLabel: '/월',
    tagline: '제한 없이 전부',
    dailyCredits: 100,
    badge: '추천',
    highlight: true,
    hue: 0.78,
    features: [
      '출석 크레딧 매일 100',
      '월 보너스 +1,000',
      '영상통화 무제한 · 우선연결',
      '채팅 무제한',
      '전체 + 독점 캐릭터',
      'HD 화질 + 보이스',
      '광고 제거',
    ],
  },
]

/** SampleData.creditPackages */
export const creditPackages: CreditPackage[] = [
  { id: 0, credits: 100, price: '1,200원', badge: null },
  { id: 1, credits: 300, price: '3,300원', badge: '인기' },
  { id: 2, credits: 500, price: '5,000원', badge: null },
  { id: 3, credits: 1000, price: '9,500원', badge: '베스트' },
]

/**
 * SampleData.settingsMenuItems — 순서·id 까지 iOS 그대로.
 * 아이콘은 SF Symbols → Material Symbols 로만 갈아 끼웠다(DESIGN.md §3).
 * bolt.fill→bolt / creditcard→credit_card / questionmark.circle→help
 */
export const settingsMenuItems: SettingsMenuItem[] = [
  { id: 2, title: '무료 크레딧 받기', subtitle: '출석 체크, 이벤트 참여', icon: 'bolt', destructive: false },
  { id: 0, title: '결제 내역', subtitle: '크레딧 충전 및 사용 내역', icon: 'credit_card', destructive: false },
  { id: 3, title: '고객문의', subtitle: '문의하기 · 자주 묻는 질문', icon: 'help', destructive: false },
]

/** SampleData.settingsDetailSections */
export const settingsDetailSections: SettingsDetailSection[] = [
  {
    id: 'account',
    title: '알림 및 계정',
    items: [
      { id: 0, title: '알림 설정', subtitle: '새 메시지, 좋아요 알림', icon: 'notifications' },
      { id: 1, title: '계정 설정', subtitle: '프로필, 비밀번호, 보안', icon: 'person' },
      { id: 2, title: '개인정보 보호', subtitle: '데이터 처리 및 개인정보 설정', icon: 'settings' },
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
      { id: 6, title: '언어', subtitle: null, icon: null },
      { id: 7, title: '앱 정보', subtitle: null, icon: null },
      { id: 8, title: '약관 및 정책', subtitle: null, icon: null },
    ],
  },
]

/** SampleData.initialRecents */
export const initialRecents = ['Vivian', 'Iris', 'Noir']
