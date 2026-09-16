#!/usr/bin/env node

/**
 * iOS와 웹이 공유하는 API 계약의 배포 상태를 빠르게 확인한다.
 *
 * 사용 예:
 *   npm run check:backend -- http://127.0.0.1:8000 http://127.0.0.1:8090
 *   npm run check:backend -- https://dev.dokilabs.com https://dev.dokilabs.com/gateway
 *   npm run check:backend -- https://shl0501.store https://shl0501.store/gateway
 *
 * 첫 번째 인자는 API origin, 두 번째는 gateway base URL이다. 게스트 세션 하나를 발급하지만
 * 대화·통화·좋아요처럼 사용자 데이터를 바꾸는 요청은 하지 않는다. 토큰 값도 출력하지 않는다.
 */

const apiBase = trim(process.argv[2] ?? 'http://127.0.0.1:8000')
const gatewayBase = trim(process.argv[3] ?? 'http://127.0.0.1:8090')
const timeoutMs = 15_000

function trim(value) {
  return value.endsWith('/') ? value.slice(0, -1) : value
}

async function request(label, url, options = {}) {
  const response = await fetch(url, {
    ...options,
    signal: AbortSignal.timeout(timeoutMs),
  })
  const contentType = response.headers.get('content-type') ?? ''
  if (!response.ok) {
    const body = (await response.text()).slice(0, 300)
    throw new Error(`${label}: HTTP ${response.status} ${body}`)
  }
  if (!contentType.includes('application/json')) {
    throw new Error(`${label}: JSON 대신 ${contentType || 'content-type 없음'} 응답`)
  }
  const body = await response.json()
  console.log(`✓ ${label} (${response.status})`)
  return body
}

function bearer(token) {
  return { Authorization: `Bearer ${token}` }
}

async function main() {
  const explore = await request('탐색', `${apiBase}/api/v1/explore?limit=1`)
  const characterId = explore?.characters?.[0]?.id
  if (characterId === undefined || characterId === null) {
    throw new Error('탐색: 검증할 캐릭터가 없다')
  }

  await Promise.all([
    request('쇼츠', `${apiBase}/api/v1/shorts?limit=1`),
    request('캐릭터 프로필', `${apiBase}/api/v1/characters/${characterId}`),
    request('캐릭터 갤러리', `${apiBase}/api/v1/characters/${characterId}/gallery?limit=1`),
    request('통화 클립', `${apiBase}/api/v1/characters/${characterId}/call-clips`),
    request('특수 행동 클립', `${apiBase}/api/v1/characters/${characterId}/special-clips`),
    request('약관', `${apiBase}/api/v1/terms`),
    request('앱 설정', `${apiBase}/api/v1/app/config`),
    request('공지', `${apiBase}/api/v1/notices`),
    request('게이트웨이 상태', `${gatewayBase}/api/health`),
    request('WebRTC 설정', `${gatewayBase}/api/config`),
  ])

  const session = await request('게스트 세션', `${apiBase}/api/v1/auth/guest`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: '{}',
  })
  if (typeof session?.access_token !== 'string' || typeof session?.refresh_token !== 'string') {
    throw new Error('게스트 세션: access_token/refresh_token 응답이 없다')
  }

  const headers = bearer(session.access_token)
  await Promise.all([
    request('내 정보', `${apiBase}/api/v1/members/me`, { headers }),
    request('대화 목록', `${apiBase}/api/v1/conversations`, { headers }),
    request('팔로잉', `${apiBase}/api/v1/members/me/following`, { headers }),
    request('쇼츠 좋아요', `${apiBase}/api/v1/members/me/likes/shorts`, { headers }),
    request('갤러리 좋아요', `${apiBase}/api/v1/members/me/likes/gallery`, { headers }),
    request('동의 상태', `${apiBase}/api/v1/members/me/consent`, { headers }),
    request('차단 목록', `${apiBase}/api/v1/members/me/blocks`, { headers }),
  ])

  console.log(`\n계약 확인 완료: ${apiBase}`)
}

main().catch((error) => {
  console.error(`✗ ${error instanceof Error ? error.message : String(error)}`)
  process.exitCode = 1
})
