/**
 * 영상 앞부분 예열 — iOS `StreamingCache.prefetchHead`(앞 1.2MB) 대응.
 *
 * 브라우저에서 Range 로 직접 받으면 미디어 캐시와 별도 경로라 같은 바이트를 두 번 받는다. 대신
 * 화면 밖 `<video preload="auto" muted>` 에 주소를 물려 브라우저 미디어 캐시를 채운다 — 같은
 * 주소를 `<video>` 가 열면 그 캐시를 쓴다. 동시 미디어 요소 제한(모바일 사파리)이 있어 작은
 * LRU 로 보관·해제한다.
 */
const MAX_WARM = 6
const warm = new Map<string, HTMLVideoElement>()

export function prefetchHead(url: string | null | undefined): void {
  if (!url || warm.has(url)) return
  if (typeof document === 'undefined') return
  const video = document.createElement('video')
  video.preload = 'auto'
  video.muted = true
  video.playsInline = true
  video.src = url
  video.load()
  warm.set(url, video)
  if (warm.size > MAX_WARM) {
    const oldest = warm.keys().next().value
    if (oldest !== undefined) releaseHead(oldest)
  }
}

export function releaseHead(url: string): void {
  const video = warm.get(url)
  if (!video) return
  video.removeAttribute('src')
  video.load()
  warm.delete(url)
}
