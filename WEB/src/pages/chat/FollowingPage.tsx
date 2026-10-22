import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { ScreenHeader } from '../../components/ScreenHeader'
import { followApi } from '../../api/followApi'
import type { FollowRow } from '../../api/types'
import { useLocale } from '../../i18n/LocaleProvider'
import './FollowingPage.css'

/**
 * 팔로우한 캐릭터 전체 목록. iOS `FollowingListView` 대응.
 *
 * iOS 헤더의 '검색' 버튼은 동작이 없는 자리표시라 옮기지 않았다 —
 * 검색 API 자체가 없어서(SearchResultsView 도 빈 목록) 눌러도 갈 곳이 없다.
 */
export default function FollowingPage() {
  const { t } = useLocale()
  const navigate = useNavigate()
  const [rows, setRows] = useState<FollowRow[]>([])
  const [loaded, setLoaded] = useState(false)

  useEffect(() => {
    const controller = new AbortController()
    void followApi
      .following(controller.signal)
      .then(setRows)
      .catch(() => setRows([]))
      .finally(() => setLoaded(true))
    return () => controller.abort()
  }, [])

  return (
    <div className="following">
      {/* MY 의 "관심있는 캐릭터"에서 들어오는 화면이다. 같은 말로 부른다. */}
      <ScreenHeader title={t('my.followedCharacters')} />

      <div className="following__list">
        {rows.length === 0 && (
          <p className="following__empty">
            {t(loaded ? 'chat.followingEmpty' : 'common.loading')}
          </p>
        )}

        {rows.map((row) => (
          <button
            key={row.id}
            type="button"
            className="following__row"
            onClick={() => navigate(`/characters/${row.id}`)}
          >
            <Avatar url={row.profile_photo_url} name={row.name ?? ''} size={40} />
            <div className="following__text">
              <span className="following__name truncate">{row.name ?? ''}</span>
              <span className="following__desc truncate">{row.description ?? ''}</span>
            </div>
            <span className="following__cta">{t('chat.characterInfo')}</span>
          </button>
        ))}
      </div>
    </div>
  )
}
