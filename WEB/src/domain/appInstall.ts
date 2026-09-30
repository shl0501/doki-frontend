/**
 * 웹을 홈 화면에 설치할 수 있는지 판정한다(PWA).
 *
 * 브라우저마다 길이 다르다.
 *
 * - Chrome·Edge·삼성 인터넷: 브라우저가 "설치할 수 있다"는 신호를 주고, 버튼을 눌렀을 때
 *   그 신호로 설치 창을 띄운다.
 * - iPhone·iPad 의 Safari: 신호도 설치 창도 없다. 공유 메뉴의 "홈 화면에 추가"를 사람이
 *   직접 눌러야 한다.
 * - 카카오톡·인스타그램 같은 앱 안 브라우저: 설치할 수 없다. 바깥 브라우저로 열어야 한다.
 */

export type InstallPath =
  /** 이미 설치한 앱 안에서 보고 있다. */
  | 'installed'
  /** 버튼을 누르면 브라우저의 설치 창을 띄울 수 있다. */
  | 'prompt'
  /** iPhone·iPad Safari. 공유 메뉴에서 직접 추가해야 한다. */
  | 'ios-manual'
  /** 앱 안 브라우저. Safari 나 Chrome 으로 열어야 한다. */
  | 'in-app-browser'
  /** 설치 신호를 주지 않는 브라우저이거나 아직 신호가 오지 않았다. */
  | 'unsupported'

export interface InstallEnvironment {
  userAgent: string
  /** iPadOS 는 Mac 으로 자기를 소개한다. 터치 지점 수로 가른다. */
  maxTouchPoints: number
  standalone: boolean
  promptAvailable: boolean
}

const IN_APP_BROWSER = /KAKAOTALK|Instagram|FBAN|FBAV|FB_IAB|NAVER\(inapp|Line\/|DaumApps|everytimeApp/i

export function isIos(environment: Pick<InstallEnvironment, 'userAgent' | 'maxTouchPoints'>): boolean {
  if (/iPhone|iPad|iPod/i.test(environment.userAgent)) return true
  return /Macintosh/i.test(environment.userAgent) && environment.maxTouchPoints > 1
}

export function installPath(environment: InstallEnvironment): InstallPath {
  if (environment.standalone) return 'installed'
  if (environment.promptAvailable) return 'prompt'
  if (IN_APP_BROWSER.test(environment.userAgent)) return 'in-app-browser'
  if (isIos(environment)) {
    // iOS 의 Chrome·Firefox 도 공유 메뉴로 홈 화면에 추가할 수 있다(iOS 16.4 이상).
    return 'ios-manual'
  }
  return 'unsupported'
}
