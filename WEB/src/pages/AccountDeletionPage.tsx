import { Fragment, useEffect, type ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { systemApi } from '../api/systemApi'
import { useLocale } from '../i18n/LocaleProvider'
import './AccountDeletionPage.css'

/**
 * 사전 값의 `{id}` 자리에 굵은 글씨·링크 같은 요소를 끼운다. `t` 는 문자열만 돌려주고, params 를 안 넘기면
 * 토큰을 그대로 남기므로 그 자리를 여기서 바꾼다. 어순은 언어마다 사전 값이 정한다.
 */
function rich(text: string, parts: Record<string, ReactNode>): ReactNode[] {
  return text.split(/\{(\w+)\}/).map((piece, index) =>
    index % 2 === 1 ? <Fragment key={index}>{parts[piece] ?? `{${piece}}`}</Fragment> : piece,
  )
}

/**
 * 계정·데이터 삭제 안내 — Google Play "계정 삭제 URL" 요건. **로그인 없이** 열려야 하므로 AuthGate 바깥 공개 경로다.
 *
 * 내용은 서버 동작과 맞춘다(api-svc `DELETE /api/v1/members/me` → services/member/delete.py):
 * 회원과 서비스 데이터는 즉시 삭제, 결제 원장은 회원과의 연결만 끊어 전자상거래법 보존기간 동안 분리 보관,
 * 이벤트 로그는 삭제. 보존기간은 개인정보처리방침(legal/documents_v2.py)의 5년·5년·3년 그대로.
 * 메뉴 경로는 iOS·Android·웹 모두 MY → 오른쪽 위 설정(톱니바퀴) → 계정 설정 → 회원 탈퇴.
 * 본문은 화면 언어(`account.deletion.*`)로 그리고, 메뉴 이름은 앱 화면과 같은 키를 쓴다.
 * 스토어 심사자가 읽으므로 맨 아래 짧은 영어 요약은 언어 설정과 무관하게 그대로 둔다.
 * 메일 제목·본문 틀은 고객지원 담당자가 받는 글이라 한·영 병기 그대로 둔다.
 */
export default function AccountDeletionPage() {
  const { t } = useLocale()
  const email = systemApi.fallbackSupportEmail
  const mailto = `mailto:${email}?subject=${encodeURIComponent('[핑 PING] 계정 삭제 요청 / Account deletion request')}&body=${encodeURIComponent(
    '가입한 로그인 방식(카카오/구글/애플):\n가입 이메일 또는 닉네임:\n삭제 요청 내용:\n\nSign-in method (Kakao/Google/Apple):\nAccount email or nickname:\nRequest:\n',
  )}`
  const menu = {
    my: <b>{t('nav.my')}</b>,
    settings: <b>{t('common.settings')}</b>,
    account: <b>{t('settings.account')}</b>,
    delete: <b>{t('account.delete')}</b>,
    confirm: <b>{t('account.deleteAction')}</b>,
  }

  useEffect(() => {
    const previous = document.title
    document.title = t('account.deletion.documentTitle')
    return () => { document.title = previous }
  }, [t])

  return (
    <main className="account-deletion">
      <article className="account-deletion__card">
        <header className="account-deletion__head">
          <p className="account-deletion__app">핑 PING</p>
          <h1>{t('account.deletion.title')}</h1>
          <p className="account-deletion__lead">{t('account.deletion.lead')}</p>
        </header>

        <section aria-labelledby="ad-app">
          <h2 id="ad-app">{t('account.deletion.appHeading')}</h2>
          <ol className="account-deletion__steps">
            <li>{t('account.deletion.appStep1')}</li>
            <li>{rich(t('account.deletion.appStep2'), menu)}</li>
            <li>{rich(t('account.deletion.appStep3'), menu)}</li>
            <li>{rich(t('account.deletion.appStep4'), menu)}</li>
          </ol>
          <p className="account-deletion__note">{t('account.deletion.appNote')}</p>
        </section>

        <section aria-labelledby="ad-web">
          <h2 id="ad-web">{t('account.deletion.webHeading')}</h2>
          <p>
            {rich(t('account.deletion.webBody'), {
              ...menu,
              path: <Link to="/my/settings">{t('nav.my')} → {t('common.settings')}</Link>,
            })}
          </p>
        </section>

        <section aria-labelledby="ad-mail">
          <h2 id="ad-mail">{t('account.deletion.mailHeading')}</h2>
          <p>{t('account.deletion.mailBody')}</p>
          <a className="account-deletion__mail" href={mailto}>{email}</a>
        </section>

        <section aria-labelledby="ad-what">
          <h2 id="ad-what">{t('account.deletion.whatHeading')}</h2>
          <ul>
            <li>{t('account.deletion.whatProfile')}</li>
            <li>{t('account.deletion.whatHistory')}</li>
            <li>{t('account.deletion.whatLists')}</li>
            <li>{t('account.deletion.whatLogs')}</li>
          </ul>
        </section>

        <section aria-labelledby="ad-keep">
          <h2 id="ad-keep">{t('account.deletion.keepHeading')}</h2>
          <p>{t('account.deletion.keepBody')}</p>
          <ul>
            <li>{t('account.deletion.keepContracts')}</li>
            <li>{t('account.deletion.keepPayments')}</li>
            <li>{t('account.deletion.keepDisputes')}</li>
          </ul>
          <p className="account-deletion__note">{t('account.deletion.keepAiNote')}</p>
          <p className="account-deletion__note">{t('account.deletion.keepBackupNote')}</p>
        </section>

        <section className="account-deletion__en" lang="en" aria-labelledby="ad-en">
          <h2 id="ad-en">English summary</h2>
          <p>You can delete your <b>핑 PING</b> account (operated by DokiLabs) and its data at any time.</p>
          <ul>
            <li><b>In the app (Android/iOS):</b> MY tab → Settings (gear icon, top right) → Account settings → Delete account (회원 탈퇴) → confirm.</li>
            <li><b>On the web:</b> sign in, then go to <Link to="/my/settings">MY → Settings</Link> → Account settings → Delete account.</li>
            <li><b>Without signing in:</b> email <a href={mailto}>{email}</a> with your sign-in method (Kakao/Google/Apple) and account email or nickname. We verify the request and delete the account without delay.</li>
          </ul>
          <p>
            <b>Deleted:</b> profile and sign-in identifiers, chat and call history shown in the app, relationship/stage progress,
            follows, likes, blocks, remaining credits, identity/age verification results and usage logs.
          </p>
          <p>
            <b>Retained:</b> as required by Korea&apos;s Act on Consumer Protection in Electronic Commerce, payment and contract
            records (5 years) and complaint/dispute records (3 years) are kept separately, unlinked from the deleted account,
            and destroyed when the period ends. Conversation-processing records kept by our AI response server (dialogue text and voice
            transcripts) are not yet removed automatically on account deletion; email us and we will delete them as well.
          </p>
        </section>

        <footer className="account-deletion__foot">{t('account.deletion.footer', { email })}</footer>
      </article>
    </main>
  )
}
