import { Component, type ReactNode } from 'react'
import { getLocale, translate } from '../i18n/locale'
import './PageErrorBoundary.css'

/** lazy import나 렌더 오류가 전체 웹을 빈 화면으로 만들지 않게 한다. */
export class PageErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false }

  static getDerivedStateFromError() {
    return { failed: true }
  }

  render() {
    if (!this.state.failed) return this.props.children
    const t = (key: string) => translate(getLocale(), key)

    return (
      <section className="page-error" role="alert">
        <h1>{t('error.pageTitle')}</h1>
        <p>{t('error.pageMessage')}</p>
        <button className="page-error__retry" onClick={() => window.location.reload()}>
          {t('common.reload')}
        </button>
        <a href="/home">{t('error.goHome')}</a>
      </section>
    )
  }
}
