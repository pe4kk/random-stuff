import { Chess } from 'chess.js'
import { winProbability, type Score } from '../core/evaluation'
import { currentFen, fromUci, newGame, playMove, toUci, type Game, type MoveInput } from '../core/game'
import type { Engine, SearchRequest } from '../engine/engine'
import type { EngineLine } from '../engine/uci'
import type { BotProfile, HumanLikeStrength } from './profiles'

export type Random = () => number

const pick = <T>(items: readonly T[], random: Random): T =>
  items[Math.min(items.length - 1, Math.floor(random() * items.length))]!

/** Coup tiré des débuts favoris du bot, ou `null` dès que la partie en sort. */
export function openingMove(openings: string[], game: Game, random: Random): string | null {
  if (game.startFen !== newGame().startFen) return null
  const played = game.moves.map((m) => m.san)
  const next = openings
    .map((line) => line.split(' '))
    .filter((line) => line.length > played.length && played.every((san, i) => san === line[i]))
    .map((line) => line[played.length]!)
  return next.length ? pick(next, random) : null
}

const cappedCentipawns = (score: Score) =>
  score.kind === 'mate' ? Math.sign(score.value) * 2000 : Math.max(-2000, Math.min(2000, score.value))

/**
 * Coût d'un candidat par rapport au meilleur. Surtout la perte de probabilité de gain, plus une
 * petite part de centipions : sans elle, un bot qui gagne largement jouerait au hasard sans conclure.
 */
const cost = (best: Score, score: Score) =>
  winProbability(best) -
  winProbability(score) +
  Math.max(0, cappedCentipawns(best) - cappedCentipawns(score)) / 8000

/** Attirance du bot pour un coup, selon son style. */
function appeal(game: Game, uci: string, taste: HumanLikeStrength['taste']): number {
  const move = playMove(game, fromUci(uci))?.moves.at(-1)
  if (!move) return 0
  return (
    (move.captured ? (taste.capture ?? 0) : (taste.quiet ?? 0)) +
    (/[+#]$/.test(move.san) ? (taste.check ?? 0) : 0) +
    (move.rook ? (taste.castle ?? 0) : 0) +
    (move.piece === 'p' ? (taste.pawn ?? 0) : 0)
  )
}

/** Choisit un coup d'allure humaine parmi les candidats de Stockfish. */
export function pickHumanLike(
  game: Game,
  lines: EngineLine[],
  strength: HumanLikeStrength,
  random: Random,
): string {
  const best = lines[0]
  if (!best) throw new Error('Aucun coup candidat')

  const { within, chance } = strength.mateVision
  const seesMate = best.score.kind === 'mate' && best.score.value > 0 && best.score.value <= within
  if (seesMate && random() < chance) return best.pv[0]!

  if (random() < strength.blunderRate) return pick(lines, random).pv[0]!

  // Tirage pondéré : moins un coup coûte, plus il a de chances d'être choisi.
  const weights = lines.map((line) =>
    Math.exp((appeal(game, line.pv[0]!, strength.taste) - cost(best.score, line.score)) / strength.temperature),
  )
  let target = random() * weights.reduce((a, b) => a + b, 0)
  for (const [i, weight] of weights.entries()) {
    target -= weight
    if (target < 0) return lines[i]!.pv[0]!
  }
  return best.pv[0]!
}

export async function chooseBotMove(
  bot: BotProfile,
  game: Game,
  engine: Engine,
  options: { signal?: AbortSignal; random?: Random } = {},
): Promise<string> {
  const random = options.random ?? Math.random
  const { strength } = bot

  const san = openingMove(bot.openings, game, random)
  if (san) return toUci(new Chess(currentFen(game)).move(san) as MoveInput)

  const base = { startFen: game.startFen, moves: game.moves.map(toUci) }
  const request: SearchRequest =
    strength.kind === 'candidates'
      ? { ...base, limit: { depth: strength.depth }, multiPv: strength.candidates }
      : strength.kind === 'elo'
        ? { ...base, limit: { movetime: strength.movetime }, elo: strength.elo }
        : { ...base, limit: { movetime: strength.movetime } }

  const { bestMove, lines } = await engine.search(request, options.signal)
  if (strength.kind === 'candidates' && lines.length) return pickHumanLike(game, lines, strength, random)
  if (!bestMove) throw new Error(`Aucun coup trouvé dans ${currentFen(game)}`)
  return bestMove
}
