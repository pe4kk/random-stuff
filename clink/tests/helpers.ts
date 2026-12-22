import { Chess } from 'chess.js'
import { newGame, playMove, type Game, type MoveInput } from '../src/core/game'

/** Joue une suite de coups en notation internationale : play('e4 e5 Nf3'). */
export function play(sans: string, startFen?: string): Game {
  let game = newGame(startFen)
  const chess = new Chess(startFen)
  for (const san of sans.split(' ').filter(Boolean)) {
    const next = playMove(game, chess.move(san) as MoveInput)
    if (!next) throw new Error(`Coup refusé : ${san}`)
    game = next
  }
  return game
}

/** Générateur pseudo-aléatoire reproductible (mulberry32). */
export function seeded(seed: number): () => number {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}
