import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import character from '../../../../docs/character-proposals/yoon-seoa/character.json'
import portrait from '../../../../docs/character-proposals/yoon-seoa/portrait-v1.png'
import './YoonSeoaPreviewPage.css'

/** Web-only introduction. This proposal has no server character ID or call assets yet. */
export default function YoonSeoaPreviewPage() {
  const navigate = useNavigate()
  const [stageIndex, setStageIndex] = useState(0)
  const stage = character.stages[stageIndex]

  return (
    <main className="seoa-preview">
      <button className="seoa-preview__back" type="button" onClick={() => navigate('/explore')}>
        ← 탐색으로
      </button>
      <div className="seoa-preview__layout">
        <div className="seoa-preview__portrait">
          <img src={portrait} alt="비 오는 저녁 카페에 앉아 있는 윤서아" />
          <div className="seoa-preview__identity">
            <span className="seoa-preview__eyebrow">WEB CHARACTER PREVIEW</span>
            <h1>{character.name} <small>{character.age}</small></h1>
            <p>{character.occupation}</p>
          </div>
        </div>
        <div className="seoa-preview__content">
          <span className="seoa-preview__status">웹에서 먼저 공개 · 이야기 미리보기</span>
          <h2>{character.tagline}</h2>
          <p className="seoa-preview__intro">{character.profile.short}</p>
          <div className="seoa-preview__facts">
            {character.profile.publicFacts.map((fact) => <p key={fact}>{fact}</p>)}
          </div>
          <section className="seoa-preview__story" aria-label="윤서아의 이야기">
            <h3>세 번의 만남</h3>
            <div className="seoa-preview__tabs" role="tablist" aria-label="이야기 단계">
              {character.stages.map((item, index) => (
                <button
                  key={item.number}
                  type="button"
                  role="tab"
                  aria-selected={stageIndex === index}
                  aria-controls="seoa-preview-stage"
                  onClick={() => setStageIndex(index)}
                >
                  {item.number} · {item.title}
                </button>
              ))}
            </div>
            <div id="seoa-preview-stage" role="tabpanel" className="seoa-preview__stage">
              <h4>{stage.title}</h4>
              <p className="seoa-preview__place">{stage.place}</p>
              <p>{stage.setup}</p>
              <blockquote>“{stage.opening}”</blockquote>
            </div>
          </section>
          <p className="seoa-preview__notice">지금은 캐릭터 소개와 이야기만 볼 수 있어요. 대화와 통화는 준비 중입니다.</p>
        </div>
      </div>
    </main>
  )
}
