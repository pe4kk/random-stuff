import { useState, type PointerEvent } from 'react'
import { toFrenchSan } from '../../core/game'
import { isFault } from '../../review/classify'
import type { Review } from '../../review/review'
import { formatScore } from './format'
import { GRADE_STYLE, GradeBadge } from './grades'

/** « 12. Cf3 » ou « 12… Cf6 » pour le coup qui mène à la position `ply`. */
export const moveTitle = (review: Review, ply: number): string => {
  const move = review.moves[ply - 1]?.move
  if (!move) return 'Position de départ'
  const [, turn, , , , next] = move.fen.split(' ')
  return turn === 'b' ? `${next}. ${toFrenchSan(move.san)}` : `${Number(next) - 1}… ${toFrenchSan(move.san)}`
}

interface Props {
  review: Review
  ply: number
  onSelect: (ply: number) => void
}

/** Probabilité de gain des Blancs au fil de la partie. La liste des coups en est la version texte. */
export function EvalGraph({ review, ply, onSelect }: Props) {
  const [hover, setHover] = useState<number | null>(null)
  const { positions, moves } = review
  const last = positions.length - 1
  const x = (i: number) => (last ? (i / last) * 100 : 0)
  const y = (i: number) => (1 - positions[i]!.whiteChances) * 100
  const curve = positions.map((_, i) => `${x(i)},${y(i)}`).join(' L')

  const plyAt = (e: PointerEvent<HTMLDivElement>) => {
    const box = e.currentTarget.getBoundingClientRect()
    return Math.max(0, Math.min(last, Math.round(((e.clientX - box.left) / box.width) * last)))
  }

  return (
    <figure className="graph">
      <figcaption>Chances de gain</figcaption>
      <div
        className="plot"
        role="img"
        aria-label="Courbe des chances de gain des Blancs pendant la partie. Le détail est dans la liste des coups."
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId)
          onSelect(plyAt(e))
        }}
        onPointerMove={(e) => {
          setHover(plyAt(e))
          if (e.buttons) onSelect(plyAt(e))
        }}
        onPointerLeave={() => setHover(null)}
        onPointerCancel={() => setHover(null)}
      >
        <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
          <path className="area" d={`M0,100 L${curve} L100,100 Z`} />
          <path className="middle" d="M0,50 H100" />
          <path className="curve" d={`M${curve}`} />
          {hover !== null && <path className="hover" d={`M${x(hover)},0 V100`} />}
          <path className="cursor" d={`M${x(ply)},0 V100`} />
        </svg>
        <span className="side top">Les Blancs gagnent</span>
        <span className="side bottom">Les Noirs gagnent</span>
        {moves.map(({ grade }, i) =>
          isFault(grade) ? (
            <i
              key={i}
              className="fault"
              style={{ left: `${x(i + 1)}%`, top: `${y(i + 1)}%`, background: GRADE_STYLE[grade].color }}
            />
          ) : null,
        )}
        <i className="here" style={{ left: `${x(ply)}%`, top: `${y(ply)}%` }} />
        {hover !== null && (
          <div className="tooltip" style={{ left: `clamp(80px, ${x(hover)}%, 100% - 80px)` }}>
            {hover > 0 && <GradeBadge grade={moves[hover - 1]!.grade} />}
            <span>
              {moveTitle(review, hover)} <strong>{formatScore(positions[hover]!)}</strong>
            </span>
          </div>
        )}
      </div>
    </figure>
  )
}
