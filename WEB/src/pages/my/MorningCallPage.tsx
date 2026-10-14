import { useEffect, useMemo, useState } from 'react'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { Sheet } from '../../components/Sheet'
import { conversationApi } from '../../api/conversationApi'
import { followApi } from '../../api/followApi'
import { MORNING_CALL_PAYMENTS_ENABLED } from '../../config/constants'
import { withParticle } from '../../domain/korean'
import { mergeInterested, type InterestedCharacter } from '../../domain/interestedCharacters'
import {
  defaultSchedule,
  morningCallPriceLabel,
  morningCallTotalLabel,
  scheduleFromInputValue,
  scheduleLabel,
  scheduleToInputValue,
  useMorningCallStore,
} from '../../stores/morningCallStore'
import { useGirlfriendStage } from '../../stores/remoteConfigStore'
import { useStageStore } from '../../stores/stageStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './MorningCallPage.css'

/**
 * 모닝콜. iOS `MorningCallView` 대응.
 *
 * **웹에는 알림이 없다.** iOS 는 로컬 알림을 예약하지만 브라우저는 탭이 닫혀 있으면
 * 아침에 아무 일도 일어나지 않는다. 예약된 척하지 않고 화면이 이 사실을 말한다 —
 * 서버 푸시(Web Push)가 붙으면 그 안내를 걷어내면 된다.
 */
