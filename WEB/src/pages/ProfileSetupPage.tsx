import { useState } from 'react'
import { memberApi } from '../api/memberApi'
import { ConfirmDialog } from '../components/ConfirmDialog'
import { DEFAULT_BIRTH_DATE, ProfileForm, validateBirthDate, type ProfileFormValue } from './my/ProfileForm'
import { useAuthStore } from '../stores/authStore'
import { useLocale } from '../i18n/LocaleProvider'
import './ProfileSetupPage.css'

/**
 * 가입 직후 프로필 입력 — iOS `ProfileSetupView` 대응. 약관 동의 다음, 앱 진입 전에 뜬다.
 * AuthGate 가 라우트 대신 제자리에 렌더한다(`needsProfileSetup`). 저장 성공 시 `applyProfile` 로 게이트가 닫힌다.
 */
export default function ProfileSetupPage() {
  const { locale, setLocale, t } = useLocale()
  const applyProfile = useAuthStore((state) => state.applyProfile)

  const [value, setValue] = useState<ProfileFormValue>({
    nickname: '',
    birthDate: DEFAULT_BIRTH_DATE,
    gender: 'none',
  })
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)

  const name = value.nickname.trim()
  const canSubmit = name.length > 0 && !isSubmitting

  const submit = async () => {
    if (!canSubmit) return
    const birthDateError = validateBirthDate(value.birthDate, t)
    if (birthDateError) {
      setErrorMessage(birthDateError)
      return
    }
    setIsSubmitting(true)
    try {
      // 가입할 때 고른 언어가 이 브라우저에만 남지 않도록 계정에도 먼저 저장한다.
      // 이후 다른 기기에서 로그인해도 같은 언어로 시작한다.
      await memberApi.updatePreferences({ preferred_locale: locale })
      const me = await memberApi.updateProfile({
        nickname: name,
        birth_date: value.birthDate,
        gender: value.gender,
      })
      applyProfile(me.nickname ?? name, me.birth_date ?? null, me.gender ?? null)
    } catch (error) {
      // 서버 검증 메시지를 그대로 띄운다.
      setErrorMessage(error instanceof Error && error.message ? error.message : t('common.retryLater'))
    } finally {
      setIsSubmitting(false)
    }
  }

  return (
    <div className="profile-setup">
      <div className="profile-setup__title">
        <h1>
          {t('profileSetup.eyebrow')}
          <br />
          {t('profileSetup.title')}
        </h1>
        <p>{t('profileSetup.subtitle')}</p>
      </div>

      <ProfileForm value={value} onChange={setValue} disabled={isSubmitting} autoFocusNickname />

      <fieldset className="profile-setup__language" disabled={isSubmitting}>
        <legend>{t('profileSetup.language')}</legend>
        <p>{t('profileSetup.languageHint')}</p>
        <div className="profile-setup__language-options">
          {([
            ['ko-KR', '한국어'],
            ['en-US', 'English'],
            ['ja-JP', '日本語'],
            ['hi-IN', 'हिन्दी'],
            ['es-ES', 'Español'],
          ] as const).map(([code, label]) => (
            <button
              key={code}
              type="button"
              className={locale === code ? 'is-selected' : ''}
              aria-pressed={locale === code}
              onClick={() => setLocale(code)}
            >
              <span>{label}</span>
              <span aria-hidden="true">{locale === code ? '✓' : ''}</span>
            </button>
          ))}
        </div>
      </fieldset>

      <div className="spacer" />

      <button type="button" className="profile-setup__cta" disabled={!canSubmit} onClick={() => void submit()}>
        {t(isSubmitting ? 'profileSetup.saving' : 'profileSetup.start')}
      </button>

      <ConfirmDialog
        open={errorMessage !== null}
        title={t('common.saveFailed')}
        message={errorMessage ?? ''}
        actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setErrorMessage(null) }]}
      />
    </div>
  )
}
