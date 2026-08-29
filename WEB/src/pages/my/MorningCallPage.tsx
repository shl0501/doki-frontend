import { useEffect, useMemo, useState } from 'react'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { Sheet } from '../../components/Sheet'
import { conversationApi } from '../../api/conversationApi'
import { followApi } from '../../api/followApi'
import { GIRLFRIEND_STAGE } from '../../config/constants'
import { withParticle } from '../../domain/korean'
import { mergeInterested, type InterestedCharacter } from '../../domain/interestedCharacters'
import {
  DEFAULT_SCHEDULE,
  morningCallPriceLabel,
  morningCallTotalLabel,
  scheduleFromInputValue,
  scheduleLabel,
  scheduleToInputValue,
  useMorningCallStore,
} from '../../stores/morningCallStore'
import { useStageStore } from '../../stores/stageStore'
import './MorningCallPage.css'

/**
 * 모닝콜. iOS `MorningCallView` 대응.
 *
 * **웹에는 알림이 없다.** iOS 는 로컬 알림을 예약하지만 브라우저는 탭이 닫혀 있으면
 * 아침에 아무 일도 일어나지 않는다. 예약된 척하지 않고 화면이 이 사실을 말한다 —
 * 서버 푸시(Web Push)가 붙으면 그 안내를 걷어내면 된다.
 */
export default function MorningCallPage() {
  const applyStages = useStageStore((state) => state.apply)
  const stages = useStageStore((state) => state.stages)
  const schedules = useMorningCallStore((state) => state.schedules)
  const subscribe = useMorningCallStore((state) => state.subscribe)
  const unsubscribe = useMorningCallStore((state) => state.unsubscribe)
  const setSchedule = useMorningCallStore((state) => state.setSchedule)
  const prune = useMorningCallStore((state) => state.prune)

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
        if (merged.characters.length === 0) return
        const eligible = new Set(
          merged.characters
            .filter((character) => (merged.stages[character.id] ?? 0) === GIRLFRIEND_STAGE)
            .map((character) => character.id),
        )
        prune(eligible)
      })
      .finally(() => setIsLoaded(true))
    return () => controller.abort()
  }, [applyStages, prune])

  const girlfriends = useMemo(
    () => all.filter((character) => stages[character.id] === GIRLFRIEND_STAGE),
    [all, stages],
  )
  const activeCount = useMemo(
    () => girlfriends.filter((character) => schedules[character.id]).length,
    [girlfriends, schedules],
  )

  const targetIsOn = target ? Boolean(schedules[target.id]) : false
  const targetSchedule = target ? (schedules[target.id] ?? DEFAULT_SCHEDULE) : DEFAULT_SCHEDULE

  return (
    <div className="morning">
      <ScreenHeader
        title="모닝콜"
        right={
          activeCount > 0 ? (
            <span className="morning__total">{morningCallTotalLabel(activeCount)}</span>
          ) : undefined
        }
      />

      <div className="morning__body">
        <div className="morning__intro">
          <span className="morning__intro-icon">
            <Icon name="wb_twilight" size={20} filled bold />
          </span>
          <div className="morning__intro-text">
            <strong>아침마다 여자친구가 깨워줘요</strong>
            <span>캐릭터마다 따로 신청해요 · {morningCallPriceLabel}</span>
          </div>
        </div>

        {/* 웹 한정 안내. iOS 는 로컬 알림을 실제로 예약한다. */}
        <p className="morning__web-note">
          <Icon name="info" size={13} filled />
          웹에서는 알림을 보낼 수 없어 예약만 저장돼요. 앱에서 신청하면 아침에 실제로 울려요.
        </p>

        {girlfriends.length === 0 ? (
          <p className="morning__empty">
            {isLoaded
              ? '아직 여자친구가 없어요.\n통화로 관계를 올리면 그때부터 신청할 수 있어요.'
              : '불러오는 중이에요'}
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
                        ? `매일 ${scheduleLabel(schedules[character.id])}`
                        : morningCallPriceLabel}
                    </span>
                  </span>
                  <div className="spacer" />
                  {isOn ? (
                    <Icon name="alarm_on" size={16} filled bold color="var(--warm-orange)" />
                  ) : (
                    <span className="morning__apply">신청</span>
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
        title={target ? `${target.name}의 모닝콜` : undefined}
        detent={targetIsOn ? 'medium' : 'auto'}
      >
        {target && (
          <div className="morning-sheet">
            <div className="morning-sheet__head">
              <Avatar url={target.photoUrl} name={target.name} size={52} ring="border" />
              <p>매일 아침 {withParticle(target.name, '이', '가')} 먼저 전화를 걸어요.</p>
            </div>

            {/* 신청 전에는 시각을 만져도 저장할 데가 없다. 켠 뒤에 고르게 순서를 잡는다. */}
            {targetIsOn && (
              <label className="morning-sheet__time">
                <span>기상 시각</span>
                <input
                  type="time"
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
              onClick={() => {
                if (targetIsOn) {
                  unsubscribe(target.id)
                  setTarget(null)
                } else {
                  subscribe(target.id)
                }
              }}
            >
              {targetIsOn ? '모닝콜 해지' : `${morningCallPriceLabel} 신청하기`}
            </button>

            <p className="morning-sheet__note">언제든 해지할 수 있어요.</p>
          </div>
        )}
      </Sheet>
    </div>
  )
}
