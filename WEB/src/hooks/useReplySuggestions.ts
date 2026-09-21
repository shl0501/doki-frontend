import { useCallback, useEffect, useMemo, useState } from 'react'
import { replySuggestionsApi } from '../api/replySuggestionsApi'
import type { ReplySuggestionItem } from '../api/replySuggestionsApi'
import {
  HIDDEN_REPLY_SUGGESTIONS,
  ReplySuggestionCoordinator,
  type ReplySuggestionState,
} from '../domain/replySuggestionState'

/**
 * 채팅방·통화 화면이 쓰는 추천 답변 연결. 규칙은 전부 도메인에 있고, 여기는 그걸 React 수명에
 * 붙이는 얇은 층이다 — 세대·취소·3초 예산은 domain/replySuggestionState 가 맡는다.
 *
 * 호출부는 확정된 캐릭터 턴의 turnId 로 begin 을 부르고, 사용자가 보내거나 화면을 떠날 때
 * hide 를 부른다. 추천이 없거나 실패해도 대화는 그대로 돈다 — 이 훅은 화면 오류를 만들지 않는다.
 * 401 은 api/client.ts 가 게스트 확보·리프레시 재시도로 이미 처리한 뒤라(회전 토큰을 두 번 쓰지
 * 않으려고 여기서 다시 시도하지 않는다) 추천만 감춘다.
 */

const NO_ITEMS: ReadonlyArray<ReplySuggestionItem> = Object.freeze([])

export interface ReplySuggestionsHandle {
  state: ReplySuggestionState
  /** 화면에 그릴 추천(0~3개). 비어 있으면 영역 자체를 그리지 않는다. */
  items: ReadonlyArray<ReplySuggestionItem>
  /** 확정 턴 직후 한 번. turnId 가 없으면(구 배포·헤더 유실) 청하지 않고 감춘다. */
  begin: (turnId: string | null) => void
  /** 전송·이탈·챕터 전환·통화 종료. 진행 중 조회까지 끊는다. */
  hide: () => void
}

export function useReplySuggestions(characterRef: string): ReplySuggestionsHandle {
  const [state, setState] = useState<ReplySuggestionState>(HIDDEN_REPLY_SUGGESTIONS)
  /**
   * 세대·취소·3초 예산을 쥔 상태기계. 캐릭터(경로 파라미터)가 바뀌면 통째로 새로 만든다 —
   * 아래 effect 의 정리 함수가 옛 인스턴스의 진행 중 조회를 끊고, 새 인스턴스는 새 캐릭터만 본다.
   */
  const coordinator = useMemo(
    () =>
      new ReplySuggestionCoordinator({
        post: (turnId, signal) => replySuggestionsApi.request(characterRef, turnId, signal),
        get: (turnId, signal) => replySuggestionsApi.confirm(characterRef, turnId, signal),
        onChange: setState,
      }),
    [characterRef],
  )

  // 화면이 사라지거나 캐릭터가 바뀌면 조회만 끊는다 — 언마운트된 화면에 다시 그리기를 걸지 않는다.
  useEffect(() => () => coordinator.dispose(), [coordinator])

  const begin = useCallback(
    (turnId: string | null) => {
      if (turnId === null || turnId.length === 0) {
        coordinator.hide()
        return
      }
      coordinator.begin(turnId)
    },
    [coordinator],
  )

  const hide = useCallback(() => {
    coordinator.hide()
  }, [coordinator])

  const items = useMemo(() => (state.status === 'ready' ? state.items : NO_ITEMS), [state])

  return useMemo(() => ({ state, items, begin, hide }), [state, items, begin, hide])
}
