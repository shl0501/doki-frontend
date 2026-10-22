import { useEffect, useState } from 'react'
import { systemApi } from '../../api/systemApi'
import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { useLocale } from '../../i18n/LocaleProvider'
import { remoteConfig } from '../../stores/remoteConfigStore'
import './SettingsSheets.css'

/**
 * 고객센터 — iOS `SupportView` 대응(e2a6a62). 설정 상세의 '고객센터'와 MY 탭의 '고객문의'가 같은 시트를 연다.
 *
 * 예전에는 이 자리가 메일 앱을 바로 열었다. 그런데 묻고 싶은 게 대개 정해져 있어서 — 크레딧이
 * 왜 줄었는지, 단계가 왜 안 열리는지 — 답이 이미 있는 것을 메일로 묻고 하루를 기다리게 됐다.
 * 먼저 읽을 것을 두고, 그래도 안 풀리면 그때 메일을 연다.
 *
 * 문답은 iOS·안드로이드와 글자 그대로 같다. 세 앱이 다른 답을 하면 어느 쪽이 맞는지 사용자가 알 길이 없다.
 */
interface SupportSheetProps {
  open: boolean
  onClose: () => void
}

interface Question {
  ask: string
  answer: string
}

/** 실제로 자주 오는 것만 둔다. 목록이 길면 아무도 안 읽고 그냥 메일을 쓴다. 문답 문장은 사전(`support.faq.*`)에 있다. */
const QUESTIONS: Question[] = [
  { ask: 'support.faq.q1', answer: 'support.faq.a1' },
  { ask: 'support.faq.q2', answer: 'support.faq.a2' },
  { ask: 'support.faq.q3', answer: 'support.faq.a3' },
  { ask: 'support.faq.q4', answer: 'support.faq.a4' },
  { ask: 'support.faq.q5', answer: 'support.faq.a5' },
]

export function SupportSheet({ open, onClose }: SupportSheetProps) {
  const { t } = useLocale()
  /** 문의 메일 주소. 서버 설정(app_config)이 원본이고, 못 받으면 내장값이다. */
  const [email, setEmail] = useState(systemApi.fallbackSupportEmail)
  const [opened, setOpened] = useState<number | null>(null)

  useEffect(() => {
    if (!open) return
    setOpened(null)
    // 앱 시작 때 받아 둔 원격 설정을 먼저 쓰고, 비어 있으면 한 번 더 두드린다.
    const cached = remoteConfig.string('support_email', '')
    if (cached.length > 0) {
      setEmail(cached)
      return
    }
    let cancelled = false
    void systemApi.config().then((values) => {
      if (cancelled) return
      const fresh = values.support_email?.trim()
      if (fresh) setEmail(fresh)
    })
    return () => {
      cancelled = true
    }
  }, [open])

  const openMail = () => {
    const subject = encodeURIComponent(t('support.mailSubject'))
    window.location.assign(`mailto:${email}?subject=${subject}`)
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <h2>{t('settings.support')}</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            {t('common.close')}
          </button>
        </div>

        <div className="support__intro">
          <h3>{t('support.title')}</h3>
          <p>{t('support.subtitle')}</p>
        </div>

        <section className="settings-sheet__section">
          <h3>{t('support.faqTitle')}</h3>
          <div className="settings-sheet__stack">
            {QUESTIONS.map((question, index) => {
              const isOpen = opened === index
              return (
                <div key={question.ask} className={`settings-sheet__card support__question${isOpen ? ' is-open' : ''}`}>
                  <button
                    type="button"
                    className="support__question-head"
                    aria-expanded={isOpen}
                    onClick={() => setOpened(isOpen ? null : index)}
                  >
                    <strong>{t(question.ask)}</strong>
                    <Icon name="expand_more" size={20} bold color="var(--secondary-text)" className="support__chevron" />
                  </button>
                  {isOpen && <p className="support__answer">{t(question.answer)}</p>}
                </div>
              )
            })}
          </div>
        </section>

        {/* 주소를 눈에 보이게 둔다 — 메일 클라이언트가 없는 브라우저에서는 mailto 가 아무 일도 안 한다. */}
        <div className="settings-sheet__card support__mail">
          <strong>{t('support.stillStuck')}</strong>
          <span className="support__email">{email}</span>
          <button type="button" className="support__mail-btn" onClick={openMail}>
            {t('support.mailAction')}
          </button>
        </div>
      </div>
    </Sheet>
  )
}
