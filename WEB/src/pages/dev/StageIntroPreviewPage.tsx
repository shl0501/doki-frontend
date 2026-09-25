import { useRef, useState } from 'react'
import { StageIntroPanels } from '../../call/StageIntroPanels'
import { SAMPLE_CHARACTERS, SAMPLE_META, SAMPLE_PANELS } from './stageIntroSamples'
import './StageIntroPreviewPage.css'

/**
 * 웹툰 스테이지 인트로 데브 미리보기 — `/dev/stage-intro` (개발 빌드 전용).
 *
 * 실서비스와 같은 컴포넌트(`StageIntroPanels`)를 폰 프레임에 물려서, 웹·iOS·AND 가
 * 공유할 디자인(툭툭 팝 등장, 속마음 말풍선, 사진 카드, 전환 라인 → 통화 버튼)을
 * 백엔드 없이 확인한다. 데이터는 검수본에서 생성한 샘플이다.
 */
export default function StageIntroPreviewPage() {
  const [charId, setCharId] = useState<string>(SAMPLE_CHARACTERS[0][0])
  const [stageNo, setStageNo] = useState(1)
  const [done, setDone] = useState(false)
  const revealNext = useRef<(() => void) | null>(null)
  const key = `${charId}-${stageNo}`
  const meta = SAMPLE_META[key]

  return (
    <div className="sip-preview" data-theme="dark">
      <header className="sip-preview__bar">
        <strong>스테이지 인트로 · 웹툰 렌더러</strong>
        <span>실제 앱 컴포넌트 미리보기 — 내리는 동작마다 패널이 툭툭 나타난다</span>
      </header>
      <div className="sip-preview__tabs">
        {SAMPLE_CHARACTERS.map(([id, name]) => (
          <button
            key={id}
            type="button"
            className={id === charId ? 'is-on' : ''}
            onClick={() => { setCharId(id); setStageNo(1); setDone(false) }}
          >
            {name}
          </button>
        ))}
      </div>
      <div className="sip-preview__tabs sip-preview__tabs--stage">
        {[1, 2, 3].map((no) => (
          <button
            key={no}
            type="button"
            className={no === stageNo ? 'is-on' : ''}
            onClick={() => { setStageNo(no); setDone(false) }}
          >
            STAGE {no}
          </button>
        ))}
      </div>

      <div className="sip-preview__phone">
        <p className="sip-preview__title">{meta?.title}</p>
        <StageIntroPanels
          key={key}
          panels={SAMPLE_PANELS[key] ?? []}
          onProgress={setDone}
          revealRef={revealNext}
        />
        <div className="sip-preview__cta-wrap">
          {done && meta?.callOpen && <p className="sip-preview__call-open">{meta.callOpen}</p>}
          <button
            type="button"
            className="sip-preview__cta"
            onClick={() => { if (!done) revealNext.current?.() }}
          >
            {done ? '도전 시작하기' : '계속'}
          </button>
        </div>
      </div>
    </div>
  )
}
