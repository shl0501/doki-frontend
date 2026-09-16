const RECOVERY_KEY = 'dokilabs.chunk-recovery'

/** 오래 열린 탭이 지난 배포의 lazy chunk를 못 읽으면 현재 URL에서 한 번만 복구한다. */
export function installChunkRecovery(target: Window = window, buildId = import.meta.url): () => void {
  let reloading = false
  const recover = (event: Event) => {
    if (reloading) {
      event.preventDefault()
      return
    }

    try {
      // 같은 빌드에서도 계속 실패하면 자동 새로고침하지 않고 오류 화면을 보여준다.
      // 저장소를 사용할 수 없을 때도 무한 새로고침을 피하기 위해 수동 재시도로 남긴다.
      if (target.sessionStorage.getItem(RECOVERY_KEY) === buildId) return
      target.sessionStorage.setItem(RECOVERY_KEY, buildId)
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
