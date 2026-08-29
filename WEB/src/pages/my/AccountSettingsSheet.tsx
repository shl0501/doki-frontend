import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Sheet } from '../../components/Sheet'
import { useAuthStore } from '../../stores/authStore'
import './SettingsSheets.css'

/**
 * 설정 > 계정 설정. 프로필 정보 확인, 로그아웃, 회원 탈퇴 — iOS `AccountSettingsView` 대응.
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
  const navigate = useNavigate()
  const status = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const signOut = useAuthStore((state) => state.signOut)
  const deleteAccount = useAuthStore((state) => state.deleteAccount)

  const isGuest = status === 'guest'
  const [showsDeleteConfirm, setShowsDeleteConfirm] = useState(false)
  const [deleteError, setDeleteError] = useState(false)
  const [isDeleting, setIsDeleting] = useState(false)

  const onSignOut = () => {
    signOut()
    navigate('/login', { replace: true })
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
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <h2>계정 설정</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            닫기
          </button>
        </div>

        <div className="settings-sheet__card">
          {isGuest ? (
            <div className="settings-sheet__info-row">
              <span>이용 상태</span>
              <strong>게스트 (로그인 안 함)</strong>
            </div>
          ) : (
            <>
              <div className="settings-sheet__info-row">
                <span>닉네임</span>
                <strong>{member?.nickname ?? '-'}</strong>
              </div>
              <div className="settings-sheet__divider" />
              <div className="settings-sheet__info-row">
                <span>이메일</span>
                <strong>{member?.email ?? '-'}</strong>
              </div>
            </>
          )}
        </div>

        <div className="settings-sheet__stack">
          <button type="button" className="settings-sheet__row-btn" onClick={onSignOut}>
            {isGuest ? '로그인하러 가기' : '로그아웃'}
          </button>
          {/* 게스트는 삭제할 계정이 없다. */}
          {!isGuest && (
            <button
              type="button"
              className="settings-sheet__row-btn is-destructive"
              onClick={() => setShowsDeleteConfirm(true)}
            >
              회원 탈퇴
            </button>
          )}
        </div>

        {showsDeleteConfirm && (
          <div className="settings-sheet__dialog-root">
            <button
              type="button"
              className="settings-sheet__dialog-scrim"
              aria-label="취소"
              onClick={() => setShowsDeleteConfirm(false)}
            />
            <div className="settings-sheet__dialog" role="dialog" aria-modal="true">
              <strong>정말 탈퇴하시겠어요?</strong>
              <p>계정과 대화 이력이 모두 삭제되며 되돌릴 수 없습니다.</p>
              <button type="button" className="is-destructive" onClick={() => void onDelete()}>
                탈퇴하기
              </button>
              <button type="button" onClick={() => setShowsDeleteConfirm(false)}>
                취소
              </button>
            </div>
          </div>
        )}

        {deleteError && (
          <div className="settings-sheet__dialog-root" role="alertdialog" aria-modal="true">
            <div className="settings-sheet__dialog">
              <strong>탈퇴 실패</strong>
              <p>탈퇴 처리에 실패했습니다. 잠시 후 다시 시도해 주세요.</p>
              <button type="button" onClick={() => setDeleteError(false)}>
                확인
              </button>
            </div>
          </div>
        )}

        {isDeleting && (
          <div className="settings-sheet__blocking">
            <div className="spinner spinner--page" />
          </div>
        )}
      </div>
    </Sheet>
  )
}
