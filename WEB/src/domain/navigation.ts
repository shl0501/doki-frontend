/** 브라우저 히스토리와 앱 화면의 의미를 한곳에서 맞추는 순수 함수 모음. */

export interface LocationParts {
  pathname: string
  search?: string
  hash?: string
}

/** pathname만 저장하면 숏츠 시작점 같은 query가 사라진다. 로그인 복귀에는 전체 주소를 쓴다. */
export function locationPath({ pathname, search = '', hash = '' }: LocationParts): string {
  return `${pathname}${search}${hash}`
}

/** 로그인 뒤 외부 주소나 로그인 화면 자체로 보내지 않도록 같은 앱의 안전한 경로만 받는다. */
export function loginReturnPath(value: unknown): string | null {
  if (typeof value !== 'string') return null
  const path = value.trim()
  if (!path.startsWith('/') || path.startsWith('//')) return null
  if (path === '/login' || path.startsWith('/login?') || path.startsWith('/login#')) return null
  return path
}

/** 직접 링크로 들어온 상세 화면도 뒤로 버튼이 사이트 밖으로 빠지지 않게 하는 부모 화면. */
export function backFallbackPath(pathname: string): string {
  if (pathname.startsWith('/characters/')) return '/explore'
  if (/^\/chat\/[^/]+/.test(pathname)) return '/chat'
  if (pathname === '/following') return '/my'
  if (/^\/call\/[^/]+\/stage/.test(pathname)) {
    const characterId = pathname.split('/')[2]
    return characterId ? `/characters/${characterId}` : '/chat'
  }
  if (pathname.startsWith('/shorts/player')) return '/shorts'
  if (pathname.startsWith('/my/')) return '/my'
  if (pathname.startsWith('/payments/') || pathname.startsWith('/identity-verification')) return '/my'
  return '/explore'
}

/** React Router가 앱 안에서 만든 이전 엔트리가 있는지 확인한다. */
export function hasInAppHistory(state: unknown): boolean {
  if (typeof state !== 'object' || state === null || !('idx' in state)) return false
  return typeof state.idx === 'number' && state.idx > 0
}
