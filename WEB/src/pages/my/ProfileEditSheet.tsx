import { useEffect, useState } from 'react'
import { memberApi } from '../../api/memberApi'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Sheet } from '../../components/Sheet'
import { useAuthStore } from '../../stores/authStore'
import { DEFAULT_BIRTH_DATE, ProfileForm, type ProfileFormValue } from './ProfileForm'
import { useLocale } from '../../i18n/LocaleProvider'
import './SettingsSheets.css'

/**
 * 설정 > 계정 설정 > 프로필 수정 — iOS `ProfileEditView` 대응.
 * 가입 때 받은 닉네임·생년월일·성별을 고친다. 저장은 가입 화면과 같은 PATCH /members/me 를 쓴다.
 */
interface ProfileEditSheetProps {
  open: boolean
  onClose: () => void
}

const EMPTY: ProfileFormValue = { nickname: '', birthDate: DEFAULT_BIRTH_DATE, gender: 'none' }

export function ProfileEditSheet({ open, onClose }: ProfileEditSheetProps) {
  const { t } = useLocale()
  const applyProfile = useAuthStore((state) => state.applyProfile)

  const [value, setValue] = useState<ProfileFormValue>(EMPTY)
  const [isLoaded, setIsLoaded] = useState(false)
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)

  useEffect(() => {
    if (!open) return
    let cancelled = false
    setIsLoaded(false)
    setValue(EMPTY)
    void memberApi
      .me()
      .then((me) => {
        if (cancelled) return
        setValue({
          nickname: me.nickname ?? '',
          birthDate: me.birth_date && me.birth_date.length > 0 ? me.birth_date : DEFAULT_BIRTH_DATE,
          gender: me.gender ?? 'none',
        })
      })
      .catch(() => {
        /* 못 받으면 빈 폼 — 저장은 여전히 가능하다(iOS 도 isLoaded 만 세운다) */
      })
      .finally(() => {
        if (!cancelled) setIsLoaded(true)
      })
    return () => {
      cancelled = true
    }
  }, [open])

  const name = value.nickname.trim()
  const canSubmit = isLoaded && name.length > 0 && !isSubmitting

  const submit = async () => {
    if (!canSubmit) return
    setIsSubmitting(true)
    try {
      const me = await memberApi.updateProfile({
        nickname: name,
        birth_date: value.birthDate,
        gender: value.gender,
      })
      applyProfile(me.nickname ?? name, me.birth_date ?? null, me.gender ?? null)
      onClose()
    } catch (error) {
      setErrorMessage(error instanceof Error && error.message ? error.message : t('common.retryLater'))
    } finally {
      setIsSubmitting(false)
    }
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <button type="button" className="settings-sheet__leading" onClick={onClose}>
            {t('common.close')}
          </button>
          <h2>{t('my.editProfile')}</h2>
          <button
            type="button"
            className={`settings-sheet__close settings-sheet__save${canSubmit ? ' is-ready' : ''}`}
            disabled={!canSubmit}
            onClick={() => void submit()}
          >
            {t('common.save')}
          </button>
        </div>

        <ProfileForm value={value} onChange={setValue} disabled={!isLoaded || isSubmitting} />

        <ConfirmDialog
          open={errorMessage !== null}
          title={t('common.saveFailed')}
          message={errorMessage ?? ''}
          actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setErrorMessage(null) }]}
        />
      </div>
    </Sheet>
  )
}
