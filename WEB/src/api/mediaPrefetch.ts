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

/**
 * 사진 예열 — iOS 13305c4 대응. 영상만 미리 받던 줄에 사진도 넣는다.
 *
 * 사진은 영상보다 훨씬 작은데 예열 대상에서 빠져 있어, 사진 게시물로 넘기는 순간부터 받기 시작해
 * 오히려 더 오래 기다리는 상태였다. `new Image()` 로 브라우저 HTTP 캐시를 채우면 화면의 `<img>` 가
 * 같은 주소를 열 때 그것을 쓴다. 화면이 다시 받을 수 있으므로 재시도하지 않고, `<video>` 요소 상한과
 * 무관하니 영상 LRU 와 자리를 나누지 않는다.
 */
const warmImages = new Set<string>()

export function prefetchImage(url: string | null | undefined): void {
  if (!url || warmImages.has(url)) return
  if (typeof Image === 'undefined') return
  warmImages.add(url)
  const image = new Image()
  image.decoding = 'async'
  image.src = url
}

export function releaseHead(url: string): void {
  const video = warm.get(url)
  if (!video) return
  video.removeAttribute('src')
  video.load()
  warm.delete(url)
}
