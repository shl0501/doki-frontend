import { useEffect, useState } from 'react'
import { moderationApi, type BlockedCharacter } from '../../api/moderationApi'
import { Sheet } from '../../components/Sheet'
import { useLocale } from '../../i18n/LocaleProvider'
import './SettingsSheets.css'

/** 설정 > 차단 목록 — iOS `BlockedListView` 대응. 차단한 캐릭터를 보고 해제한다. */
interface BlockedListSheetProps {
  open: boolean
  onClose: () => void
}

export function BlockedListSheet({ open, onClose }: BlockedListSheetProps) {
  const { locale, t } = useLocale()
  const [blocks, setBlocks] = useState<BlockedCharacter[]>([])
  const [isLoaded, setIsLoaded] = useState(false)

  useEffect(() => {
    if (!open) return
    let cancelled = false
    setIsLoaded(false)
    void moderationApi.blockedCharacters().then((rows) => {
      if (cancelled) return
      setBlocks(rows)
      setIsLoaded(true)
    })
    return () => {
      cancelled = true
    }
  }, [open])

  const unblock = async (block: BlockedCharacter) => {
    // 화면을 먼저 바꾸고 서버에 보낸다. 실패하면 되돌린다.
    const removed = blocks
    setBlocks((current) => current.filter((row) => row.character_id !== block.character_id))
    const ok = await moderationApi.unblock(block.character_id)
    if (!ok) setBlocks(removed)
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <h2>{t('차단 목록')}</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            {t('닫기')}
          </button>
        </div>

        <div className="settings-sheet__stack">
          {isLoaded && blocks.length === 0 && (
            <p className="settings-sheet__empty">{t('차단한 캐릭터가 없습니다')}</p>
          )}
          {blocks.map((block) => (
            <div key={block.character_id} className="settings-sheet__card settings-sheet__toggle-row">
              <strong className="settings-sheet__row-title">{block.name ?? (locale === 'ko-KR' ? `캐릭터 ${block.character_id}` : locale === 'ja-JP' ? `キャラクター ${block.character_id}` : locale === 'hi-IN' ? `किरदार ${block.character_id}` : locale === 'es-ES' ? `Personaje ${block.character_id}` : `Character ${block.character_id}`)}</strong>
              <button type="button" className="settings-sheet__capsule" onClick={() => void unblock(block)}>
                {t('차단 해제')}
              </button>
            </div>
          ))}
        </div>
      </div>
    </Sheet>
  )
}
