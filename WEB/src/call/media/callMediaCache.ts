/**
 * 통화 영상 로컬 캐시. iOS `CallMediaCache.swift` 이식.
 *
 * ### 왜 필요한가
 * 원격 URL 을 그대로 재생하면 클립이 바뀔 때마다 네트워크에서 새로 받느라 첫 프레임이
 * 늦고 검은 화면이 뜬다. 통화에 쓰는 클립은 수가 적고 고정이라 미리 받아 두고 로컬에서 튼다.
 *
 * ### iOS 와 다른 점
 * 파일 시스템이 없으므로 `fetch → Blob → objectURL` 로 메모리에 둔다. 디스크가 아니라
 * **탭이 살아 있는 동안만** 유지되고, 상한도 iOS 의 2GB 가 아니라 훨씬 작다(브라우저
 * 메모리를 통째로 먹으면 탭이 죽는다). 그래서 LRU 로 오래 안 본 것부터 revoke 한다.
 *
 * ### 조회는 동기다
 * 플레이어가 렌더마다 물어보기 때문이다. 받은 게 없으면 원격 URL 을 그대로 돌려주므로
 * 캐시가 비어 있어도 재생은 된다(스트리밍으로 떨어진다).
 *
 * ### 우선순위 (iOS startDraining / fetchNow)
 * 통화가 붙은 뒤 이번 단계 클립을 **배경 줄**에서 한 편씩 받아 둔다. 지금 당장 틀 클립은
 * `fetchNow` 로 받는데, 그동안 배경 줄을 세운다(`pauseDraining`) — 같은 회선을 물고 있으면
 * 급한 것이 늦어진다. 급한 것이 끝나면 성공이든 실패든 반드시 다시 흐르게 한다.
 * 통화를 나가면 `stopDraining()` 으로 끊는다 — 안 그러면 화면을 떠난 뒤에도 수백 MB 를 받는다.
 *
 * ### generation
 * 새 파일이 떨어질 때마다 올라간다. 화면이 이 값을 상태로 물면 로컬 URL 로 다시 그린다.
 */

interface Entry {
  objectUrl: string
  size: number
  lastUsed: number
}

/** 클립 한 편이 8MB 남짓이다. 30편쯤이면 한 통화의 idle+speaking+감정을 다 담는다. */
const CAPACITY_BYTES = 260 * 1024 * 1024
/** 급한 한 편을 기다리는 상한(iOS fetchNow timeout 60s). */
const FETCH_NOW_TIMEOUT_MS = 60_000

export type DrainDone = (seconds: number, bytes: number, total: number) => void

class CallMediaCache {
  private entries = new Map<string, Entry>()
  private inFlight = new Map<string, Promise<void>>()
  private inFlightControllers = new Map<string, AbortController>()
  private drainUrl: string | null = null
  /** 배경 줄에 아직 남은 것(지금 받는 한 편 포함). `appendDraining` 이 이 뒤에 붙인다. */
  private drainPending: string[] = []
  private listeners = new Set<() => void>()

  /** 배경 줄. token 이 바뀌면 돌던 줄은 다음 항목에서 스스로 접는다. */
  private drainToken = 0
  private urgentCount = 0
  private parkedDrain: { remotes: string[]; token: number } | null = null
  private drainStartedAt = 0
  private drainBytes = 0
  private drainTotal = 0
  private drainDone: DrainDone | null = null

  /** 캐시가 바뀔 때마다 올라간다. */
  generation = 0

  /** 재생에 쓸 URL. 받아 둔 게 있으면 objectURL, 없으면 원격 그대로. */
  playbackUrl(remote: string): string {
    const entry = this.entries.get(remote)
    if (!entry) return remote
    entry.lastUsed = performance.now()
    return entry.objectUrl
  }

  isCached(remote: string): boolean {
    return this.entries.has(remote)
  }

  onChange(listener: () => void): () => void {
    this.listeners.add(listener)
    return () => {
      this.listeners.delete(listener)
    }
  }

  private notify(): void {
    this.generation += 1
    for (const listener of this.listeners) listener()
  }

  /** 백그라운드로 미리 받는다. 이미 있거나 받는 중이면 건너뛴다. */
  prefetch(remotes: string[]): void {
    for (const remote of remotes) void this.fetchOne(remote)
  }

