import { useEffect, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { termsApi, type TermsApiDocument } from '../api/termsApi'
import { useLocale } from '../i18n/LocaleProvider'
import { getLocale, type AppLocale } from '../i18n/locale'
import './AccountDeletionPage.css'

const SUPPORTED: AppLocale[] = ['ko-KR', 'en-US', 'ja-JP', 'hi-IN', 'es-ES']

/**
 * 공개 약관 페이지(`/terms`·`/privacy`) — Google Play 의 서비스 약관·개인정보처리방침 URL 용.
 * **로그인 없이** 열려야 하므로 AuthGate 바깥 공개 경로다(계정 삭제 안내와 같다).
 *
 * 본문은 앱 동의 화면과 같은 서버 문서(`GET /api/v1/terms`)를 그대로 보여 준다. 그래서 약관을 고쳐 게시하면
 * 이 주소도 따라 바뀐다 — 예전 깃허브 정적 페이지처럼 낡은 판이 남지 않는다. `?lang=en-US` 로 언어를 고른다.
 */
export default function LegalDocumentPage({ docKey, titleKey }: { docKey: string; titleKey: string }) {
  const { t } = useLocale()
  const [params] = useSearchParams()
  const requested = params.get('lang') as AppLocale | null
  const locale = requested && SUPPORTED.includes(requested) ? requested : getLocale()
  const [doc, setDoc] = useState<TermsApiDocument | null | 'error'>(null)

  useEffect(() => {
    let alive = true
    termsApi
      .fetch(locale)
      .then((response) => {
        if (!alive) return
        setDoc(response.documents.find((d) => d.doc_key === docKey) ?? 'error')
      })
      .catch(() => alive && setDoc('error'))
    return () => {
      alive = false
    }
  }, [docKey, locale])

  useEffect(() => {
    const previous = document.title
    document.title = `핑 PING - ${t(titleKey)}`
    return () => {
      document.title = previous
    }
  }, [t, titleKey])

  // 본문은 빈 줄로 문단을 나눈 글이다. `## ` 로 시작하는 줄은 소제목으로 그린다.
  const blocks = doc && doc !== 'error' ? doc.body.split(/\n{2,}/) : []
  return (
    <main className="account-deletion" lang={locale}>
      <article className="account-deletion__card">
        <header className="account-deletion__head">
          <p className="account-deletion__app">핑 PING</p>
          <h1>{doc && doc !== 'error' ? doc.title : t(titleKey)}</h1>
          {doc && doc !== 'error' && <p className="account-deletion__lead">v{doc.version}</p>}
        </header>
        <section>
          {doc === null && <p>…</p>}
          {doc === 'error' && <p>{t('terms.unavailable', { title: t(titleKey) })}</p>}
          {blocks.map((block, index) =>
            block.startsWith('## ') ? (
              <h2 key={index}>{block.slice(3)}</h2>
            ) : (
              <p key={index} style={{ whiteSpace: 'pre-line' }}>{block}</p>
            ),
          )}
        </section>
      </article>
    </main>
  )
}
