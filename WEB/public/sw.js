/*
 * 핑 PING 서비스 워커.
 *
 * 하는 일은 하나다 — 화면을 열려는데 인터넷이 끊겨 있으면 안내 화면을 보여 준다.
 *
 * 앱 코드(JS·CSS)와 API 응답은 담아 두지 않는다. 담아 두면 새로 배포해도 설치한 사람은
 * 옛 화면을 계속 보게 되고, 통화·결제처럼 서버와 말이 맞아야 하는 기능이 조용히 어긋난다.
 * 빌드 파일은 이름에 해시가 붙어 있어 브라우저 캐시만으로 충분하다.
 */
const CACHE = 'ping-offline-v1'
const OFFLINE_URL = '/offline.html'
const PRECACHE = [OFFLINE_URL, '/pwa/icon-192.png']

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      // cache: 'reload' — 브라우저 캐시에 남은 옛 안내 화면을 집지 않는다.
      .then((cache) => cache.addAll(PRECACHE.map((url) => new Request(url, { cache: 'reload' }))))
      .then(() => self.skipWaiting()),
  )
})

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
      .then(() => self.clients.claim()),
  )
})

self.addEventListener('fetch', (event) => {
  const { request } = event
  if (request.method !== 'GET') return

  // 안내 화면이 쓰는 그림. 끊겼을 때만 담아 둔 것을 준다.
  const url = new URL(request.url)
  if (url.origin === self.location.origin && PRECACHE.includes(url.pathname) && request.mode !== 'navigate') {
    event.respondWith(
      fetch(request).catch(async () => (await caches.match(url.pathname)) ?? Response.error()),
    )
    return
  }

  // 그 밖에는 화면 이동만 본다. 나머지 요청은 건드리지 않고 브라우저에 맡긴다.
  if (request.mode !== 'navigate') return
  event.respondWith(
    fetch(request).catch(async () => {
      const cache = await caches.open(CACHE)
      return (await cache.match(OFFLINE_URL)) ?? Response.error()
    }),
  )
})
