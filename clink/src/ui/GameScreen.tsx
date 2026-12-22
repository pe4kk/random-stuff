import { useMemo, useState } from 'react'
import type { BotProfile } from '../bots/profiles'
import { checkedKing, legalMoves, toFrenchSan, type Color, type Game } from '../core/game'
import { trackPieces } from '../core/pieces'
import { botOpponent } from '../opponents/opponent'
import { Board } from './Board'
import { BotPortrait } from './BotPortrait'
import { Dialog } from './Dialog'
import { outcomeText } from './labels'
import { MoveList } from './MoveList'
import { useGame } from './useGame'

interface Props {
  bot: BotProfile
  human: Color
  onReview: (game: Game) => void
  onRematch: () => void
  onLeave: () => void
}

export function GameScreen({ bot, human, onReview, onRematch, onLeave }: Props) {
  const opponent = useMemo(() => botOpponent(bot), [bot])
  const { game, outcome, status, play, resign, retry } = useGame(opponent, human)
  const [confirm, setConfirm] = useState<'resign' | 'leave' | null>(null)

  const pieces = useMemo(() => trackPieces(game), [game])
  const moves = useMemo(() => (status === 'human' ? legalMoves(game) : []), [game, status])
  const checked = useMemo(() => checkedKing(game), [game])
  const last = game.moves.at(-1)
  const result = outcome && outcomeText(outcome, human)

  const message = {
    thinking: `${bot.name} réfléchit…`,
    human: checked ? 'Échec ! Protège ton roi.' : 'À toi de jouer',
    error: 'Le moteur s’est arrêté.',
    over: result ? `${result.title}. ${result.reason}.` : '',
  }[status]

  return (
    <main className="game">
      <section className="opponent">
        <BotPortrait bot={bot} />
        <div>
          <h1>{bot.name}</h1>
          <p>
            environ {bot.rating} Elo, {bot.style.toLowerCase()}
          </p>
        </div>
      </section>

      <Board pieces={pieces} orientation={human} moves={moves} lastMove={last} checked={checked} onMove={play} />

      <section className="panel">
        <p className={`status ${status}`} role="status">
          <span className="visually-hidden">
            {last && last.color !== human ? `${bot.name} joue ${toFrenchSan(last.san)}. ` : ''}
          </span>
          {message}
        </p>
        <MoveList moves={game.moves} />
        <div className="actions">
          {status === 'error' && (
            <button type="button" className="primary" onClick={retry}>
              Relancer le moteur
            </button>
          )}
          {outcome && game.moves.length > 0 && (
            <button type="button" className="primary wide" onClick={() => onReview(game)}>
              Analyser la partie
            </button>
          )}
          {outcome ? (
            <button type="button" onClick={onRematch}>
              Revanche
            </button>
          ) : (
            <button type="button" onClick={() => setConfirm('resign')}>
              Abandonner
            </button>
          )}
          <button type="button" onClick={() => (outcome || !game.moves.length ? onLeave() : setConfirm('leave'))}>
            Nouvelle partie
          </button>
        </div>
      </section>

      {confirm === 'resign' && !outcome && (
        <Dialog title="Abandonner la partie ?" onClose={() => setConfirm(null)}>
          <p>{bot.name} remportera la partie.</p>
          <div className="actions">
            <button type="button" onClick={() => setConfirm(null)}>
              Continuer à jouer
            </button>
            <button
              type="button"
              className="danger"
              onClick={() => {
                resign()
                setConfirm(null)
              }}
            >
              Abandonner
            </button>
          </div>
        </Dialog>
      )}
      {confirm === 'leave' && (
        <Dialog title="Quitter cette partie ?" onClose={() => setConfirm(null)}>
          <p>Elle n’est pas terminée et ne sera pas conservée.</p>
          <div className="actions">
            <button type="button" onClick={() => setConfirm(null)}>
              Continuer à jouer
            </button>
            <button type="button" className="danger" onClick={onLeave}>
              Quitter
            </button>
          </div>
        </Dialog>
      )}
    </main>
  )
}
