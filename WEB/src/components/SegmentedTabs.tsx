import { Icon } from './Icon'
import './SegmentedTabs.css'

/**
 * 한 줄짜리 세그먼트. iOS `ChatListView.relationTabBar` 대응.
 *
 * 선택된 쪽만 은은하게 색을 얹어 구분하고, 나머지는 배경에 묻어 화면이 조용하게 유지된다.
 */
export interface SegmentItem<Id extends string> {
  id: Id
  label: string
  /** Material Symbols 이름 */
  icon?: string
  count?: number
  /** 선택됐을 때 쓸 액센트. CSS 색 값. */
  tint?: string
}

interface SegmentedTabsProps<Id extends string> {
  items: SegmentItem<Id>[]
  value: Id
  onChange: (id: Id) => void
  className?: string
}

export function SegmentedTabs<Id extends string>({
  items,
  value,
  onChange,
  className,
}: SegmentedTabsProps<Id>) {
  return (
    <div className={`segtabs${className ? ` ${className}` : ''}`} role="tablist">
      {items.map((item) => {
        const selected = item.id === value
        const tint = item.tint ?? 'var(--primary-text)'
        return (
          <button
            key={item.id}
            type="button"
            role="tab"
            aria-selected={selected}
            className={`segtabs__item${selected ? ' is-selected' : ''}`}
            style={selected ? ({ '--seg-tint': tint } as React.CSSProperties) : undefined}
            onClick={() => onChange(item.id)}
          >
            {item.icon && (
              <Icon
                name={item.icon}
                size={14}
                filled
                bold
                color={selected ? tint : 'var(--secondary-text)'}
              />
            )}
            <span className="segtabs__label">{item.label}</span>
            {item.count !== undefined && (
              <span className="segtabs__count" style={selected ? { color: tint } : undefined}>
                {item.count}
              </span>
            )}
          </button>
        )
      })}
    </div>
  )
}
