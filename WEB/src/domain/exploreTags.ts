import type { ExploreCharacter } from '../api/types'

/**
 * 탐색 카드에 붙일 해시태그. iOS `ExploreCharacter.displayTags` 이식.
 *
 * 서버 tags 가 있으면 그걸 쓰고, 비어 있으면 취미(hobby)에서 뽑는다.
 * 서버가 tags 를 채우기 시작하면 그쪽이 우선이므로 이 폴백은 자연히 잠든다.
 */

const PARTICLES = ['으로', '에서', '이랑', '하고', '로', '랑', '와', '과', '의', '에']
const VERBISH = ['하기', '가기', '찍기', '쓰기', '보기', '타기', '듣기', '만들기', '보러', '먹기']

/**
 * 구절에서 태그로 쓸 단어 하나를 고른다.
 *
 * 규칙은 단순하다: 어절 중 가장 긴 것을 고르고, 흔한 조사가 붙어 있으면 벗긴다.
 * "야구장 직관" → "야구장", "뮤지컬 보러 가기" → "뮤지컬".
 * 형태소 분석기가 아니라서 틀릴 수 있지만, 서버 tags 가 채워질 때까지의 자리채움이다.
 */
function keyword(phrase: string): string | null {
  const words = phrase.split(' ').filter((word) => word.length > 0)
  if (words.length === 0) return null

  const stripped = words.map((word) => {
    for (const particle of PARTICLES) {
      if (word.endsWith(particle) && word.length > particle.length + 1) {
        return word.slice(0, word.length - particle.length)
      }
    }
    return word
  })

  // '보러', '가기', '찍기' 같은 동사 어간은 태그감이 아니다.
  const candidates = stripped.filter((word) => !VERBISH.some((verb) => word.endsWith(verb)))
  const pool = candidates.length > 0 ? candidates : stripped

  // 명사가 대개 가장 길고 앞쪽에 온다 — 같은 길이면 앞의 것을 고른다.
  let best: string | null = null
  for (const word of pool) {
    if (best === null || word.length > best.length) best = word
  }
  return best
}

export function displayTags(character: ExploreCharacter): string[] {
  const tags = character.tags ?? []
  if (tags.length > 0) return tags.slice(0, 4)

  const hobby = character.hobby
  if (!hobby || hobby.length === 0) return []

  return hobby
    .split(',')
    .map((phrase) => keyword(phrase.trim()))
    .filter((word): word is string => word !== null && word.length > 0)
    .slice(0, 4)
}

/**
 * 탐색 노출 순서. 서버는 id 오름차순으로 주는데 노출 순서는 따로 정한다.
 * 이서연(2) → 이하은(5) → 서지안(8). 목록에 없는 캐릭터는 뒤에 id 순으로 붙는다.
 */
export function orderExplore(
  items: ExploreCharacter[],
  preferredOrder: number[],
): ExploreCharacter[] {
  const rank = (id: number) => {
    const index = preferredOrder.indexOf(id)
    return index >= 0 ? index : preferredOrder.length + id
  }
  return [...items].sort((a, b) => rank(a.id) - rank(b.id))
}
