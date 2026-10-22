import { useId, useRef, useState } from 'react'
import { Icon } from '../components/Icon'
import { useLocale } from '../i18n/LocaleProvider'
import type { ReplySuggestionItem } from '../api/replySuggestionsApi'
import './CallReplySuggestions.css'

/** Both layouts select a draft; only the normal send button submits it. */
export function CallReplySuggestions({ items, loading = false, onPick }: {
  items: ReadonlyArray<ReplySuggestionItem>
  loading?: boolean
  onPick: (text: string) => void
}) {
  const { t } = useLocale()
  const [expanded, setExpanded] = useState(false)
  const id = useId()
  const trigger = useRef<HTMLButtonElement>(null)
  if (!loading && items.length === 0) return null
  const close = () => { setExpanded(false); trigger.current?.focus() }
  return <div className="call-replies" onKeyDown={event => { if (event.key === 'Escape') { event.stopPropagation(); close() } }}>
    {expanded && items.length > 0 && <section id={id} className="call-replies__panel" aria-label={t('call.reply.title')}>
      <header><strong>{t('call.reply.prompt')}</strong><button type="button" aria-label={t('call.reply.closeAria')} onClick={close}><Icon name="close" size={22} /></button></header>
      <div className="call-replies__cards">{items.slice(0, 3).map((item, index) => <button type="button" key={item.id} onClick={() => { setExpanded(false); onPick(item.text) }}><small>{String(index + 1).padStart(2, '0')}</small><span>{item.text}</span></button>)}</div>
      <p>{t('call.reply.hint')}</p>
    </section>}
    <button ref={trigger} type="button" className="call-replies__trigger" disabled={loading} aria-expanded={expanded && items.length > 0} aria-controls={expanded ? id : undefined} onClick={() => setExpanded(value => !value)}>
      <Icon name="auto_awesome" size={18} /><strong>{t(loading ? 'call.reply.loading' : 'call.reply.title')}</strong>{!loading && <><small>{items.length}</small><Icon name={expanded ? 'expand_more' : 'expand_less'} size={18} /></>}
    </button>
  </div>
}
