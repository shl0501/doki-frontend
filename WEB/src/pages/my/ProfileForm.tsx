import './ProfileForm.css'
import { useLocale } from '../../i18n/LocaleProvider'
import type { AppLocale } from '../../i18n/locale'

/**
 * 닉네임·생년월일·성별 입력 — iOS `ProfileSetupView`/`ProfileEditView` 가 같은 세 필드를 그린다.
 *
 * 생년월일은 `<input type="date">` 의 "yyyy-MM-dd" 문자열을 그대로 들고 다닌다(서버 형식과 같다).
 * 기본값을 스크롤이 적은 자리(2000-01-01)에 둔다. 오늘 날짜에서 시작하면 다들 한참 돌린다.
 */
export const GENDER_OPTIONS: { id: string; title: string }[] = [
  { id: 'female', title: '여성' },
  { id: 'male', title: '남성' },
  { id: 'none', title: '선택 안 함' },
]

export const DEFAULT_BIRTH_DATE = '2000-01-01'

export function latestAllowedBirthDate(): string {
  const now = new Date()
  const year = now.getFullYear() - 16
  const month = String(now.getMonth() + 1).padStart(2, '0')
  const day = String(now.getDate()).padStart(2, '0')
  return `${year}-${month}-${day}`
}

/** 가입 가능한 생년월일을 화면에서 먼저 알려 주되, 최종 검증은 서버가 담당한다. */
export function validateBirthDate(value: string, locale: AppLocale = 'ko-KR'): string | null {
  if (!value) return locale === 'ko-KR' ? '생년월일을 입력해 주세요.' : locale === 'ja-JP' ? '生年月日を入力してください。' : locale === 'hi-IN' ? 'अपनी जन्मतिथि डालें।' : locale === 'es-ES' ? 'Ingresa tu fecha de nacimiento.' : 'Please enter your date of birth.'
  if (value < '1900-01-01') return locale === 'ko-KR' ? '1900년생 이후부터 가입할 수 있습니다.' : locale === 'ja-JP' ? '1900年以降に生まれた方が登録できます。' : locale === 'hi-IN' ? 'जन्म वर्ष 1900 या उसके बाद का होना चाहिए।' : locale === 'es-ES' ? 'Tu año de nacimiento debe ser 1900 o posterior.' : 'Your birth year must be 1900 or later.'
  if (value > latestAllowedBirthDate()) return locale === 'ko-KR' ? '만 16세 이상만 가입할 수 있습니다.' : locale === 'ja-JP' ? '16歳以上の方のみ登録できます。' : locale === 'hi-IN' ? 'आपकी उम्र कम से कम 16 वर्ष होनी चाहिए।' : locale === 'es-ES' ? 'Debes tener al menos 16 años.' : 'You must be at least 16 years old.'
  return null
}

export interface ProfileFormValue {
  nickname: string
  birthDate: string
  gender: string
}

interface ProfileFormProps {
  value: ProfileFormValue
  onChange: (value: ProfileFormValue) => void
  disabled?: boolean
  autoFocusNickname?: boolean
}

export function ProfileForm({ value, onChange, disabled = false, autoFocusNickname = false }: ProfileFormProps) {
  const { t } = useLocale()
  return (
    <div className="profile-form">
      <label className="profile-form__field">
        <span className="profile-form__label">{t('닉네임')}</span>
        <input
          className="profile-form__input"
          type="text"
          placeholder={t('2~20자')}
          value={value.nickname}
          maxLength={20}
          autoCapitalize="none"
          autoComplete="nickname"
          autoFocus={autoFocusNickname}
          disabled={disabled}
          onChange={(event) => onChange({ ...value, nickname: event.target.value })}
        />
      </label>

      <label className="profile-form__field">
        <span className="profile-form__label">{t('생년월일')}</span>
        <input
          className="profile-form__input profile-form__date"
          type="date"
          value={value.birthDate}
          min="1900-01-01"
          max={latestAllowedBirthDate()}
          disabled={disabled}
          onChange={(event) => onChange({ ...value, birthDate: event.target.value })}
        />
      </label>

      <div className="profile-form__field">
        <span className="profile-form__label">{t('성별')}</span>
        <div className="profile-form__genders" role="radiogroup" aria-label={t('성별')}>
          {GENDER_OPTIONS.map((option) => {
            const selected = value.gender === option.id
            return (
              <button
                key={option.id}
                type="button"
                role="radio"
                aria-checked={selected}
                className={`profile-form__gender${selected ? ' is-selected' : ''}`}
                disabled={disabled}
                onClick={() => onChange({ ...value, gender: option.id })}
              >
                {t(option.title)}
              </button>
            )
          })}
        </div>
      </div>
    </div>
  )
}
