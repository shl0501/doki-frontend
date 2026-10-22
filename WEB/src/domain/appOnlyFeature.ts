/**
 * 웹에서는 쓰지 않고 앱에서만 여는 기능(2026-10-07): 텍스트 채팅 · 모닝콜.
 *
 * 웹의 진입점(프로필 채팅 버튼, 대화 기록, MY 모닝콜 카드)은 눌러도 기능을 열지 않고
 * 홈의 앱 사전신청 창으로 보낸다. 어디서 왔는지는 `/home?preregister=<기능>` 으로 넘기고,
 * 홈은 그 값을 보고 창 위에 "앱에서 쓸 수 있어요" 안내를 얹는다.
 */
export type AppOnlyFeature = 'chat' | 'morning_call'

/** 홈이 읽는 쿼리 이름. */
export const APP_ONLY_PARAM = 'preregister'

/** 사전신청 창 위의 안내(i18n 키). */
export const APP_ONLY_NOTICE = 'app.appOnlyNotice'

/** 이 모듈의 화면 문구 키 전부 — 커버리지 테스트가 펼친다. */
export const APP_ONLY_KEYS: readonly string[] = [APP_ONLY_NOTICE]

/** 이 기능 진입점을 눌렀을 때 갈 곳 — 홈의 사전신청 창. */
export function appOnlyPreregisterPath(feature: AppOnlyFeature): string {
  return `/home?${APP_ONLY_PARAM}=${feature}`
}

/** 주소의 쿼리에서 어느 기능 때문에 왔는지 읽는다. 모르는 값이면 null(안내 없이 그냥 홈). */
export function appOnlyFeatureFrom(search: string): AppOnlyFeature | null {
  const value = new URLSearchParams(search).get(APP_ONLY_PARAM)
  return value === 'chat' || value === 'morning_call' ? value : null
}
