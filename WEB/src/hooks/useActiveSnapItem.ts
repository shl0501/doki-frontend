import { useEffect, useRef, useState } from 'react'

/**
 * scroll-snap 컨테이너에서 "지금 보고 있는 페이지"를 찾는다.
 * iOS `.scrollPosition(id:)` / `.onScrollVisibilityChange(threshold: 0.6)` 대응.
 *
 * threshold 0.6 은 iOS 와 같은 값이다 — 절반보다 확실히 넘어야 활성으로 본다.
 * 그래야 두 페이지가 반씩 걸쳐 있을 때 영상 둘이 동시에 소리를 내지 않는다.
 *
 * 반환하는 `register` 를 각 페이지 요소의 ref 로 넘긴다. id 는 문자열/숫자 무엇이든 된다.
 */
export function useActiveSnapItem<Id extends string | number>(
  initialId: Id | null,
  options: { root?: HTMLElement | null; threshold?: number } = {},
): {
  activeId: Id | null
  setActiveId: (id: Id | null) => void
  register: (id: Id) => (node: HTMLElement | null) => void
} {
  const [activeId, setActiveId] = useState<Id | null>(initialId)
  const nodes = useRef(new Map<Id, HTMLElement>())
  const observer = useRef<IntersectionObserver | null>(null)
  const idByNode = useRef(new Map<HTMLElement, Id>())

  const { root = null, threshold = 0.6 } = options

  useEffect(() => {
    const instance = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue
          const id = idByNode.current.get(entry.target as HTMLElement)
          if (id !== undefined) setActiveId(id)
        }
      },
      { root, threshold },
    )
    observer.current = instance
    for (const node of nodes.current.values()) instance.observe(node)
    return () => {
      instance.disconnect()
      observer.current = null
    }
  }, [root, threshold])

  const register = (id: Id) => (node: HTMLElement | null) => {
    const previous = nodes.current.get(id)
    if (previous && previous !== node) {
      observer.current?.unobserve(previous)
      idByNode.current.delete(previous)
      nodes.current.delete(id)
    }
    if (!node) return
    nodes.current.set(id, node)
    idByNode.current.set(node, id)
    observer.current?.observe(node)
  }

  return { activeId, setActiveId, register }
}
