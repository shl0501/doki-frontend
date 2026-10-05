import { create, type StoreApi, type UseBoundStore } from 'zustand'
import { shortsApi } from '../api/shortsApi'
import type { ShortsFeedItem, ShortsListResponse } from '../api/types'
import { appendUniqueShorts, type ShortsGridPosition } from '../domain/shortsContinuity'
import { SHORTS_PAGE_SIZE } from '../config/constants'
import { toShortItem, type ShortItem } from '../domain/shortItem'

/**
 * 숏츠 목록 저장소. iOS `ShortsStore`(ObservableObject) 대응.
 *
 * **팩토리다.** 전역 인스턴스 하나만 두면, 프로필의 '이 캐릭터 영상 탭'에서 연 플레이어가
 * 전체 피드를 이어 틀어 남의 영상으로 넘어간다. 목록 화면마다 자기 인스턴스를 만들고
 * 플레이어에 그 인스턴스를 넘긴다(iOS 의 `store:` 주입과 같은 구조).
 */
export interface ShortsState {
  audienceKey: string | null
  gridPosition: ShortsGridPosition | null
  lastViewedId: number | null
  playbackPosition: { entryKey: string; activeUid: string; cycles: number } | null
  ensureAudience: (key: string) => Promise<void>
  saveGridPosition: (position: ShortsGridPosition) => void
  savePlaybackPosition: (position: { entryKey: string; activeUid: string; cycles: number }, itemId: number) => void
  items: ShortItem[]
  isLoaded: boolean
  isLoading: boolean
  loadError: string | null
  hasMore: boolean
  nextCursor: string | null
  /** 게스트라 여기까지만 온 것(서버 `guest_limited`). */
  guestLimited: boolean
  /** 낙관적으로 뒤집는 좋아요. 서버가 거절하면 되돌린다. */
  likedIds: Set<number>

  load: () => Promise<void>
  loadMore: () => Promise<void>
  /** 처음부터 다시 받는다 — 차단 뒤처럼 서버 목록이 바뀌었을 때. */
  reload: () => Promise<void>
  /** 이미 걸러 온 목록으로 채운다(프로필 영상 탭처럼 화면이 직접 받아 온 경우). */
  seed: (items: ShortItem[]) => void
  /** 차단한 캐릭터의 편을 즉시 걷어낸다(seed 된 저장소용 — 서버 재조회가 없다). */
  removeCharacter: (characterId: number) => void
  toggleLike: (id: number) => void
  /**
   * 한 편만 다시 받는다 — 유료 편을 산 뒤처럼 그 편의 주소·잠금이 바뀌었을 때.
   * 목록 전체를 다시 받으면 보던 자리가 흔들린다. 못 찾으면 그대로 둔다.
   */
  refreshItem: (id: number, characterId: number | null) => Promise<void>
}

export type ShortsStore = UseBoundStore<StoreApi<ShortsState>>

