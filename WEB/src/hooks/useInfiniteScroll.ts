import { useEffect, useRef } from 'react'

/**
 * 목록 끝이 보이면 다음 장을 받는다. iOS 의 "끝에서 여섯 칸 앞 `onAppear`" 대응.
 *
 * 바닥에 닿고 나서 받으면 스크롤이 한 번 멈춘다. 그래서 실제 바닥이 아니라 그보다
 * 위에 둔 sentinel 을 관찰하고, `rootMargin` 으로 여유를 더 준다.
 */
export function useInfiniteScroll(
  onLoadMore: () => void,
  options: { enabled?: boolean; rootMargin?: string } = {},
): React.RefObject<HTMLDivElement | null> {
  const sentinel = useRef<HTMLDivElement | null>(null)
  /**
   * 최신 콜백을 담아 둔다. 이게 없으면 `onLoadMore` 가 매 렌더 새 함수라 관찰자를
   * 계속 다시 만들고, 그때마다 관찰이 한 번 헛돈다.
   * 렌더 중이 아니라 커밋 뒤에 갱신한다 — 렌더 도중 ref 를 쓰면 동시성 렌더에서 어긋난다.
   */
  const callback = useRef(onLoadMore)
  useEffect(() => {
    callback.current = onLoadMore
  }, [onLoadMore])

  const { enabled = true, rootMargin = '600px' } = options

  useEffect(() => {
    const node = sentinel.current
    if (!node || !enabled) return

    const observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((entry) => entry.isIntersecting)) callback.current()
      },
      { rootMargin },
    )
    observer.observe(node)
    return () => observer.disconnect()
  }, [enabled, rootMargin])

  return sentinel
}
