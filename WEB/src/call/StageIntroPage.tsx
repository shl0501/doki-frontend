import type { StageIntroPage as StageIntroPageModel } from '../api/types'
import { TypedText } from './TypedText'
import './StageIntroPage.css'

/**
 * 통화에 들어가기 전 넘겨 읽는 소개 한 장 — iOS `StageIntroPageView` 대응.
 *
 * 글자만 있다. 배경(영상 한 벌 또는 사진 한 장)은 `CallStorylineSheet` 가 소개 장들 뒤에 한 번만
 * 깐다(iOS c81d6ec) — 장마다 사진을 깔면 넘길 때마다 새 파일을 받느라 검은 판이 보였다. 장마다
 * 다른 것은 글자뿐이다.
 *
 * 제목이 다 떨어진 뒤에 본문이 시작한다 — 같이 흐르면 어디를 읽어야 할지 흩어진다.
 */
interface StageIntroPageProps {
  page: StageIntroPageModel
  /** 이 장이 지금 보이는 장인가. 타이핑 연출은 보일 때만 시작한다. */
  isActive: boolean
}

export function StageIntroPage({ page, isActive }: StageIntroPageProps) {
  const body = page.body ?? ''
  const titleLength = Array.from(page.title).length
  return (
    <div className="stage-intro">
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
  )
}
