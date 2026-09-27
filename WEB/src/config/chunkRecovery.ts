const RECOVERY_KEY = 'dokilabs.chunk-recovery'

interface VitePreloadErrorEvent extends Event {
  payload?: unknown
}

/** 같은 빌드에서도 다음 배포마다 사라진 청크 URL이 달라질 수 있어 실패 자체를 구분한다. */
function recoveryId(event: Event, buildId: string): string {
  const payload = (event as VitePreloadErrorEvent).payload
  if (payload && typeof payload === 'object' && 'message' in payload) {
    const message = (payload as { message?: unknown }).message
    if (typeof message === 'string' && message.length > 0) return `${buildId}:${message}`
  }
  return buildId
}

/** 오래 열린 탭이 지난 배포의 lazy chunk를 못 읽으면 현재 URL에서 한 번만 복구한다. */
export function installChunkRecovery(target: Window = window, buildId = import.meta.url): () => void {
  let reloading = false
  const recover = (event: Event) => {
    if (reloading) {
      event.preventDefault()
      return
    }

    try {
      // 같은 실패가 계속되면 자동 새로고침하지 않고 오류 화면을 보여준다.
      // 빌드 ID만 저장하면 오래 열린 같은 탭에서 다음 배포 때 다른 청크가 사라져도
      // 이미 복구한 것으로 오인한다. Vite가 준 오류 메시지(청크 URL 포함)까지 키에 넣는다.
      // 저장소를 사용할 수 없을 때도 무한 새로고침을 피하기 위해 수동 재시도로 남긴다.
      const id = recoveryId(event, buildId)
      if (target.sessionStorage.getItem(RECOVERY_KEY) === id) return
      target.sessionStorage.setItem(RECOVERY_KEY, id)
    } catch {
      return
    }

    reloading = true
    event.preventDefault()
    // query, history.state(캐릭터별 쇼츠 목록), 로그인 세션을 지우지 않는다.
    target.location.reload()
  }

  target.addEventListener('vite:preloadError', recover)
  return () => target.removeEventListener('vite:preloadError', recover)
}
