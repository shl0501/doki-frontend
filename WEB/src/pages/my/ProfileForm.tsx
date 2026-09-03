import './ProfileForm.css'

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

function todayIso(): string {
  const now = new Date()
  const y = now.getFullYear()
  const m = String(now.getMonth() + 1).padStart(2, '0')
  const d = String(now.getDate()).padStart(2, '0')
  return `${y}-${m}-${d}`
}

export function ProfileForm({ value, onChange, disabled = false, autoFocusNickname = false }: ProfileFormProps) {
  return (
    <div className="profile-form">
      <label className="profile-form__field">
        <span className="profile-form__label">닉네임</span>
        <input
          className="profile-form__input"
          type="text"
          placeholder="2~20자"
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
        <span className="profile-form__label">생년월일</span>
        <input
          className="profile-form__input profile-form__date"
          type="date"
          value={value.birthDate}
          max={todayIso()}
          disabled={disabled}
          onChange={(event) => onChange({ ...value, birthDate: event.target.value })}
        />
      </label>

      <div className="profile-form__field">
        <span className="profile-form__label">성별</span>
        <div className="profile-form__genders" role="radiogroup" aria-label="성별">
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
                {option.title}
              </button>
            )
          })}
        </div>
      </div>
    </div>
  )
}
