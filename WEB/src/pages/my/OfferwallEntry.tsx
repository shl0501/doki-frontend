import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { offerwallApi } from '../../api/offerwallApi'
import { Icon } from '../../components/Icon'
import { OFFERWALL_PATH } from '../../domain/offerwall'
import { useLocale } from '../../i18n/LocaleProvider'
import { useAuthStore } from '../../stores/authStore'

/**
 * MY 탭 "무료로 크레딧 받기" 진입점. 서버가 충전소를 하나라도 내려줄 때만 그린다 —
 * 빈 목록(꺼짐)·구버전 서버(404)·오류·게스트면 아무것도 그리지 않는다(기존 화면 그대로).
 */
export function OfferwallEntry() {
  const { t } = useLocale()
  const navigate = useNavigate()
  const isMember = useAuthStore((state) => state.status === 'member')
  const [available, setAvailable] = useState(false)

  useEffect(() => {
    if (!isMember) return
    const controller = new AbortController()
    void offerwallApi
      .providers(controller.signal)
      .then((providers) => setAvailable(providers.length > 0))
      .catch(() => {
        // 취소만 여기로 온다(언마운트).
      })
    return () => controller.abort()
  }, [isMember])

  if (!isMember || !available) return null

  return (
    <button type="button" className="my__offerwall" onClick={() => navigate(OFFERWALL_PATH)}>
      <span className="my__offerwall-icon">
        <Icon name="redeem" size={20} filled bold />
      </span>
      <span className="my__membership-text">
        <strong>{t('offerwall.entry')}</strong>
        <span>{t('offerwall.entrySub')}</span>
      </span>
      <Icon name="chevron_right" size={14} bold color="var(--secondary-text)" />
    </button>
  )
}
