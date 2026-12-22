import { useCallback, useEffect, useMemo, useState } from 'react'
import { getOutcome, newGame, playMove, resign, turnOf, type Color, type MoveInput } from '../core/game'
import type { Opponent } from '../opponents/opponent'

/** Fait avancer une partie entre l'utilisateur et un adversaire quelconque. */
export function useGame(opponent: Opponent, human: Color) {
  const [game, setGame] = useState(() => newGame())
  const [error, setError] = useState(false)
  const outcome = useMemo(() => getOutcome(game), [game])
  const opponentToMove = !outcome && turnOf(game) !== human

  useEffect(() => {
    if (!opponentToMove || error) return
    const abort = new AbortController()
    opponent.chooseMove(game, abort.signal).then(
      (move) => {
        if (abort.signal.aborted) return
        const next = playMove(game, move)
        if (next) setGame(next)
        else setError(true)
      },
      (reason: unknown) => {
        if (abort.signal.aborted) return
        console.error(reason)
        setError(true)
      },
    )
    return () => abort.abort()
  }, [game, opponent, opponentToMove, error])

  return {
    game,
    outcome,
    status: outcome ? 'over' : error ? 'error' : opponentToMove ? 'thinking' : 'human',
    play: useCallback(
      (move: MoveInput) => setGame((g) => (turnOf(g) === human ? (playMove(g, move) ?? g) : g)),
      [human],
    ),
    resign: useCallback(() => setGame((g) => resign(g, human)), [human]),
    retry: useCallback(() => setError(false), []),
  } as const
}
