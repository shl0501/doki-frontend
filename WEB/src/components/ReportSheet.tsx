import { useEffect, useMemo, useState } from 'react'
import { moderationApi, type ReportTarget } from '../api/moderationApi'
import { parseReportReasons, reportReasonTitle } from '../domain/reportReasons'
import { useRemoteString } from '../stores/remoteConfigStore'
import { ConfirmDialog } from './ConfirmDialog'
import { Icon } from './Icon'
import { Sheet } from './Sheet'
import { useLocale } from '../i18n/LocaleProvider'
import './ReportSheet.css'

/**
 * 공용 신고 시트 — iOS `ReportSheet.swift` 대응. 대화 메시지·쇼츠·갤러리·캐릭터 어디서든 이 하나를 띄운다.
 */
interface ReportSheetProps {
  open: boolean
  target: ReportTarget
  targetId: number
  /** 대화 메시지 신고일 때 원문. 이력이 지워져도 서버에서 검토할 수 있게 같이 보낸다. */
  snapshot?: string
  onClose: () => void
}

export function ReportSheet({ open, target, targetId, snapshot, onClose }: ReportSheetProps) {
  const { t } = useLocale()
  const reasonsRaw = useRemoteString('moderation.report_reasons')
  const reasons = useMemo(() => parseReportReasons(reasonsRaw), [reasonsRaw])

  const [selectedReason, setSelectedReason] = useState<string | null>(null)
  const [detail, setDetail] = useState('')
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [showsDone, setShowsDone] = useState(false)
  const [showsError, setShowsError] = useState(false)

  // 시트를 다시 열면 빈 상태에서 시작한다(iOS 는 매번 새 뷰).
  useEffect(() => {
    if (!open) return
    setSelectedReason(null)
    setDetail('')
    setIsSubmitting(false)
    setShowsDone(false)
    setShowsError(false)
  }, [open])

  const submit = async () => {
    if (!selectedReason || isSubmitting) return
    setIsSubmitting(true)
    const ok = await moderationApi.report({ target, targetId, reason: selectedReason, detail, snapshot })
    setIsSubmitting(false)
    if (ok) setShowsDone(true)
    else setShowsError(true)
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="report-sheet">
        <div className="report-sheet__bar">
          <button type="button" className="report-sheet__close" onClick={onClose}>
            {t('common.close')}
          </button>
          <h2>{t('report.title')}</h2>
          <button
            type="button"
            className={`report-sheet__submit${selectedReason ? ' is-ready' : ''}`}
            disabled={!selectedReason || isSubmitting}
            // 왜 못 누르는지 읽어 줄 곳을 준다 — 비활성 버튼은 클릭 이벤트가 오지 않아
            // 눌렀을 때 안내를 띄울 수 없다.
            aria-describedby={selectedReason ? undefined : 'report-sheet-reason-hint'}
            onClick={() => void submit()}
          >
            {t('report.submit')}
          </button>
        </div>

        <div className="report-sheet__body">
          <p className="report-sheet__label" id="report-sheet-reason-hint">
            {t('report.selectReason')}
          </p>

          {reasons.map((reason) => {
            const selected = selectedReason === reason.id
            return (
              <button
                key={reason.id}
                type="button"
                className={`report-sheet__reason${selected ? ' is-selected' : ''}`}
                onClick={() => setSelectedReason(reason.id)}
              >
                <span>{reportReasonTitle(reason, t)}</span>
                <Icon
                  name={selected ? 'check_circle' : 'circle'}
                  size={18}
                  filled={selected}
                  color={selected ? 'var(--romance)' : 'var(--border)'}
                />
              </button>
            )
          })}

          <textarea
            className="report-sheet__detail"
            placeholder={t('report.detailPlaceholder')}
            value={detail}
            rows={3}
            onChange={(event) => setDetail(event.target.value)}
          />

          <p className="report-sheet__note">
            {t('report.reviewNotice')}
          </p>
        </div>

        <ConfirmDialog
          open={showsDone}
          title={t('report.submittedTitle')}
          message={t('report.submittedMessage')}
          actions={[{ label: t('common.confirm'), onClick: onClose }]}
        />
        <ConfirmDialog
          open={showsError}
          title={t('report.failedTitle')}
          message={t('common.retryLater')}
          actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setShowsError(false) }]}
        />
      </div>
    </Sheet>
  )
}
