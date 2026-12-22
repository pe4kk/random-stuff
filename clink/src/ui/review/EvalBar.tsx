import type { Color } from '../../core/game'
import type { ReviewedPosition } from '../../review/review'
import { formatScore } from './format'

/** Part claire : probabilité de gain des Blancs. */
export function EvalBar({ position, orientation }: { position: ReviewedPosition; orientation: Color }) {
  const text = formatScore(position)
  const percent = position.whiteChances * 100
  // La valeur s'écrit du côté du camp qui a l'avantage.
  const whiteAhead = percent >= 50
  return (
    <div
      className={`eval-bar ${orientation === 'w' ? '' : 'flipped'}`}
      role="img"
      aria-label={`Évaluation ${text}, environ ${Math.round(percent)} % de chances pour les Blancs`}
    >
      <div className="eval-white" style={{ height: `${percent}%` }} />
      <span className={whiteAhead ? 'ahead-white' : 'ahead-black'}>{text}</span>
    </div>
  )
}
