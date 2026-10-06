import { useEffect } from 'react'
import { Link } from 'react-router-dom'
import { systemApi } from '../api/systemApi'
import './AccountDeletionPage.css'

/**
 * 계정·데이터 삭제 안내 — Google Play "계정 삭제 URL" 요건. **로그인 없이** 열려야 하므로 AuthGate 바깥 공개 경로다.
 *
 * 내용은 서버 동작과 맞춘다(api-svc `DELETE /api/v1/members/me` → services/member/delete.py):
 * 회원과 서비스 데이터는 즉시 삭제, 결제 원장은 회원과의 연결만 끊어 전자상거래법 보존기간 동안 분리 보관,
 * 이벤트 로그는 삭제. 보존기간은 개인정보처리방침(legal/documents_v2.py)의 5년·5년·3년 그대로.
 * 메뉴 경로는 iOS·Android·웹 모두 MY → 오른쪽 위 설정(톱니바퀴) → 계정 설정 → 회원 탈퇴.
 * 스토어 심사자가 읽으므로 한국어 본문 뒤에 짧은 영어 요약을 둔다(언어 설정과 무관하게 둘 다 보인다).
 */
export default function AccountDeletionPage() {
  const email = systemApi.fallbackSupportEmail
  const mailto = `mailto:${email}?subject=${encodeURIComponent('[핑 PING] 계정 삭제 요청 / Account deletion request')}&body=${encodeURIComponent(
    '가입한 로그인 방식(카카오/구글/애플):\n가입 이메일 또는 닉네임:\n삭제 요청 내용:\n\nSign-in method (Kakao/Google/Apple):\nAccount email or nickname:\nRequest:\n',
  )}`

  useEffect(() => {
    const previous = document.title
    document.title = '핑 PING - 계정 삭제 안내 · Account deletion'
    return () => { document.title = previous }
  }, [])

  return (
    <main className="account-deletion">
      <article className="account-deletion__card">
        <header className="account-deletion__head">
          <p className="account-deletion__app">핑 PING</p>
          <h1>계정 및 데이터 삭제 안내</h1>
          <p className="account-deletion__lead">
            핑 PING(운영: 도키랩스) 계정과 관련 데이터는 앱이나 웹에서 직접 삭제할 수 있고,
            로그인할 수 없다면 이메일로 삭제를 요청할 수 있습니다.
          </p>
        </header>

        <section aria-labelledby="ad-app">
          <h2 id="ad-app">1. 앱에서 삭제하기 (Android · iOS)</h2>
          <ol className="account-deletion__steps">
            <li>핑 PING 앱에 로그인합니다.</li>
            <li>아래 탭에서 <b>MY</b>를 누릅니다.</li>
            <li>오른쪽 위 <b>설정</b>(톱니바퀴)을 누릅니다.</li>
            <li><b>계정 설정</b> → <b>회원 탈퇴</b>를 누르고, 확인 창에서 <b>탈퇴하기</b>를 누릅니다.</li>
          </ol>
          <p className="account-deletion__note">탈퇴하면 그 즉시 삭제가 진행되며 되돌릴 수 없습니다.</p>
        </section>

        <section aria-labelledby="ad-web">
          <h2 id="ad-web">2. 웹에서 삭제하기</h2>
          <p>
            웹에 로그인한 뒤 <Link to="/my/settings">MY → 설정</Link> → <b>계정 설정</b> → <b>회원 탈퇴</b>에서
            같은 방법으로 삭제할 수 있습니다.
          </p>
        </section>

        <section aria-labelledby="ad-mail">
          <h2 id="ad-mail">3. 로그인 없이 삭제 요청하기</h2>
          <p>
            앱을 지웠거나 로그인할 수 없다면 아래 주소로 메일을 보내 주세요. 가입할 때 쓴 로그인 방식(카카오·구글·애플)과
            가입 이메일 또는 닉네임을 적어 주시면 본인 확인 후 지체 없이 삭제하고 결과를 회신합니다.
          </p>
          <a className="account-deletion__mail" href={mailto}>{email}</a>
        </section>

        <section aria-labelledby="ad-what">
          <h2 id="ad-what">삭제되는 정보</h2>
          <ul>
            <li>회원 정보: 소셜 로그인 식별자, 이메일, 닉네임, 생년월일, 성별, 언어 설정</li>
            <li>앱에 보이는 대화·통화 기록, 친밀도·관계 단계·스테이지 진행 상황</li>
            <li>팔로우·좋아요·차단 목록, 알림 설정, 남은 크레딧</li>
            <li>본인·성인 인증 결과, 앱 이용 기록(이벤트 로그)</li>
          </ul>
        </section>

        <section aria-labelledby="ad-keep">
          <h2 id="ad-keep">법령에 따라 보관되는 정보</h2>
          <p>
            「전자상거래 등에서의 소비자보호에 관한 법률」에 따라 아래 거래 기록은 회원 정보와의 연결을 끊고
            다른 정보와 분리해 보관한 뒤, 기간이 지나면 파기합니다.
          </p>
          <ul>
            <li>계약 또는 청약철회 등에 관한 기록: 5년</li>
            <li>대금 결제와 재화 등의 공급에 관한 기록(주문번호·금액·결제사 거래번호 등): 5년</li>
            <li>소비자의 불만 또는 분쟁 처리에 관한 기록: 3년</li>
          </ul>
          <p className="account-deletion__note">
            AI 응답을 만드는 서버에 남은 대화 처리 기록(대화문·음성 전사문)은 지금은 탈퇴와 함께 자동으로 지워지지 않습니다.
            위 이메일로 요청하시면 함께 삭제합니다.
          </p>
          <p className="account-deletion__note">
            운영 백업에 남은 사본은 복구 목적으로만 쓰이며 정해진 주기에 따라 덮어써지거나 삭제됩니다.
          </p>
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

        <footer className="account-deletion__foot">도키랩스 · 고객지원 {email}</footer>
      </article>
    </main>
  )
}
