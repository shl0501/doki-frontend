import './WebClosedPage.css'

/**
 * 웹사이트 접속 중단 안내(`WEB_CLOSED`). 게이트 바깥이라 서버 설정·언어 설정을 읽지 않는다 —
 * 그래서 문구를 한국어·영어로 함께 적는다.
 */
export default function WebClosedPage() {
  return (
    <main className="web-closed">
      <strong className="web-closed__title">웹 서비스를 잠시 닫았어요</strong>
      <p className="web-closed__body">
        핑 PING 은 앱에서 이용해 주세요.
        <br />
        The PING website is currently closed. Please use the app.
      </p>
    </main>
  )
}
