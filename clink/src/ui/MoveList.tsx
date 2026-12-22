import { useEffect, useRef } from 'react'
import { toFrenchSan, type PlayedMove } from '../core/game'
import { isFault, type Grade } from '../review/classify'
import { GRADE_STYLE } from './review/grades'

interface Props {
  moves: readonly PlayedMove[]
  /** Classement de chaque coup, après analyse. */
  grades?: Grade[]
  /** Coup mis en avant ; le dernier par défaut. */
  current?: number
  /** Rend les coups cliquables. */
  onSelect?: (index: number) => void
}

export function MoveList({ moves, grades, current = moves.length - 1, onSelect }: Props) {
  const list = useRef<HTMLOListElement>(null)
  useEffect(() => {
    const el = list.current
    if (!el) return
    const target = el.querySelector<HTMLElement>('.latest')?.closest('li')
    // On ne déplace que la liste, jamais la page (contrairement à scrollIntoView).
    el.scrollTo({
      top: target ? target.offsetTop - (el.clientHeight - target.offsetHeight) / 2 : 0,
      left: target ? target.offsetLeft - (el.clientWidth - target.offsetWidth) / 2 : 0,
    })
  }, [moves.length, current])

  if (!moves.length) return <p className="moves-empty">Les coups s’afficheront ici.</p>

  const rounds = Array.from({ length: Math.ceil(moves.length / 2) }, (_, i) => moves.slice(i * 2, i * 2 + 2))
  return (
    <ol className="moves" ref={list} tabIndex={onSelect ? undefined : 0} aria-label="Liste des coups">
      {rounds.map((round, i) => (
        <li key={i}>
          <span className="number">{i + 1}.</span>
          {round.map((move, j) => {
            const index = i * 2 + j
            const className = index === current ? 'move latest' : 'move'
            const grade = grades?.[index]
            const text = toFrenchSan(move.san)
            if (!onSelect) {
              return (
                <span key={j} className={className} data-san={move.san}>
                  {text}
                </span>
              )
            }
            return (
              <button
                key={j}
                type="button"
                className={className}
                data-san={move.san}
                data-grade={grade}
                aria-current={index === current ? 'step' : undefined}
                aria-label={grade && `${text}, ${GRADE_STYLE[grade].label}`}
                onClick={() => onSelect(index)}
              >
                {text}
                {grade && isFault(grade) && (
                  <b style={{ color: GRADE_STYLE[grade].color }}> {GRADE_STYLE[grade].symbol}</b>
                )}
              </button>
            )
          })}
        </li>
      ))}
    </ol>
  )
}
