import { useEffect, useState } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { memberApi } from '../../api/memberApi'
import type { MemberMe } from '../../api/types'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Sheet } from '../../components/Sheet'
import { useAuthStore } from '../../stores/authStore'
import { locationPath } from '../../domain/navigation'
import { ProfileEditSheet } from './ProfileEditSheet'
import { useLocale } from '../../i18n/LocaleProvider'
import { useFreeAccess } from '../../stores/pricingStore'
import './SettingsSheets.css'

/**
 * 설정 > 계정 설정. 프로필 정보 확인·수정, 로그아웃, 회원 탈퇴 — iOS `AccountSettingsView` 대응.
 *
 * 정보 카드는 `/members/me` 로 채운다(생년월일·성별·크레딧·팔로잉·회원번호). 프로필 수정 시트가
 * 닫히면 새 값을 다시 받아 온다.
 *
 * 탈퇴는 순서가 중요하다: 서버 삭제(`DELETE /members/me`)가 **성공한 뒤에만**
 * 동의 기록을 지우고 로그아웃한다(authStore.deleteAccount 가 보장). 실패하면
 * "탈퇴 실패" 얼럿만 띄우고 세션은 그대로 둔다.
 */
interface AccountSettingsSheetProps {
  open: boolean
  onClose: () => void
}

export function AccountSettingsSheet({ open, onClose }: AccountSettingsSheetProps) {
  const { t } = useLocale()
  // 해외 무료 접속자에게는 크레딧 잔액이 의미가 없다 — 감춘다.
  const freeAccess = useFreeAccess()
  const navigate = useNavigate()
  const location = useLocation()
  const status = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const signOut = useAuthStore((state) => state.signOut)
  const deleteAccount = useAuthStore((state) => state.deleteAccount)

  const isGuest = status === 'guest'
  const [me, setMe] = useState<MemberMe | null>(null)
  const [showsProfileEdit, setShowsProfileEdit] = useState(false)
  const [showsDeleteConfirm, setShowsDeleteConfirm] = useState(false)
  const [deleteError, setDeleteError] = useState(false)
  const [isDeleting, setIsDeleting] = useState(false)

  // 시트가 열릴 때, 그리고 프로필 수정 시트가 닫힐 때 다시 받아 온다.
  useEffect(() => {
    if (!open || isGuest || showsProfileEdit) return
    const controller = new AbortController()
    void memberApi
      .me(controller.signal)
      .then(setMe)
      .catch(() => {
        /* 못 받으면 토큰의 닉네임·이메일만 보인다 */
      })
    return () => controller.abort()
  }, [open, isGuest, showsProfileEdit])

  const onSignOut = () => {
    signOut()
    navigate('/login', {
      replace: true,
      state: isGuest ? { from: locationPath(location) } : undefined,
    })
  }

  const onDelete = async () => {
    setShowsDeleteConfirm(false)
    setIsDeleting(true)
    const ok = await deleteAccount()
    setIsDeleting(false)
    if (ok) {
      onClose()
      navigate('/login', { replace: true })
    } else {
      setDeleteError(true)
    }
  }

  return (
    <>
      <Sheet open={open} onClose={onClose} detent="large">
        <div className="settings-sheet">
          <div className="settings-sheet__bar">
            <h2>{t('settings.account')}</h2>
            <button type="button" className="settings-sheet__close" onClick={onClose}>
              {t('common.close')}
            </button>
          </div>

          <div className="settings-sheet__card">
            {isGuest ? (
              <div className="settings-sheet__info-row">
                <span>{t('account.status')}</span>
                <strong>{t('account.guestNotLoggedIn')}</strong>
              </div>
            ) : (
              <>
                <div className="settings-sheet__info-row">
                  <span>{t('my.nickname')}</span>
                  <strong>{me?.nickname ?? member?.nickname ?? '-'}</strong>
                </div>
                <div className="settings-sheet__divider" />
                <div className="settings-sheet__info-row">
                  <span>{t('my.email')}</span>
                  <strong>{me?.email ?? member?.email ?? '-'}</strong>
                </div>
                {me?.birth_date && (
                  <>
                    <div className="settings-sheet__divider" />
                    <div className="settings-sheet__info-row">
                      <span>{t('my.birthdate')}</span>
                      <strong>{me.birth_date}</strong>
                    </div>
                  </>
                )}
                {me?.gender && me.gender !== 'none' && (
                  <>
                    <div className="settings-sheet__divider" />
                    <div className="settings-sheet__info-row">
                      <span>{t('my.gender')}</span>
                      <strong>{t(me.gender === 'female' ? 'account.gender.female' : 'account.gender.male')}</strong>
                    </div>
                  </>
                )}
                {me && (
                  <>
                    {!freeAccess && (
                      <>
                        <div className="settings-sheet__divider" />
                        <div className="settings-sheet__info-row">
                          <span>{t('account.creditBalance')}</span>
                          <strong>{me.credit_balance}</strong>
                        </div>
                      </>
                    )}
                    <div className="settings-sheet__divider" />
                    <div className="settings-sheet__info-row">
                      <span>{t('account.following')}</span>
                      <strong>{t('account.followingCount', { n: me.following_count })}</strong>
                    </div>
                    <div className="settings-sheet__divider" />
                    <div className="settings-sheet__info-row">
                      <span>{t('account.memberId')}</span>
                      <strong>#{me.id}</strong>
                    </div>
                  </>
                )}
              </>
            )}
          </div>

          <div className="settings-sheet__stack">
            {!isGuest && (
              <button type="button" className="settings-sheet__row-btn" onClick={() => setShowsProfileEdit(true)}>
                {t('my.editProfile')}
              </button>
            )}
            <button type="button" className="settings-sheet__row-btn" onClick={onSignOut}>
              {t(isGuest ? 'login.goToLogin' : 'my.logout')}
            </button>
            {/* 게스트는 삭제할 계정이 없다. */}
            {!isGuest && (
              <button
                type="button"
                className="settings-sheet__row-btn is-destructive"
                onClick={() => setShowsDeleteConfirm(true)}
              >
                {t('account.delete')}
              </button>
            )}
          </div>

          <ConfirmDialog
            open={showsDeleteConfirm}
            title={t('account.deleteConfirmTitle')}
            message={t('account.deleteConfirmMessage')}
            actions={[
              { label: t('account.deleteAction'), destructive: true, onClick: () => void onDelete() },
              { label: t('common.cancel'), cancel: true, onClick: () => setShowsDeleteConfirm(false) },
            ]}
          />
          <ConfirmDialog
            open={deleteError}
            title={t('account.deleteFailedTitle')}
            message={t('account.deleteFailedMessage')}
            actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setDeleteError(false) }]}
          />

          {isDeleting && (
            <div className="settings-sheet__blocking">
              <div className="spinner spinner--page" />
            </div>
          )}
        </div>
      </Sheet>

      {/* 중첩하지 않고 형제로 위에 쌓는다 — iOS .sheet 안의 .sheet 과 같은 층. */}
      <ProfileEditSheet open={showsProfileEdit} onClose={() => setShowsProfileEdit(false)} />
    </>
  )
}
