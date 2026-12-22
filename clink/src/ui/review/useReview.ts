import { useCallback, useEffect, useState } from 'react'
import type { Game } from '../../core/game'
import { getEngine } from '../../engine/browser'
import { analyzeGame } from '../../review/analyze'
import { buildReview, type Review } from '../../review/review'

type State =
  | { status: 'running'; done: number; total: number }
  | { status: 'ready'; review: Review }
  | { status: 'error' }

/** Lance l'analyse de la partie et suit sa progression. Quitter l'écran l'interrompt. */
export function useReview(game: Game) {
  const [attempt, setAttempt] = useState(0)
  const [state, setState] = useState<State>({ status: 'running', done: 0, total: game.moves.length + 1 })

  useEffect(() => {
    const abort = new AbortController()
    const { signal } = abort
    const onProgress = (done: number, total: number) => {
      if (!signal.aborted) setState({ status: 'running', done, total })
    }
    analyzeGame(game, getEngine(), { signal, onProgress })
      .then((analyses) => {
        if (!signal.aborted) setState({ status: 'ready', review: buildReview(game, analyses) })
      })
      .catch((reason: unknown) => {
        if (signal.aborted) return
        console.error(reason)
        setState({ status: 'error' })
      })
    return () => abort.abort()
  }, [game, attempt])

  return { state, retry: useCallback(() => setAttempt((n) => n + 1), []) }
}
