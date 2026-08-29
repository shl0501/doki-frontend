import type { ConversationRow, FollowRow } from '../api/types'

/**
 * MY 탭의 '관심있는 캐릭터'. iOS `InterestedCharacter.swift` 대응.
 *
 * 팔로우했거나 한 번이라도 대화한 캐릭터를 같은 모양으로 담는다.
 * MY 탭과 모닝콜 화면이 같은 목록을 봐야 해서 병합 규칙을 여기 도메인에 뒀다 —
 * 각자 합치면 두 화면의 '여자친구'가 어긋날 수 있다.
 */
export interface InterestedCharacter {
  id: string
  name: string
  photoUrl: string | null
}

export interface MergedInterest {
  characters: InterestedCharacter[]
  /** 두 목록이 함께 실어 온 단계. 지나가는 김에 stageStore 를 채운다. */
  stages: Record<string, number>
}

export function mergeInterested(
  followRows: FollowRow[],
  talkRows: ConversationRow[],
): MergedInterest {
  const stages: Record<string, number> = {}
  const note = (id: string, stage: number) => {
    // 같은 캐릭터가 양쪽에 있으면 큰 값을 쓴다. 한쪽 응답이 오래된 경우
    // 낮은 값으로 되돌아가지 않게 한다.
    const known = stages[id]
    stages[id] = known === undefined ? stage : Math.max(known, stage)
  }

  const merged = new Map<number, InterestedCharacter>()

  for (const row of followRows) {
    note(String(row.id), row.stage)
    merged.set(row.id, {
      id: String(row.id),
      name: row.name ?? '',
      photoUrl: row.profile_photo_url,
    })
  }

  for (const row of talkRows) {
    note(String(row.character_id), row.stage)
    const existing = merged.get(row.character_id)
    if (!existing) {
      merged.set(row.character_id, {
        id: String(row.character_id),
        name: row.character_name ?? '',
        photoUrl: row.profile_photo_url,
      })
      continue
    }
    // 한쪽에만 사진이 있으면 그걸 쓴다. 먼저 넣은 쪽이 비어 있다고 해서
    // 아바타를 빈 자리로 두면 안 된다.
    if (!existing.photoUrl && row.profile_photo_url) {
      merged.set(row.character_id, { ...existing, photoUrl: row.profile_photo_url })
    }
  }

  const characters = [...merged.values()].sort((a, b) => a.id.localeCompare(b.id))
  return { characters, stages }
}
