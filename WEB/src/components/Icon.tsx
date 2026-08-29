/**
 * Material Symbols Rounded 아이콘. DESIGN.md §3 의 SF Symbols 매핑표를 따른다.
 *
 * SF Symbols 의 `.fill` 변형은 여기서 `filled` prop 이 대신한다 —
 * variable font 의 FILL 축을 1 로 올리는 것과 같다.
 */
interface IconProps {
  /** Material Symbols 이름 (예: 'favorite', 'videocam') */
  name: string
  size?: number
  filled?: boolean
  bold?: boolean
  color?: string
  className?: string
  style?: React.CSSProperties
}

export function Icon({
  name,
  size = 20,
  filled = false,
  bold = false,
  color,
  className,
  style,
}: IconProps) {
  const variant = filled ? (bold ? 'ms--fill-bold' : 'ms--fill') : bold ? 'ms--bold' : ''
  return (
    <span
      className={`ms ${variant}${className ? ` ${className}` : ''}`}
      aria-hidden="true"
      style={{ fontSize: size, width: size, height: size, color, ...style }}
    >
      {name}
    </span>
  )
}
