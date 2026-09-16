import { Component, type ReactNode } from 'react'
import './PageErrorBoundary.css'

/** lazy import나 렌더 오류가 전체 웹을 빈 화면으로 만들지 않게 한다. */
export class PageErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false }

  static getDerivedStateFromError() {
    return { failed: true }
  }

  render() {
    if (!this.state.failed) return this.props.children

    return (
      <section className="page-error" role="alert">
        <h1>화면을 불러오지 못했어요</h1>
        <p>인터넷 연결을 확인한 뒤 다시 시도해 주세요.</p>
        <button className="page-error__retry" onClick={() => window.location.reload()}>
          다시 불러오기
        </button>
        <a href="/home">홈으로 이동</a>
      </section>
    )
  }
}
