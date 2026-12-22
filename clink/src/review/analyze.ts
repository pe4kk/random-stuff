import type { Score } from '../core/evaluation'
import { getOutcome, toUci, type Game } from '../core/game'
import type { Engine } from '../engine/engine'

export interface PositionAnalysis {
  /** Du point de vue du camp au trait. */
  score: Score
  /** Meilleure suite, en UCI. Vide si la partie est terminée sur l'échiquier. */
  line: string[]
}

/** Profondeur visée ; le temps maximal évite d'attendre trop longtemps sur téléphone. */
const LIMIT = { depth: 16, movetime: 1500 }

/**
 * Évalue chaque position de la partie à pleine force, quel que soit le bot affronté.
 * Résultat : une analyse par position, de la position de départ à la dernière.
 */
export async function analyzeGame(
  game: Game,
  engine: Engine,
  options: { signal?: AbortSignal; onProgress?: (done: number, total: number) => void } = {},
): Promise<PositionAnalysis[]> {
  const total = game.moves.length + 1
  const results = new Array<PositionAnalysis>(total)
  options.onProgress?.(0, total)
  await engine.reset()
  // En partant de la fin, le moteur se souvient de ce qui arrive ensuite et juge mieux.
  for (let ply = total - 1; ply >= 0; ply--) {
    options.signal?.throwIfAborted()
    const position: Game = { startFen: game.startFen, moves: game.moves.slice(0, ply) }
    results[ply] = finished(position) ?? (await evaluate(position, engine, options.signal))
    options.onProgress?.(total - ply, total)
  }
  return results
}

/** Mat ou nulle sur l'échiquier : rien à calculer. */
function finished(position: Game): PositionAnalysis | null {
  const outcome = getOutcome(position)
  if (!outcome) return null
  // « Mat en 0 » : le camp au trait est déjà mat.
  return { score: outcome.reason === 'checkmate' ? { kind: 'mate', value: 0 } : { kind: 'cp', value: 0 }, line: [] }
}

async function evaluate(position: Game, engine: Engine, signal?: AbortSignal): Promise<PositionAnalysis> {
  // Ni `elo` ni `multiPv` : pleine force, une seule suite.
  const { lines } = await engine.search(
    { startFen: position.startFen, moves: position.moves.map(toUci), limit: LIMIT },
    signal,
  )
  const best = lines[0]
  if (!best) throw new Error('Le moteur n’a pas donné d’évaluation')
  return { score: best.score, line: best.pv }
}
