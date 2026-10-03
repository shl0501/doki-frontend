import type { StageIntroPanel } from '../api/types'
const knownTypes = new Set(['MONOLOGUE', 'PHOTO', 'TRANSITION', 'MESSAGE', 'CHOICE', 'ARRIVAL'])
export function knownStoryPanels(panels: StageIntroPanel[]): StageIntroPanel[] {
  return [...panels].sort((a,b) => a.no - b.no).filter(p => knownTypes.has(p.type)
    && (p.type !== 'CHOICE' || (p.choices?.length ?? 0) >= 2))
}
export function availableStoryPanels(panels: StageIntroPanel[], choices: Record<number, string>): StageIntroPanel[] {
  const result: StageIntroPanel[] = []
  for (const panel of knownStoryPanels(panels)) {
    result.push(panel)
    if (panel.type === 'CHOICE' && !panel.choices?.some(c => c.id === choices[panel.no])) break
  }
  return result
}
