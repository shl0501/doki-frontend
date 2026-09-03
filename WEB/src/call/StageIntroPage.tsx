import type { StageIntroPage as StageIntroPageModel } from '../api/types'
import { TypedText } from './TypedText'
import './StageIntroPage.css'

/**
 * 통화에 들어가기 전 넘겨 읽는 소개 한 장 — iOS `StageIntroPageView` 대응.
 *
 * 사진이 화면을 채우고 글은 아래 어둠 위에 앉는다. 제목이 다 떨어진 뒤에 본문이 시작한다 —
 * 같이 흐르면 어디를 읽어야 할지 흩어진다.
 */
interface StageIntroPageProps {
  page: StageIntroPageModel
  /** 장에 붙은 사진이 없을 때 깔 그림. */
  fallbackImage: string | null
  /** 이 장이 지금 보이는 장인가. 타이핑 연출은 보일 때만 시작한다. */
  isActive: boolean
}

export function StageIntroPage({ page, fallbackImage, isActive }: StageIntroPageProps) {
  const image = page.image ?? fallbackImage
  const body = page.body ?? ''
  const titleLength = Array.from(page.title).length
  return (
    <div className="stage-intro">
      {image ? <img className="stage-intro__image" src={image} alt="" /> : <div className="stage-intro__image stage-intro__image--blank" />}
      <div className="stage-intro__scrim" />
      <div className="stage-intro__text">
        <TypedText className="stage-intro__title" text={page.title} perCharacter={0.04} isActive={isActive} />
        {body.length > 0 && (
          <TypedText
            className="stage-intro__body"
            text={body}
            perCharacter={0.026}
            startDelay={titleLength * 0.04 + 0.24}
            isActive={isActive}
          />
        )}
      </div>
    </div>
  )
}