  /**
   * 앞에서부터 **하나씩 순서대로** 받는다.
   *
   * 셋을 동시에 걸면 좁은 회선을 나눠 쓰게 돼서 제일 먼저 필요한 것이 제일 늦게
   * 도착한다. 재생 순서대로 한 개씩 받아야 첫 클립이 가장 빨리 준비된다.
   */
  async prefetchOrdered(remotes: string[]): Promise<void> {
    for (const remote of remotes) {
      await this.fetchOne(remote)
    }
  }

  /**
   * 파일이 **끝까지** 받아지기를 기다렸다가 재생용 URL 을 준다.
   *
   * 절반만 받은 상태로 재생을 시작하면 트는 순간 버퍼링에 걸려 끊긴다.
   * `timeoutMs` 안에 못 받으면 원격 URL 을 그대로 넘긴다 — 못 트는 것보다 스트리밍이 낫다.
   */
  async localUrl(remote: string, timeoutMs: number): Promise<string> {
    if (this.isCached(remote)) return this.playbackUrl(remote)

    const task = this.fetchOne(remote)
    const timeout = new Promise<void>((resolve) => window.setTimeout(resolve, timeoutMs))
    await Promise.race([task, timeout])
    return this.playbackUrl(remote)
  }

  /**
   * 지금 틀어야 하는 클립을 받는다(iOS fetchNow).
   *
   * 받는 동안 배경 줄을 세우고, **끝나면 성공이든 실패든 반드시 다시 흐르게 한다.**
   * 성공만 보고 풀면 다운로드가 깨졌을 때 배경 줄이 영영 서 있게 된다.
   * 돌려주는 값은 그 시점의 재생용 URL(받았으면 로컬, 아니면 원격).
   */
  async fetchNow(remote: string, timeoutMs = FETCH_NOW_TIMEOUT_MS): Promise<string> {
    if (this.isCached(remote)) return this.playbackUrl(remote)
    this.pauseDraining()
    try {
      return await this.localUrl(remote, timeoutMs)
    } finally {
      this.resumeDraining()
    }
  }

  /**
   * 통화가 붙은 뒤, 이번 단계 클립을 뒤에서 한 편씩 계속 받아 둔다(iOS startDraining).
   * 이전 줄은 버린다(token 증가). 다 받으면 `onDone(seconds, bytes, total)` 을 한 번 부른다.
   */
  startDraining(remotes: string[], onDone?: DrainDone): void {
    this.drainToken += 1
    const token = this.drainToken
    this.drainStartedAt = performance.now()
    this.drainBytes = 0
    this.drainTotal = remotes.length
    this.drainDone = onDone ?? null
    this.parkedDrain = null
    void this.drain([...remotes], token)
  }

  /**
   * 돌고 있는 배경 줄 **뒤에** 붙인다. 줄이 없으면 새로 시작한다(iOS appendDraining).
   *
   * 연결 화면이 마감 안에 못 받은 것을 줄에 넘기고, 통화 화면이 나머지를 이 뒤에 붙인다.
   * `startDraining` 으로 갈아 끼우면 연결 화면이 남긴 것이 버려진다. 이미 줄에 있는 것은 다시 넣지 않고,
   * 받는 중이던 한 편은 새 줄이 그 완료를 기다렸다가(`fetchOne` 이 같은 약속을 돌려준다) 다음으로 간다.
   */
  appendDraining(remotes: string[], onDone?: DrainDone): void {
    const pending = this.parkedDrain?.remotes ?? this.drainPending
    const merged = [...new Set([...pending, ...remotes])].filter((url) => url.length > 0)
    const fresh = this.drainDone === null && pending.length === 0
    this.drainToken += 1
    const token = this.drainToken
    if (fresh) {
      this.drainStartedAt = performance.now()
      this.drainBytes = 0
    }
    this.drainTotal = merged.length
    if (onDone) this.drainDone = onDone
    this.parkedDrain = null
    void this.drain(merged, token)
  }

  /** 이 URL 들을 받던 중이면 끊는다. 연결을 취소할 때 연결 화면이 건 다운로드를 멈춘다. */
  cancel(remotes: string[]): void {
    for (const remote of remotes) this.inFlightControllers.get(remote)?.abort()
  }

