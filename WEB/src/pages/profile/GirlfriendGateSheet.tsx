import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { useLocale } from '../../i18n/LocaleProvider'
import type { AppLocale } from '../../i18n/locale'

/**
 * 여자친구가 되기 전에 "너에게만" 글을 누르면 뜨는 안내.
 *
 * 예전에는 탭 자체가 "여자친구가 되면 보여줄게" 문구뿐이라 무엇이 기다리는지도 몰랐다.
 * 이제 탭에는 흐린 미리보기 격자가 보이고, 칸을 누르면 여기서 여는 조건(여자친구 단계,
 * 유료면 그 뒤 크레딧)과 관계를 올리는 길(통화)을 함께 알려 준다.
 *
 * 미리보기는 서버가 준 **흐린 사본**만 쓴다 — 원본·선명한 축소본은 서버가 애초에 안 준다.
 */
interface GirlfriendGateSheetProps {
  open: boolean
  /** 서버가 준 흐린 미리보기. 없으면 무늬만 깐다. */
  previewUrl: string | null
  /** 유료 글이면 여자친구가 된 뒤 열 때 드는 크레딧. 무료면 null. */
  price: number | null
  callEnabled: boolean
  onClose: () => void
  onStartCall: () => void
}

function pick(locale: AppLocale, text: { ko: string; ja: string; hi: string; en: string }): string {
  if (locale === 'ko-KR') return text.ko
  if (locale === 'ja-JP') return text.ja
  if (locale === 'hi-IN') return text.hi
  return text.en
}

export function GirlfriendGateSheet({
  open,
  previewUrl,
  price,
  callEnabled,
  onClose,
  onStartCall,
}: GirlfriendGateSheetProps) {
  const { locale } = useLocale()

  return (
    <Sheet open={open} onClose={onClose} detent="auto" tone="dark">
      <div className="gf-gate">
        <div className="gf-gate__preview">
          {previewUrl ? (
            <img src={previewUrl} alt="" draggable={false} />
          ) : (
            <div className="gf-gate__preview-fallback" />
          )}
          <span className="gf-gate__preview-lock">
            <Icon name="lock" size={20} filled bold />
          </span>
        </div>

        <span className="gf-gate__badge">
          <Icon name="favorite" size={11} filled />
          {pick(locale, { ko: '여자친구 전용', ja: '恋人限定', hi: 'सिर्फ़ गर्लफ्रेंड के लिए', en: 'Girlfriend only' })}
        </span>

        <h2 className="gf-gate__title">
          {pick(locale, {
            ko: '여자친구가 되면 볼 수 있어요',
            ja: '恋人になると見られます',
            hi: 'गर्लफ्रेंड बनने पर देख सकेंगे',
            en: 'Become her girlfriend to see this',
          })}
        </h2>
        <p className="gf-gate__body">
          {price !== null
            ? pick(locale, {
                ko: `여자친구가 된 뒤 ${price}크레딧으로 열 수 있는 유료 게시물이에요.`,
                ja: `恋人になった後、${price}クレジットで開ける有料投稿です。`,
                hi: `गर्लफ्रेंड बनने के बाद ${price} क्रेडिट से खुलने वाली प्रीमियम पोस्ट है।`,
                en: `A premium post you can unlock for ${price} credits once you're her girlfriend.`,
              })
            : pick(locale, {
                ko: '여자친구가 되면 바로 열려요.',
                ja: '恋人になるとすぐに開きます。',
                hi: 'गर्लफ्रेंड बनते ही खुल जाएगी।',
                en: "It opens as soon as you're her girlfriend.",
              })}
          <br />
          {pick(locale, {
            ko: '통화하며 관계를 올려 보세요.',
            ja: '通話で関係を深めましょう。',
            hi: 'कॉल के ज़रिए रिश्ता आगे बढ़ाएँ।',
            en: 'Build your relationship through calls.',
          })}
        </p>

        <button
          type="button"
          className="gf-gate__cta pressable"
          disabled={!callEnabled}
          onClick={onStartCall}
        >
          <Icon name={callEnabled ? 'favorite' : 'videocam_off'} size={16} filled />
          {callEnabled
            ? pick(locale, { ko: '통화로 관계 올리기', ja: '通話で関係を深める', hi: 'कॉल से रिश्ता बढ़ाएँ', en: 'Call to get closer' })
            : pick(locale, { ko: '통화 준비 중', ja: '通話準備中', hi: 'कॉल की तैयारी हो रही है', en: 'Calls coming soon' })}
        </button>
        <button type="button" className="gf-gate__close" onClick={onClose}>
          {pick(locale, { ko: '닫기', ja: '閉じる', hi: 'बंद करें', en: 'Close' })}
        </button>
      </div>
    </Sheet>
  )
}