export function createShortsStore(): ShortsStore {
  return create<ShortsState>((set, get) => {
    let generation = 0
    let activeRequest: AbortController | null = null
    async function fetchPage(reset: boolean): Promise<void> {
      if (get().isLoading && !reset) return
      if (reset) { activeRequest?.abort(); generation += 1 }
      const requestGeneration = generation
      const controller = new AbortController()
      activeRequest = controller
      set({ isLoading: true, loadError: null })
      try {
        const response = await shortsApi.fetch({
          limit: SHORTS_PAGE_SIZE,
          cursor: reset ? null : get().nextCursor,
        }, controller.signal)
        if (requestGeneration !== generation) return
        const mapped = (response.shorts ?? []).map(toShortItem)
        const current = get()
        // 같은 항목이 두 번 들어오지 않게 거른다(서버 순서가 흔들려도 안전하게).
        const items = appendUniqueShorts(reset ? [] : current.items, mapped)

        const liked = new Set(reset ? [] : current.likedIds)
        for (const item of mapped) if (item.liked) liked.add(item.id)

        set({
          items,
          likedIds: liked,
          nextCursor: response.next_cursor,
          hasMore: response.next_cursor !== null && mapped.length > 0 && (reset || response.next_cursor !== current.nextCursor),
          guestLimited: response.guest_limited ?? false,
          isLoaded: true,
          loadError: null,
        })
      } catch (error) {
        if (requestGeneration !== generation || controller.signal.aborted) return
        set({
          isLoaded: true,
          loadError: error instanceof Error ? error.message : '숏츠를 불러오지 못했습니다.',
        })
      } finally {
        if (requestGeneration === generation) { activeRequest = null; set({ isLoading: false }) }
      }
    }

    return {
      audienceKey: null,
      gridPosition: null,
      lastViewedId: null,
      playbackPosition: null,
      ensureAudience: async (audienceKey) => {
        if (get().audienceKey === audienceKey) { await get().load(); return }
        set({ audienceKey, items: [], likedIds: new Set(), isLoaded: false,
          nextCursor: null, hasMore: true, guestLimited: false, loadError: null,
          gridPosition: null, lastViewedId: null, playbackPosition: null })
        await fetchPage(true)
      },
      saveGridPosition: (gridPosition) => set({ gridPosition, lastViewedId: gridPosition.itemId }),
      savePlaybackPosition: (playbackPosition, lastViewedId) => set({ playbackPosition, lastViewedId }),
      items: [],
      isLoaded: false,
      isLoading: false,
      loadError: null,
      hasMore: true,
      nextCursor: null,
      guestLimited: false,
      likedIds: new Set<number>(),

      load: async () => {
        if (get().isLoaded || get().isLoading) return
        await fetchPage(true)
      },

      loadMore: async () => {
        const { isLoading, hasMore, nextCursor } = get()
        if (isLoading || !hasMore || nextCursor === null) return
        await fetchPage(false)
      },

      reload: async () => {
        set({ nextCursor: null, hasMore: true })
        await fetchPage(true)
      },

      seed: (items) => {
        const liked = new Set(items.filter((item) => item.liked).map((item) => item.id))
        set({ items, likedIds: liked, isLoaded: true, hasMore: false, nextCursor: null, loadError: null })
      },

      removeCharacter: (characterId) => {
        set({ items: get().items.filter((item) => item.characterId !== characterId) })
      },

      refreshItem: async (id, characterId) => {
        let cursor: string | null = null
        // 그 캐릭터의 편만 훑는다. 몇 장 안에 없으면 포기한다(목록은 그대로 둔다).
        for (let page = 0; page < 5; page += 1) {
          const response: ShortsListResponse | null = await shortsApi
            .fetch({ limit: 50, cursor, characterId: characterId ?? undefined })
            .catch(() => null)
          if (!response) return
          const found = (response.shorts ?? []).find((feed: ShortsFeedItem) => feed.id === id)
          if (found) {
            const fresh = toShortItem(found)
            set({ items: get().items.map((item) => (item.id === id ? fresh : item)) })
            return
          }
          cursor = response.next_cursor
          if (!cursor) return
        }
      },
      toggleLike: (id) => {
        const liked = new Set(get().likedIds)
        const willLike = !liked.has(id)
        if (willLike) liked.add(id)
        else liked.delete(id)
        set({ likedIds: liked })

        void shortsApi.setLiked(id, willLike).then((ok) => {
          if (ok) return
          const rollback = new Set(get().likedIds)
          if (willLike) rollback.delete(id)
          else rollback.add(id)
          set({ likedIds: rollback })
        })
      },
    }
  })
}

/** 숏츠 탭이 쓰는 전역 인스턴스. 탭을 오갈 때 목록·스크롤 위치가 살아 있어야 한다. */
export const useGlobalShortsStore = createShortsStore()

/**
 * 플레이어에 "어느 저장소를 볼지" 넘기는 레지스트리.
 *
 * iOS 는 `ShortsPlayerView(store:)` 로 인스턴스를 직접 주입했다. 웹은 URL 라우팅이라
 * router state 에 객체를 실을 수 없다(직렬화 대상) — 대신 **키**를 싣고 여기서 찾는다.
 * 안 넘기면 전역 인스턴스로 떨어져 숏츠 탭과 같은 목록을 본다.
 */
const registry = new Map<string, ShortsStore>()

export function registerShortsStore(key: string, store: ShortsStore): void {
  registry.set(key, store)
}

export function resolveShortsStore(key: string | null | undefined): ShortsStore {
  if (!key) return useGlobalShortsStore
  return registry.get(key) ?? useGlobalShortsStore
}
