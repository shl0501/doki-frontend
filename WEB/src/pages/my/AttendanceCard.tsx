import { useEffect, useMemo, useState } from 'react'
import { memberApi } from '../../api/memberApi'
import { Icon } from '../../components/Icon'
import {
  applyAttendanceClaim,
  attendanceCells,
  parseAttendance,
  parseAttendanceClaim,
  type AttendanceState,
} from '../../domain/attendance'
import { useLocale } from '../../i18n/LocaleProvider'
import { useAuthStore } from '../../stores/authStore'
import { useToastStore } from '../../stores/toastStore'
import './AttendanceCard.css'

/**
 * MY 탭 출석 카드(2026-10-21 계약 "추가 2"). 7칸(칸마다 보상), 받은 칸 체크, 오늘 칸 강조.
 * 꺼졌거나(enabled=false) 못 읽었거나 게스트면 아예 그리지 않는다.
 */
export function AttendanceCard({ onBalance }: { onBalance: (balance: number) => void }) {
  const { t } = useLocale()
  const isMember = useAuthStore((state) => state.status === 'member')
  const [state, setState] = useState<AttendanceState | null>(null)
  const [claiming, setClaiming] = useState(false)
  const [failed, setFailed] = useState(false)

  useEffect(() => {
    if (!isMember) return
    const controller = new AbortController()
    void memberApi
      .attendance(controller.signal)
      .then((raw) => setState(parseAttendance(raw)))
      .catch(() => {
        if (!controller.signal.aborted) setState(null)
      })
    return () => controller.abort()
  }, [isMember])

  const cells = useMemo(() => (state ? attendanceCells(state) : []), [state])

  if (!isMember || !state) return null

  const claim = async () => {
    if (claiming || state.checkedToday) return
    setClaiming(true)
    setFailed(false)
    try {
      const result = parseAttendanceClaim(await memberApi.attend())
      if (!result) throw new Error('bad attendance response')
      setState((current) => (current ? applyAttendanceClaim(current, result) : current))
      if (result.creditBalance !== null) onBalance(result.creditBalance)
      if (result.granted > 0) {
        useToastStore.getState().show(t('attendance.toast').replace('{n}', String(result.granted)), 'bolt')
      }
    } catch {
      setFailed(true)
    } finally {
      setClaiming(false)
    }
  }

  return (
    <section className="attendance" aria-label={t('attendance.title')}>
      <div className="attendance__head">
        <strong>{t('attendance.title')}</strong>
        {state.streak > 0 && (
          <span>{t('attendance.streak').replace('{n}', String(state.streak))}</span>
        )}
      </div>
      <ol className="attendance__cells">
        {cells.map((cell) => (
          <li key={cell.day} className={`attendance__cell is-${cell.status}`}>
            <span className="attendance__day">{t('attendance.day').replace('{n}', String(cell.day))}</span>
            <span className="attendance__mark" aria-hidden="true">
              {cell.status === 'done' ? <Icon name="check" size={14} bold /> : <Icon name="bolt" size={12} filled bold />}
            </span>
            <span className="attendance__reward">{cell.reward}</span>
          </li>
        ))}
      </ol>
      {state.checkedToday ? (
        <p className="attendance__done">{t('attendance.done')}</p>
      ) : (
        <button type="button" className="attendance__claim" disabled={claiming} onClick={() => { void claim() }}>
          {claiming ? t('처리 중…') : t('attendance.claim').replace('{n}', String(state.todayReward))}
        </button>
      )}
      {failed && <p className="attendance__error" role="alert">{t('attendance.failed')}</p>}
    </section>
  )
}
