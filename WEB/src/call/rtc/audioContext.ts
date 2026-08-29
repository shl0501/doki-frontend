/**
 * AudioContext 하나를 앱 전체가 공유한다.
 *
 * **반드시 사용자 제스처 안에서 만들어야 한다.** 브라우저는 클릭 없이 생성된
 * AudioContext 를 `suspended` 로 두고, 그 상태에서는 WebAudio 그래프가 아무 소리도
 * 내지 않는다. 그래서 통화 시작 CTA(단계 선택 화면)에서 `ensureAudioContext()` 를
 * 부르고, 통화 화면은 이미 만들어진 것을 받아 쓴다.
 *
 * 컨텍스트를 통화마다 새로 만들지 않는 이유는 브라우저가 동시에 열 수 있는 개수에
 * 한계가 있어서다(크롬 6개). 통화를 몇 번 오가면 그 한계에 걸린다.
 */

let context: AudioContext | null = null

export function ensureAudioContext(): AudioContext {
  if (!context || context.state === 'closed') {
    context = new AudioContext({ latencyHint: 'interactive' })
  }
  if (context.state === 'suspended') {
    void context.resume()
  }
  return context
}

/** 이미 만들어져 있으면 준다. 없으면 null — 제스처 밖에서는 만들지 않는다. */
export function peekAudioContext(): AudioContext | null {
  return context && context.state !== 'closed' ? context : null
}
