import { useState } from 'react'
import { memberApi } from '../api/memberApi'
import { feedbackBody, parseFeedbackClaim, type FeedbackStatus } from '../domain/feedback'
import { useLocale } from '../i18n/LocaleProvider'
import { useToastStore } from '../stores/toastStore'
import './ConfirmDialog.css'
import './FeedbackDialog.css'

/**
 * 스테이지 클리어 뒤 앱 안 피드백 창(2026-10-23). 별점 1~5 와 한 줄 의견. 처음 한 번 보상한다.
 * 스토어 리뷰와 엮지 않는다(`domain/feedback`).
 */
export function FeedbackDialog({ status, onClose }: { status: FeedbackStatus; onClose: () => void }) {
  const { t, locale } = useLocale()
  const [rating, setRating] = useState(0)
  const [comment, setComment] = useState('')
  const [sending, setSending] = useState(false)

  async function send() {
    if (rating < 1 || sending) return
    setSending(true)
    try {
      const claim = parseFeedbackClaim(await memberApi.sendFeedback(feedbackBody(rating, comment, locale)))
      const toast = useToastStore.getState()
      if (claim && claim.granted > 0) toast.show(t('feedback.thanksReward', { n: claim.granted }), 'bolt')
      else toast.show(t('feedback.thanks'))
    } catch {
      useToastStore.getState().show(t('feedback.failed'))
    }
    setSending(false)
    onClose()
  }

  /** 그냥 닫기. 서버가 며칠 뒤·최대 세 번까지만 다시 묻게 센다(실패는 버린다). */
  function later() {
    memberApi.dismissFeedback().catch(() => undefined)
    onClose()
  }

  return (
    <div className="confirm-dialog-root" role="dialog" aria-modal="true">
      <button type="button" className="confirm-dialog__scrim" aria-label={t('feedback.later')} disabled={sending} onClick={later} />
      <div className="confirm-dialog feedback-dialog">
        <strong>{t('feedback.title')}</strong>
        {status.reward > 0 && <p>{t('feedback.reward', { n: status.reward })}</p>}
        <div className="feedback-dialog__stars" role="radiogroup">
          {[1, 2, 3, 4, 5].map((star) => (
            <button
              key={star}
              type="button"
              role="radio"
              aria-checked={rating === star}
              aria-label={t('feedback.star', { n: star })}
              className={star <= rating ? 'is-on' : undefined}
              disabled={sending}
              onClick={() => setRating(star)}
            >
              ★
            </button>
          ))}
        </div>
        <textarea
          className="feedback-dialog__comment"
          value={comment}
          maxLength={1000}
          rows={2}
          disabled={sending}
          placeholder={t('feedback.placeholder')}
          onChange={(event) => setComment(event.target.value)}
        />
        <button type="button" disabled={rating < 1 || sending} onClick={() => void send()}>
          {sending ? t('common.processing') : t('feedback.send')}
        </button>
        <button type="button" disabled={sending} onClick={later}>
          {t('feedback.later')}
        </button>
      </div>
    </div>
  )
}
