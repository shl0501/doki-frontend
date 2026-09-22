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

/** 실제로 자주 오는 것만 둔다. 목록이 길면 아무도 안 읽고 그냥 메일을 쓴다. */
const QUESTIONS: Question[] = [
  {
    ask: '통화 중에 목소리가 안 들려요',
    answer:
      '무음 모드거나 볼륨이 내려가 있는 경우가 가장 많아요. 옆면 볼륨 버튼을 올려 보세요.\n\n' +
      '그래도 안 들리면 통화를 나갔다 다시 들어와 주세요. 연결이 끊기면 자막만 나오는 상태가 될 수 있어요.',
  },
  {
    ask: '대화 횟수는 어떻게 세나요',
    answer:
      '한 번의 통화에서 내가 보내는 말만 세요. 캐릭터가 하는 대답은 횟수에 들어가지 않아요.\n\n' +
      '횟수를 다 쓰면 그 통화는 거기서 끝나고, 결과를 볼지 물어봐요.',
  },
  {
    ask: '고백은 언제 할 수 있나요',
    answer:
      '몇 마디 나눈 뒤부터 언제든 할 수 있어요. 횟수를 다 쓸 때까지 기다리지 않아도 돼요.\n\n' +
      '다만 한 통화에 한 번뿐이고, 고백하면 그 자리에서 결과가 나요. 남은 횟수는 사라져요.',
  },
  {
    ask: '다음 단계가 안 열려요',
    answer:
      '단계는 앞 단계를 넘겨야 열려요. 통화가 끝나면 나눈 이야기를 보고 넘겼는지 정해져요.\n\n' +
      '넘기지 못했다면 같은 단계를 다시 도전할 수 있어요.',
  },
  {
    ask: '계정을 지우고 싶어요',
    answer:
      '설정 > 계정 설정 > 회원 탈퇴에서 직접 지울 수 있어요.\n\n' +
      '지우면 대화 기록과 진행 상황이 함께 사라지고 되돌릴 수 없어요.',
  },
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
    const subject = encodeURIComponent(t('dokilabs 문의'))
    window.location.assign(`mailto:${email}?subject=${subject}`)
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <h2>{t('고객센터')}</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            {t('닫기')}
          </button>
        </div>

        <div className="support__intro">
          <h3>{t('무엇을 도와드릴까요')}</h3>
          <p>{t('아래에서 답을 찾지 못하셨다면 메일로 알려 주세요.')}</p>
        </div>

        <section className="settings-sheet__section">
          <h3>{t('자주 묻는 것')}</h3>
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
          <strong>{t('그래도 안 풀렸다면')}</strong>
          <span className="support__email">{email}</span>
          <button type="button" className="support__mail-btn" onClick={openMail}>
            {t('메일로 문의하기')}
          </button>
        </div>
      </div>
    </Sheet>
  )
}