export default function MorningCallPage() {
  const { locale, t } = useLocale()
  const applyStages = useStageStore((state) => state.apply)
  const stages = useStageStore((state) => state.stages)
  const girlfriendStage = useGirlfriendStage()
  const schedules = useMorningCallStore((state) => state.schedules)
  const subscribe = useMorningCallStore((state) => state.subscribe)
  const unsubscribe = useMorningCallStore((state) => state.unsubscribe)
  const setSchedule = useMorningCallStore((state) => state.setSchedule)
  const refresh = useMorningCallStore((state) => state.refresh)
  const loading = useMorningCallStore((state) => state.loading)
  const saving = useMorningCallStore((state) => state.saving)
  const error = useMorningCallStore((state) => state.error)
  useEffect(() => { void refresh() }, [refresh])

  const [all, setAll] = useState<InterestedCharacter[]>([])
  const [isLoaded, setIsLoaded] = useState(false)
  const [target, setTarget] = useState<InterestedCharacter | null>(null)

  useEffect(() => {
    const controller = new AbortController()
    void Promise.all([
      followApi.following(controller.signal).catch(() => []),
      conversationApi.list(controller.signal).catch(() => []),
    ])
      .then(([followRows, talkRows]) => {
        const merged = mergeInterested(followRows, talkRows)
        setAll(merged.characters)
        applyStages(merged.stages)

      })
      .finally(() => setIsLoaded(true))
    return () => controller.abort()
  }, [applyStages])

  const girlfriends = useMemo(
    () => all.filter((character) => stages[character.id] === girlfriendStage),
    [all, stages, girlfriendStage],
  )
  const activeCount = useMemo(
    () => girlfriends.filter((character) => schedules[character.id]).length,
    [girlfriends, schedules],
  )

  const targetIsOn = target ? Boolean(schedules[target.id]) : false
  const targetSchedule = (target ? schedules[target.id] : undefined) ?? defaultSchedule()

  return (
    <div className="morning">
      <ScreenHeader
        title={t('모닝콜')}
        right={
          activeCount > 0 ? (
            <span className="morning__total">{morningCallTotalLabel(activeCount)}</span>
          ) : undefined
        }
      />

      <div className="morning__body">
        <p>{t('예약은 계정에 저장돼요. 알림은 같은 계정으로 로그인하고 알림을 허용한 iPhone·Android 앱에서 받아요.')}</p>
        {error && <p role="alert">{t(error)} <button type="button" onClick={() => void refresh()}>{t('다시 시도')}</button></p>}
        {loading && <p role="status">{t('불러오는 중이에요')}</p>}
        <div className="morning__intro">
          <span className="morning__intro-icon">
            <Icon name="wb_twilight" size={20} filled bold />
          </span>
          <div className="morning__intro-text">
            <strong>{t('아침마다 여자친구가 깨워줘요')}</strong>
            <span>{t('캐릭터마다 따로 신청해요')} · {t(morningCallPriceLabel())}</span>
          </div>
        </div>

        {girlfriends.length === 0 ? (
          <p className="morning__empty">
            {isLoaded
              ? t('아직 여자친구가 없어요.\n통화로 관계를 올리면 그때부터 신청할 수 있어요.')
              : t('불러오는 중이에요')}
          </p>
        ) : (
          <div className="morning__list">
            {girlfriends.map((character) => {
              const isOn = Boolean(schedules[character.id])
              return (
                <button
                  key={character.id}
                  type="button"
                  className="morning__row"
                  onClick={() => setTarget(character)}
                >
                  <Avatar url={character.photoUrl} name={character.name} size={42} ring="border" />
                  <span className="morning__row-text">
                    <strong className="truncate">{character.name}</strong>
                    <span>
                      {isOn
                        ? `${t('매일')} ${scheduleLabel(schedules[character.id])}`
                        : t(morningCallPriceLabel())}
                    </span>
                  </span>
                  <div className="spacer" />
                  {isOn ? (
                    <Icon name="alarm_on" size={16} filled bold color="var(--warm-orange)" />
                  ) : (
                    <span className="morning__apply">{t('신청')}</span>
                  )}
                </button>
              )
            })}
          </div>
        )}
      </div>

      <Sheet
        open={target !== null}
        onClose={() => setTarget(null)}
        title={target ? (locale === 'ko-KR' ? `${target.name}의 모닝콜` : locale === 'ja-JP' ? `${target.name}のモーニングコール` : locale === 'hi-IN' ? `${target.name} की वेक-अप कॉल` : locale === 'es-ES' ? `Llamada despertador de ${target.name}` : `${target.name}'s morning call`) : undefined}
        detent={targetIsOn ? 'medium' : 'auto'}
      >
        {target && (
          <div className="morning-sheet">
            <div className="morning-sheet__head">
              <Avatar url={target.photoUrl} name={target.name} size={52} ring="border" />
              <p>{locale === 'ko-KR' ? `매일 아침 ${withParticle(target.name, '이', '가')} 먼저 전화를 걸어요.` : locale === 'ja-JP' ? `毎朝、${target.name}から先に電話がかかってきます。` : locale === 'hi-IN' ? `हर सुबह ${target.name} पहले आपको कॉल करेंगी।` : locale === 'es-ES' ? `${target.name} te llamará primero cada mañana.` : `${target.name} will call you first every morning.`}</p>
            </div>

            {/* 신청 전에는 시각을 만져도 저장할 데가 없다. 켠 뒤에 고르게 순서를 잡는다. */}
            {targetIsOn && (
              <label className="morning-sheet__time">
                <span>{t('기상 시각')}</span>
                <input
                  type="time"
                  disabled={saving || loading}
                  value={scheduleToInputValue(targetSchedule)}
                  onChange={(event) =>
                    setSchedule(target.id, scheduleFromInputValue(event.target.value))
                  }
                />
              </label>
            )}

            <button
              type="button"
              className={`morning-sheet__cta${targetIsOn ? ' is-off' : ''}`}
              disabled={saving || loading}
              onClick={async () => {
                if (targetIsOn) {
                  if (await unsubscribe(target.id)) setTarget(null)
                } else {
                  await subscribe(target.id)
                }
              }}
            >
              {targetIsOn ? t('모닝콜 해지') : MORNING_CALL_PAYMENTS_ENABLED ? `${t(morningCallPriceLabel())} ${t('신청하기')}` : t('신청하기')}
            </button>

            <p className="morning-sheet__note">{t('언제든 해지할 수 있어요.')}</p>
          </div>
        )}
      </Sheet>
    </div>
  )
}
