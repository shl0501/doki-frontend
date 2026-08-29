import { useNavigate, useSearchParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import './SearchPage.css'

/**
 * 검색 결과. iOS `SearchResultsView` 대응.
 *
 * 서버에 검색 API 가 없어 결과는 항상 비어 있다. iOS 도 같은 상태이며,
 * 못 찾았을 때 목데이터를 결과인 척 내놓지 않는다.
 */
export default function SearchResultsPage() {
  const navigate = useNavigate()
  const [searchParams] = useSearchParams()
  const query = searchParams.get('q') ?? ''

  return (
    <div className="search">
      <div className="search__bar-row search__bar-row--result">
        <button type="button" className="search__back" aria-label="뒤로" onClick={() => navigate(-1)}>
          <Icon name="chevron_left" size={20} bold />
        </button>
        <div className="search__field">
          <Icon name="search" size={16} color="var(--secondary-text)" />
          <span className="search__query truncate">{query}</span>
          <button type="button" aria-label="검색 닫기" onClick={() => navigate(-1)}>
            <Icon name="close" size={13} bold color="var(--secondary-text)" />
          </button>
        </div>
      </div>

      <p className="search__no-result">
        검색은 아직 준비 중이에요
        <br />
        탐색 탭에서 캐릭터를 둘러보세요
      </p>
    </div>
  )
}
