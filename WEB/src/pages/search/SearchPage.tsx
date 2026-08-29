import { useCallback, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { initialRecents } from '../../config/sampleData'
import './SearchPage.css'

const RECENTS_KEY = 'dokilabs.searchRecents'

function readRecents(): string[] {
  try {
    const raw = window.localStorage.getItem(RECENTS_KEY)
    if (!raw) return initialRecents
    const parsed = JSON.parse(raw) as unknown
    return Array.isArray(parsed) ? (parsed as string[]) : initialRecents
  } catch {
    return initialRecents
  }
}

function writeRecents(values: string[]): void {
  try {
    window.localStorage.setItem(RECENTS_KEY, JSON.stringify(values))
  } catch {
    /* 저장 실패는 세션 안에서만 유지된다 */
  }
}

/**
 * 검색. iOS `SearchView` 대응.
 *
 * **검색 API 가 아직 없다.** 그래서 이 화면이 하는 일은 최근검색어를 관리하는 것뿐이고,
 * 결과 화면도 빈 목록을 낸다. 목데이터를 결과인 척 내놓지 않는 것이 iOS 의 결정이었고
 * 여기서도 지킨다 — 있는 척하면 서버가 붙는 날 아무도 눈치채지 못한다.
 */
export default function SearchPage() {
  const navigate = useNavigate()
  const [query, setQuery] = useState('')
  const [recents, setRecents] = useState<string[]>(readRecents)

  const submit = useCallback(
    (term: string) => {
      const trimmed = term.trim()
      if (trimmed.length === 0) return
      const next = [trimmed, ...recents.filter((item) => item !== trimmed)].slice(0, 10)
      setRecents(next)
      writeRecents(next)
      navigate(`/search/results?q=${encodeURIComponent(trimmed)}`)
    },
    [navigate, recents],
  )

  const remove = (term: string) => {
    const next = recents.filter((item) => item !== term)
    setRecents(next)
    writeRecents(next)
  }

  return (
    <div className="search">
      <div className="search__bar-row">
        <button type="button" className="search__back" aria-label="뒤로" onClick={() => navigate(-1)}>
          <Icon name="chevron_left" size={20} bold />
        </button>
        <div className="search__field">
          <Icon name="search" size={16} color="var(--secondary-text)" />
          <input
            value={query}
            placeholder="캐릭터 이름, 세계관, 키워드"
            onChange={(event) => setQuery(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.nativeEvent.isComposing) submit(query)
            }}
          />
          {query.length > 0 && (
            <button type="button" aria-label="지우기" onClick={() => setQuery('')}>
              <Icon name="close" size={13} bold color="var(--secondary-text)" />
            </button>
          )}
        </div>
      </div>

      {recents.length > 0 && (
        <div className="search__recents">
          <h2>최근검색어</h2>
          {recents.map((term) => (
            <div key={term} className="search__recent">
              <button type="button" className="search__recent-term" onClick={() => submit(term)}>
                {term}
              </button>
              <button type="button" aria-label={`${term} 삭제`} onClick={() => remove(term)}>
                <Icon name="close" size={12} bold color="var(--secondary-text)" />
              </button>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
