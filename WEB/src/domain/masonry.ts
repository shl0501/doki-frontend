/**
 * 3열 masonry 배치 — iOS `ShortsView.staggered` 대응.
 *
 * 칸 높이가 저마다 달라 격자로는 줄이 안 맞는다. **지금까지 가장 짧은 열**에 다음 칸을 넣어
 * 아래를 고르게 맞춘다. 순서대로 3개씩 끊어 넣으면 긴 칸이 몰린 열만 길어져 아래가 크게 어긋난다.
 *
 * 그리디는 **append-only** 다 — 뒤에 항목을 붙여도 앞 배치가 안 바뀐다. 그래서 무한 순환으로
 * 목록이 늘어나도 기존 DOM 이 재배열되지 않는다. 순수 함수라 `node --test` 로 검증한다.
 */
export interface MasonryOptions<T> {
  cellWidth: number
  columnCount?: number
  gap?: number
  /** 칸 높이 배율. 원본 비율대로 두면 세로 영상이 길어 한 화면에 몇 개 안 들어온다. */
  heightScale?: number
  /** 이 칸의 가로/세로 비. null 이면 fallbackRatio. */
  ratioOf: (item: T) => number | null
  /** 너무 납작하거나 너무 긴 것이 한 열을 통째로 잡아먹지 않게 가둔다. */
  clamp?: [number, number]
  fallbackRatio?: number
}

export interface MasonryCell<T> {
  item: T
  height: number
}

export interface MasonryLayout<T> {
  columns: MasonryCell<T>[][]
  heights: number[]
}

export function cellHeightFor(ratio: number | null, cellWidth: number, options: { heightScale?: number; clamp?: [number, number]; fallbackRatio?: number } = {}): number {
  const { heightScale = 0.82, clamp = [0.45, 1.6], fallbackRatio = 9 / 16 } = options
  const raw = ratio !== null && ratio > 0 ? ratio : fallbackRatio
  const bounded = Math.min(Math.max(raw, clamp[0]), clamp[1])
  return Math.round((cellWidth / bounded) * heightScale)
}

export function placeShortestColumn<T>(items: T[], options: MasonryOptions<T>): MasonryLayout<T> {
  const { cellWidth, columnCount = 3, gap = 1.5, heightScale, clamp, fallbackRatio, ratioOf } = options
  const count = Math.max(1, columnCount)
  const columns: MasonryCell<T>[][] = Array.from({ length: count }, () => [])
  const heights: number[] = Array.from({ length: count }, () => 0)

  for (const item of items) {
    let shortest = 0
    for (let index = 1; index < count; index += 1) {
      if (heights[index] < heights[shortest]) shortest = index
    }
    const height = cellHeightFor(ratioOf(item), cellWidth, { heightScale, clamp, fallbackRatio })
    columns[shortest].push({ item, height })
    heights[shortest] += height + gap
  }
  return { columns, heights }
}
