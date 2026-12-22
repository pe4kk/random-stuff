import { useEffect, useMemo, useState } from 'react'
import type { BotProfile } from '../../bots/profiles'
import { checkedKing, fromUci, getOutcome, opposite, toFrenchSan, type Color, type Game } from '../../core/game'
import { trackPieces } from '../../core/pieces'
import { GRADES, isFault } from '../../review/classify'
import type { Review } from '../../review/review'
import { Board } from '../Board'
import { outcomeText } from '../labels'
import { MoveList } from '../MoveList'
import { EvalBar } from './EvalBar'
import { EvalGraph, moveTitle } from './EvalGraph'
import { factText, formatScore } from './format'
import { GRADE_STYLE, GradeBadge } from './grades'
import { useReview } from './useReview'

interface Props {
  game: Game
  bot: BotProfile
  human: Color
  onRematch: () => void
  onLeave: () => void
}

export function ReviewScreen(props: Props) {
  const { state, retry } = useReview(props.game)
  if (state.status === 'ready') return <ReviewBoard {...props} review={state.review} />

  return (
    <main className="review-wait">
      <h1>{state.status === 'error' ? 'Analyse interrompue' : 'Analyse de la partie'}</h1>
      {state.status === 'running' ? (
        <>
          <progress value={state.done} max={state.total} aria-label="Progression de l’analyse" />
          <p>
            {state.done} position{state.done > 1 ? 's' : ''} sur {state.total}. Stockfish les examine à pleine force.
          </p>
        </>
      ) : (
        <p>Le moteur s’est arrêté avant la fin.</p>
      )}
      <div className="actions">
        {state.status === 'error' && (
          <button type="button" className="primary" onClick={retry}>
            Relancer l’analyse
          </button>
        )}
        <button type="button" onClick={props.onLeave}>
          {state.status === 'error' ? 'Nouvelle partie' : 'Annuler et quitter'}
        </button>
      </div>
    </main>
  )
}

function ReviewBoard({ game, bot, human, review, onRematch, onLeave }: Props & { review: Review }) {
  const last = game.moves.length
  const [ply, setPly] = useState(0)
  const go = (target: number) => setPly(Math.max(0, Math.min(last, target)))

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.altKey || e.ctrlKey || e.metaKey) return
      const target = { ArrowLeft: ply - 1, ArrowRight: ply + 1, Home: 0, End: last }[e.key]
      if (target === undefined) return
      e.preventDefault()
      setPly(Math.max(0, Math.min(last, target)))
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [ply, last])

  const shown = useMemo<Game>(() => ({ startFen: game.startFen, moves: game.moves.slice(0, ply) }), [game, ply])
  const pieces = useMemo(() => trackPieces(shown), [shown])
  const checked = useMemo(() => checkedKing(shown), [shown])
  const reviewed = review.moves[ply - 1]
  const position = review.positions[ply]!
  const grades = useMemo(() => review.moves.map((m) => m.grade), [review])

  return (
    <main className="game review">
      <h1 className="visually-hidden">Analyse de la partie contre {bot.name}</h1>
      <div className="board-area">
        <EvalBar position={position} orientation={human} />
        <Board
          readOnly
          pieces={pieces}
          orientation={human}
          lastMove={reviewed?.move}
          checked={checked}
          arrow={reviewed?.better ? fromUci(reviewed.better) : undefined}
          badge={reviewed && { square: reviewed.move.to, content: <GradeBadge grade={reviewed.grade} /> }}
        />
      </div>

      <section className="panel">
        <nav className="steps" aria-label="Navigation dans la partie">
          <button type="button" aria-label="Début" disabled={ply === 0} onClick={() => go(0)}>
            <Chevron double />
          </button>
          <button type="button" aria-label="Coup précédent" disabled={ply === 0} onClick={() => go(ply - 1)}>
            <Chevron />
          </button>
          <button type="button" aria-label="Coup suivant" disabled={ply === last} onClick={() => go(ply + 1)}>
            <Chevron flip />
          </button>
          <button type="button" aria-label="Fin" disabled={ply === last} onClick={() => go(last)}>
            <Chevron double flip />
          </button>
        </nav>

        <div className="comment" aria-live="polite">
          {reviewed ? (
            <>
              <h2>
                <GradeBadge grade={reviewed.grade} />
                <span>
                  {moveTitle(review, ply)}
                  <small>{GRADE_STYLE[reviewed.grade].label}</small>
                </span>
                <strong>{formatScore(position)}</strong>
              </h2>
              {reviewed.facts.map((fact) => (
                <p key={fact.kind} className="fact">
                  {factText(fact)}
                </p>
              ))}
              {reviewed.recommended && (
                <p className="line best-line">
                  <span>Meilleure suite</span> {toFrenchSan(reviewed.recommended)}
                </p>
              )}
              {isFault(reviewed.grade) && reviewed.consequence && (
                <p className="line">
                  <span>Après le coup joué</span> {toFrenchSan(reviewed.consequence)}
                </p>
              )}
            </>
          ) : (
            <Summary game={game} review={review} bot={bot} human={human} />
          )}
        </div>

        <EvalGraph review={review} ply={ply} onSelect={go} />
        <MoveList moves={game.moves} grades={grades} current={ply - 1} onSelect={(index) => go(index + 1)} />

        <div className="actions">
          <button type="button" onClick={onRematch}>
            Revanche
          </button>
          <button type="button" onClick={onLeave}>
            Nouvelle partie
          </button>
        </div>
      </section>
    </main>
  )
}

/** Bilan affiché sur la position de départ. */
function Summary({ game, review, bot, human }: { game: Game; review: Review; bot: BotProfile; human: Color }) {
  const outcome = getOutcome(game)
  const count = (color: Color, grade: string) =>
    review.moves.filter((m) => m.move.color === color && m.grade === grade).length
  return (
    <>
      <h2>{outcome ? outcomeText(outcome, human).title : 'Partie en cours'}</h2>
      <table className="summary">
        <thead>
          <tr>
            <th scope="col">Coups</th>
            <th scope="col">Toi</th>
            <th scope="col">{bot.name}</th>
          </tr>
        </thead>
        <tbody>
          {GRADES.map((grade) => (
            <tr key={grade}>
              <th scope="row">
                <GradeBadge grade={grade} /> {GRADE_STYLE[grade].label}
              </th>
              <td>{count(human, grade)}</td>
              <td>{count(opposite(human), grade)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  )
}

function Chevron({ double, flip }: { double?: boolean; flip?: boolean }) {
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true" style={flip ? { transform: 'scaleX(-1)' } : undefined}>
      <path d={double ? 'M12 5 L5 12 L12 19 M19 5 L12 12 L19 19' : 'M15 5 L8 12 L15 19'} />
    </svg>
  )
}
