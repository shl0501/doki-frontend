import { parseDate } from './dates.ts'

/**
 * 대화 이력의 표시 순서 — iOS `ConversationAPI.messages`(f1d734b) 대응.
 *
 * 예전엔 "서버가 최신순으로 준다"고 믿고 무조건 뒤집었는데 실제 응답은 오래된 순이었다. 그래서 방을
 * 열 때마다 최신 메시지가 맨 위, 첫 메시지가 맨 아래로 그려졌다. 응답 순서에 기대지 않고
 * `created_at` 오름차순으로 정렬한다 — 서버가 어느 쪽으로 내려주든 화면은 같게 나온다.
 *
 * - 같은 시각이면 id 로 가른다(서버가 순번을 보장한다)
 * - 시각이 하나라도 비어 오면 받은 순서를 그대로 둔다
 */
export interface HistoryRow {
  id: number
  created_at: string | null
}

export function sortConversationHistory<T extends HistoryRow>(rows: readonly T[]): T[] {
  const stamped = rows.map((row) => ({ row, at: parseDate(row.created_at) }))
  if (stamped.some((entry) => entry.at === null)) return [...rows]
  return stamped
    .sort((a, b) => {
      const diff = (a.at as Date).getTime() - (b.at as Date).getTime()
      return diff !== 0 ? diff : a.row.id - b.row.id
    })
    .map((entry) => entry.row)
}
