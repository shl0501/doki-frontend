/**
 * 통화 화면 대기 영상 풀.
 *
 * **받아 둔(로컬) 대기 영상만** 돌린다. 원격 대기 영상으로 넘어가면 플레이어를 새로 열어
 * 9MB 남짓을 처음부터 받는다 — 우리 원본은 재생 정보(moov)가 파일 끝에 있어 받는 동안 화면이
 * 검게 남는다(2026-10-13 웹 이서연 여자친구 통화: 첫 대기 영상이 끝나는 대화 한 번 뒤 검은 화면).
 * 다음 편이 아직이면 받아 둔 편만 반복하고, 받아지는 대로 풀에 들어온다.
 * 아무것도 못 받았으면(연결 화면이 마감까지 못 받음) 첫 편 하나만 스트리밍으로 반복한다.
 */
export function playableIdlePool(
  remotes: string[],
  isCached: (remote: string) => boolean,
  playbackUrl: (remote: string) => string,
): string[] {
  const urls = remotes.filter((url) => url.length > 0)
  const ready = urls.filter((url) => isCached(url))
  if (ready.length > 0) return ready.map(playbackUrl)
  return urls.slice(0, 1)
}

/**
 * 풀이 바뀌었을 때 이어 틀 위치. 지금 틀던 편이 새 풀에도 있으면 그 자리를 지킨다 —
 * 처음으로 되돌리면 플레이어를 다시 열어 검게 깜빡인다. 없으면(무드가 바뀜 등) 처음부터.
 */
export function nextIdleIndex(previousPool: string[], previousIndex: number, nextPool: string[]): number {
  if (previousPool.length === 0) return 0
  const current = previousPool[previousIndex % previousPool.length]
  const index = nextPool.indexOf(current)
  return index >= 0 ? index : 0
}

