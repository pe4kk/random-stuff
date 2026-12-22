import { Chess } from 'chess.js'
import { winProbability, type Score } from '../core/evaluation'
import { toUci, type Color, type Game, type PlayedMove } from '../core/game'
import type { PositionAnalysis } from './analyze'
import { classifyMove, isFault, type Grade } from './classify'
import { explainMove, type Fact } from './explain'

export interface ReviewedMove {
  move: PlayedMove
  grade: Grade
  loss: number
  facts: Fact[]
  /** Coup recommandé à la place, en UCI. `null` si le coup joué convient déjà. */
  better: string | null
  /** Suite recommandée, en notation internationale numérotée. */
  recommended: string | null
  /** Suite calculée après le coup joué, seulement si c'est une faute. */
  consequence: string | null
}

export interface ReviewedPosition {
  score: Score
  turn: Color
  /** Probabilité de gain des Blancs, de 0 à 1. */
  whiteChances: number
}

/** Résultat complet et sérialisable : il pourra être sauvegardé ou transmis à une IA. */
export interface Review {
  /** Une position de plus que de coups : la première est celle de départ. */
  positions: ReviewedPosition[]
  moves: ReviewedMove[]
}

export function buildReview(game: Game, analyses: PositionAnalysis[]): Review {
  const fens = [game.startFen, ...game.moves.map((m) => m.fen)]
  const positions = analyses.map(({ score }, i): ReviewedPosition => {
    const turn: Color = fens[i]!.split(' ')[1] === 'b' ? 'b' : 'w'
    const chances = winProbability(score)
    return { score, turn, whiteChances: turn === 'w' ? chances : 1 - chances }
  })
  const moves = game.moves.map((move, i): ReviewedMove => {
    const [fenBefore, before, after] = [fens[i]!, analyses[i]!, analyses[i + 1]!]
    const isEngineChoice = before.line[0] === toUci(move)
    const { grade, loss } = classifyMove({ before: before.score, after: after.score, isEngineChoice })
    const showBetter = grade !== 'best' && before.line.length > 0
    return {
      move,
      grade,
      loss,
      facts: explainMove({ fenBefore, move, grade, before, after }),
      better: showBetter ? before.line[0]! : null,
      recommended: showBetter ? formatLine(fenBefore, before.line) : null,
      consequence: isFault(grade) && after.line.length ? formatLine(move.fen, after.line) : null,
    }
  })
  return { positions, moves }
}

/** « 12. Nf3 Nc6 13. Bb5 », ou « 12… Nc6 13. Bb5 » si les Noirs commencent. */
export function formatLine(fen: string, line: string[], length = 6): string {
  const chess = new Chess(fen)
  return line
    .slice(0, length)
    .map((uci, i) => {
      const number = chess.moveNumber()
      const prefix = chess.turn() === 'w' ? `${number}. ` : i === 0 ? `${number}… ` : ''
      return prefix + chess.move(uci).san
    })
    .join(' ')
}
