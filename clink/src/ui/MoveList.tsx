import { useEffect, useRef } from 'react'
import { toFrenchSan, type PlayedMove } from '../core/game'

export function MoveList({ moves }: { moves: readonly PlayedMove[] }) {
  const list = useRef<HTMLOListElement>(null)
  useEffect(() => {
    const el = list.current
    if (el) el.scrollTo({ top: el.scrollHeight, left: el.scrollWidth })
  }, [moves.length])

  if (!moves.length) return <p className="moves-empty">Les coups s’afficheront ici.</p>

  const rounds = Array.from({ length: Math.ceil(moves.length / 2) }, (_, i) => moves.slice(i * 2, i * 2 + 2))
  return (
    <ol className="moves" ref={list} tabIndex={0} aria-label="Liste des coups">
      {rounds.map((round, i) => (
        <li key={i}>
          <span className="number">{i + 1}.</span>
          {round.map((move, j) => (
            <span
              key={j}
              className={i * 2 + j === moves.length - 1 ? 'move latest' : 'move'}
              data-san={move.san}
            >
              {toFrenchSan(move.san)}
            </span>
          ))}
        </li>
      ))}
    </ol>
  )
}
