import { useEffect, useId, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Icon } from '../../components/Icon'
import { useDragScroll } from '../../hooks/useDragScroll'
import type { ProfileTmiItem } from '../../api/types'
import type { ProfileFact } from '../../domain/profileCard'
import { useLocale } from '../../i18n/LocaleProvider'
import './ProfileFlipCard.css'

/**
 * 사진/소개 양면을 가진 큰 웹 프로필 카드. 진입점에 맞는 면을 즉시 보여 준다.
 * native dialog로 배경 조작을 막고 Escape·포커스 복귀를 지원한다.
 */
interface ProfileFlipCardProps {
  name: string
  subtitle?: string | null
  description: string
  photoUrl: string | null
  /** 뒷면의 기본 정보. 비어 있으면 섹션을 그리지 않는다. */
  facts?: ProfileFact[]
  /** 가까워지면 알게 되는 이야기. 잠긴 줄은 문장 없이 자리만 보인다. */
  tmiItems?: ProfileTmiItem[]
  initialFace?: 'photo' | 'intro'
  onClose: () => void
}

export function ProfileFlipCard({ name, subtitle, description, photoUrl, facts = [], tmiItems = [], initialFace = 'photo', onClose }: ProfileFlipCardProps) {
  const { locale, t } = useLocale()
  const [flipped, setFlipped] = useState(initialFace === 'intro')
  const dialog = useRef<HTMLDialogElement>(null)
  const closeButton = useRef<HTMLButtonElement>(null)
  const backdropPressed = useRef(false)
  const labelId = useId()
  const introDrag = useDragScroll<HTMLDivElement>('y')

  useEffect(() => {
    const node = dialog.current
    if (!node) return
    const trigger = document.activeElement
    node.showModal()
    closeButton.current?.focus({ preventScroll: true })
    return () => {
      node.close()
      if (trigger instanceof HTMLElement && trigger.isConnected) trigger.focus({ preventScroll: true })
    }
  }, [])

  const turnCard = (showIntro: boolean) => {
    // 뒤집힌 면의 버튼에 포커스가 남지 않게 한다.
    closeButton.current?.focus({ preventScroll: true })
    setFlipped(showIntro)
  }

  return createPortal(
    <dialog
      ref={dialog}
      className="profile-card-dialog"
      aria-labelledby={labelId}
      data-face={flipped ? 'intro' : 'photo'}
      onCancel={(event) => { event.preventDefault(); onClose() }}
      onPointerDown={(event) => { backdropPressed.current = event.target === event.currentTarget }}
      onClick={(event) => {
        if (backdropPressed.current && event.target === event.currentTarget) onClose()
        backdropPressed.current = false
      }}
    >
      <span id={labelId} className="profile-card__accessible-label">{locale === 'ko-KR' ? `${name} 프로필 카드` : locale === 'ja-JP' ? `${name}のプロフィールカード` : locale === 'hi-IN' ? `${name} का प्रोफ़ाइल कार्ड` : locale === 'es-ES' ? `Tarjeta de perfil de ${name}` : `${name} profile card`}</span>
      <div className="profile-card-stage">
        <div className={`profile-card${flipped ? ' is-flipped' : ''}`}>
          <button
            type="button"
            className="profile-card__face profile-card__photo"
            inert={flipped}
            aria-hidden={flipped}
            aria-label={t('카드 뒤집어 소개 보기')}
            onClick={() => turnCard(true)}
          >
            {photoUrl && <img src={photoUrl} alt="" />}
            <span className="profile-card__shade" />
            <span className="profile-card__caption">
              <span className="profile-card__eyebrow">PROFILE CARD</span>
              <strong>{name}</strong>
              {subtitle && <span className="profile-card__subtitle">{subtitle}</span>}
              <span className="profile-card__turn-hint"><Icon name="autorenew" size={18} /> {t('눌러서 소개 보기')}</span>
            </span>
          </button>

          <section className="profile-card__face profile-card__intro" inert={!flipped} aria-hidden={!flipped}>
            <header className="profile-card__intro-head">
              <p className="profile-card__eyebrow">{t('프로필 소개')}</p>
              <h2>{name}</h2>
              {subtitle && <p className="profile-card__subtitle">{subtitle}</p>}
            </header>
            <div className="profile-card__intro-body" {...introDrag}>
              <p>{description.trim() || t('아직 등록된 소개가 없어요.')}</p>
              {facts.length > 0 && (
                <section className="profile-card__section" aria-label={t('기본 정보')}>
                  <h3>{t('기본 정보')}</h3>
                  <dl className="profile-card__facts">
                    {facts.map((fact) => (
                      <div key={fact.label}>
                        <dt>{t(fact.label)}</dt>
                        <dd>{fact.value}</dd>
                      </div>
                    ))}
                  </dl>
                </section>
              )}
              {tmiItems.length > 0 && (
                <section className="profile-card__section" aria-label={t('가까워지면 알게 되는 이야기')}>
                  <h3>{t('가까워지면 알게 되는 이야기')}</h3>
                  <ol className="profile-card__tmi">
                    {tmiItems.map((item, index) => (
                      <li key={index} className={item.locked ? 'is-locked' : undefined}>
                        {item.locked ? (
                          <>
                            <Icon name="lock" size={14} filled />
                            <span>{t('스테이지 {n} 완료 시 공개').replace('{n}', String(item.reveal_stage ?? 1))}</span>
                          </>
                        ) : (
                          <span>{item.text}</span>
                        )}
                      </li>
                    ))}
                  </ol>
                </section>
              )}
            </div>
            <button type="button" className="profile-card__return" onClick={() => turnCard(false)}>
              <Icon name="autorenew" size={18} /> {t('사진 보기')}
            </button>
          </section>
        </div>
        <button ref={closeButton} type="button" className="profile-card__close" aria-label={t('프로필 카드 닫기')} onClick={onClose}>
          <Icon name="close" size={22} />
        </button>
      </div>
    </dialog>,
    document.body,
  )
}
