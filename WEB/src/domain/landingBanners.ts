/** 랜딩 상단 배너 — 화면(`pages/LandingPage.tsx`)이 `t(banner.title)` 처럼 변수로 넘기는 키를 여기서 정한다. */

/** 누르면 화면을 옮기는 대신 앱 사전신청 창을 여는 배너. */
export const PREREGISTER_PATH = '#preregister'

/** title·description·action 은 번역 키다(화면이 t() 로 그린다). */
export const PREREGISTER_BANNER = {
  eyebrow: 'APP',
  title: 'landing.banner.appTitle',
  description: 'landing.banner.appBody',
  action: 'landing.banner.appAction',
  path: PREREGISTER_PATH,
  icon: 'install_mobile',
  tone: 'night',
} as const

export const BASE_BANNERS = [
  {
    eyebrow: 'NEW',
    title: 'landing.banner.newTitle',
    description: 'landing.banner.newBody',
    action: 'common.meetCharacters',
    path: '/explore',
    icon: 'auto_awesome',
    tone: 'rose',
  },
  {
    eyebrow: 'PING SHORTS',
    title: 'landing.banner.shortsTitle',
    description: 'landing.banner.shortsBody',
    action: 'landing.viewShorts',
    path: '/shorts',
    icon: 'play_circle',
    tone: 'violet',
  },
] as const

/** 위 배너가 넘기는 번역 키 — 커버리지 테스트가 펼친다. */
export const LANDING_BANNER_KEYS: readonly string[] = [PREREGISTER_BANNER, ...BASE_BANNERS].flatMap((banner) => [
  banner.title,
  banner.description,
  banner.action,
])