  stopDraining(): void {
    this.drainToken += 1
    if (this.drainUrl) this.inFlightControllers.get(this.drainUrl)?.abort()
    this.drainUrl = null
    this.drainPending = []
    this.parkedDrain = null
    this.drainDone = null
  }

  /** 지금 화면에 뜰 클립을 받는 동안 배경 줄을 세운다. 겹쳐 불릴 수 있으므로 세어서 0 이 될 때만 다시 흐른다. */
  pauseDraining(): void {
    this.urgentCount += 1
  }

  resumeDraining(): void {
    this.urgentCount = Math.max(0, this.urgentCount - 1)
    if (this.urgentCount !== 0 || !this.parkedDrain) return
    const parked = this.parkedDrain
    this.parkedDrain = null
    if (parked.token !== this.drainToken) return
    void this.drain(parked.remotes, parked.token)
  }

  private async drain(remotes: string[], token: number): Promise<void> {
    while (remotes.length > 0) {
      if (token !== this.drainToken) return
      this.drainPending = [...remotes]
      if (this.urgentCount > 0) {
        // 급한 것이 끝나면 resumeDraining 이 여기서부터 잇는다.
        this.parkedDrain = { remotes, token }
        return
      }
      const remote = remotes.shift() as string
      if (this.isCached(remote)) continue
      this.drainUrl = remote
      await this.fetchOne(remote)
      if (this.drainUrl === remote) this.drainUrl = null
      const entry = this.entries.get(remote)
      if (entry) this.drainBytes += entry.size
    }
    if (token !== this.drainToken) return
    this.drainPending = []
    const done = this.drainDone
    this.drainDone = null
    done?.((performance.now() - this.drainStartedAt) / 1000, this.drainBytes, this.drainTotal)
  }

  private fetchOne(remote: string): Promise<void> {
    if (this.entries.has(remote)) return Promise.resolve()
    const running = this.inFlight.get(remote)
    if (running) return running

    const controller = new AbortController()
    this.inFlightControllers.set(remote, controller)
    const task = (async () => {
      try {
        const response = await fetch(remote, { signal: controller.signal })
        if (!response.ok) return
        const blob = await response.blob()
        // 받는 사이에 다른 경로로 들어왔을 수 있다.
        if (this.entries.has(remote)) return
        this.entries.set(remote, {
          objectUrl: URL.createObjectURL(blob),
          size: blob.size,
          lastUsed: performance.now(),
        })
        this.trim()
        this.notify()
      } catch {
        // 실패하면 캐시에 안 남는다 — playbackUrl 이 원격을 돌려줘 스트리밍으로 이어진다.
      } finally {
        this.inFlight.delete(remote)
        this.inFlightControllers.delete(remote)
      }
    })()

    this.inFlight.set(remote, task)
    return task
  }

  /**
   * 상한을 넘은 만큼 오래 안 본 것부터 버린다.
   *
   * 지금 재생 중인 objectURL 이 revoke 될 수 있지만, 이미 열린 `<video>` 는 계속
   * 재생된다(브라우저가 스트림을 붙들고 있다). 다음 재생부터 원격으로 떨어질 뿐이다.
   */
  private trim(): void {
    let total = 0
    for (const entry of this.entries.values()) total += entry.size
    if (total <= CAPACITY_BYTES) return

    const sorted = [...this.entries.entries()].sort((a, b) => a[1].lastUsed - b[1].lastUsed)
    for (const [key, entry] of sorted) {
      if (total <= CAPACITY_BYTES) break
      URL.revokeObjectURL(entry.objectUrl)
      this.entries.delete(key)
      total -= entry.size
    }
  }

  /** 전부 비운다. 통화를 완전히 떠날 때 부른다. */
  clear(): void {
    this.stopDraining()
    for (const controller of this.inFlightControllers.values()) controller.abort()
    for (const entry of this.entries.values()) URL.revokeObjectURL(entry.objectUrl)
    this.entries.clear()
    this.inFlight.clear()
    this.notify()
  }
}

/** 싱글턴 — 연결 화면이 받아 둔 것을 통화 화면이 그대로 쓴다. */
export const callMediaCache = new CallMediaCache()
