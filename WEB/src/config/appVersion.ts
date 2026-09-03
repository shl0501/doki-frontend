/**
 * 웹 빌드 버전 — iOS `CFBundleShortVersionString` 대응.
 *
 * `vite.config.ts` 의 `define` 이 package.json 의 version 을 빌드 시점에 심는다.
 * 강제 업데이트 게이트(`web.min_version`)가 이 값과 비교한다. 배포마다 package.json 버전을 올린다.
 */
export const APP_VERSION: string = typeof __APP_VERSION__ === 'string' ? __APP_VERSION__ : '0.0.0'
