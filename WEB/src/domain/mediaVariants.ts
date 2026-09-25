/**
 * 화질 변형 고르기 — iOS `ShortItem.playbackURL` / `ExploreCharacter.videoURL` 의 규칙.
 *
 * iOS 는 `NetworkQuality` 가 실측한 회선 속도로 갈랐다. 브라우저에는 그보다 나은 신호가
 * 이미 있다: `navigator.connection`(Chrome 계열) 과 `saveData`. 없으면 원본을 기본으로
 * 둔다 — 화질을 깎는 건 회선이 감당 못 할 때뿐이고, 그때도 원본을 버리는 게 아니라
 * 다음 후보로 물러설 뿐이다.
 *
 * hq 는 원본과 눈으로 구분되지 않는 재인코딩본이라 원본이 없을 때만 쓴다.
 */

type NetworkLevel = 'high' | 'standard'

interface NetworkInformationLike {
  effectiveType?: string
  saveData?: boolean
}

function networkLevel(): NetworkLevel {
  const connection = (navigator as Navigator & { connection?: NetworkInformationLike }).connection
  if (!connection) return 'high'
  if (connection.saveData) return 'standard'
  const type = connection.effectiveType
  if (type === 'slow-2g' || type === '2g' || type === '3g') return 'standard'
  return 'high'
}

const HIGH_ORDER = ['original', 'hq', 'standard']
const STANDARD_ORDER = ['standard', 'hq', 'original']

/**
 * 지금 회선에 맞는 재생 주소. variants 가 비어 있으면 fallback 을 그대로 쓴다.
 * 한 편이 15초라 재생 도중에는 바꾸지 않는다 — 판단은 다음 영상에서 반영된다.
 */
export function pickVariant(
  variants: Record<string, string> | undefined,
  fallback: string | null | undefined,
): string | null {
  const clean = fallback && fallback.length > 0 ? fallback : null
  if (!variants) return clean
  const order = networkLevel() === 'high' ? HIGH_ORDER : STANDARD_ORDER
  for (const name of order) {
    const url = variants[name]
    if (url && url.length > 0) return url
  }
  return clean
}

/**
 * 탐색 프로필 영상은 카드 배경이라 원본 해상도를 받을 이유가 없다.
 * `navigator.connection`은 느린 Wi-Fi도 고속으로 보고할 수 있으므로 탐색에서는
 * 네트워크 추정과 무관하게 standard를 먼저 고른다. 변형이 없는 옛 데이터만 원본으로 물러선다.
 */
export function pickExploreVariant(
  variants: Record<string, string> | undefined,
  fallback: string | null | undefined,
): string | null {
  const standard = variants?.standard
  if (standard && standard.length > 0) return standard
  return pickVariant(variants, fallback)
}

/** 미리 받아 둘 다음 편 수. 좁은 회선에서는 하나만. */
export function prefetchDepth(): number {
  return networkLevel() === 'high' ? 2 : 1
}

const VIDEO_EXTENSIONS = new Set(['mp4', 'mov', 'm4v', 'webm'])

/**
 * 확장자로 영상인지 판단한다 (iOS `GalleryPost.isVideoFile`).
 *
 * 서버가 영상 게시글에도 **그림** 썸네일을 만들어 주는데, 원본 종류만 보고 영상이라고
 * 표시하면 화면이 정지된 플레이어를 그려 검은 칸이 된다.
 */
export function isVideoFile(url: string): boolean {
  const path = url.split('?')[0]
  const dot = path.lastIndexOf('.')
  if (dot < 0) return false
  return VIDEO_EXTENSIONS.has(path.slice(dot + 1).toLowerCase())
}
