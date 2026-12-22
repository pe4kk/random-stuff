import { Chess, type Move } from 'chess.js'
import type { Color, PieceSymbol, PlayedMove, Square } from '../core/game'
import type { PositionAnalysis } from './analyze'
import { isFault, isMated, isMating, type Grade } from './classify'

/**
 * Fait vérifié par le code. Aucune interprétation : ce qui n'entre dans aucune de ces
 * catégories n'est pas expliqué.
 */
export type Fact =
  | { kind: 'checkmate' }
  | { kind: 'missed-mate'; in: number }
  | { kind: 'allowed-mate'; in: number }
  /** L'adversaire peut prendre la pièce, et rien ne peut reprendre. */
  | { kind: 'hanging'; piece: PieceSymbol; square: Square; capture: string }
  /** L'adversaire peut prendre la pièce avec une pièce qui vaut moins. */
  | { kind: 'cheaper-attacker'; piece: PieceSymbol; square: Square; attacker: PieceSymbol }
  | { kind: 'material-lost'; points: number }
  | { kind: 'missed-gain'; points: number }

export const PIECE_VALUES: Record<PieceSymbol, number> = { p: 1, n: 3, b: 3, r: 5, q: 9, k: 0 }

/** Demi-coups suivis au plus pour compter le matériel. */
const HORIZON = 8

/** Matériel du joueur moins celui de son adversaire. */
export function materialBalance(chess: Chess, color: Color): number {
  let balance = 0
  for (const piece of chess.board().flat()) {
    if (piece) balance += PIECE_VALUES[piece.type] * (piece.color === color ? 1 : -1)
  }
  return balance
}

/**
 * Matériel gagné ou perdu par `color` au bout d'une suite, mesuré seulement au calme :
 * jamais au milieu d'un échange. `null` si la suite ne permet pas de conclure.
 */
export function materialSwing(fen: string, line: string[], color: Color): number | null {
  const chess = new Chess(fen)
  const start = materialBalance(chess, color)
  let swing: number | null = null
  let previous: Move | null = null
  for (const uci of line.slice(0, HORIZON)) {
    const move = chess.move(uci)
    // La position précédente était calme si le coup suivant ne prend rien.
    if (previous && !move.captured && !move.promotion) {
      chess.undo()
      swing = materialBalance(chess, color) - start
      chess.move(uci)
    }
    previous = move
  }
  if (previous && !canCapture(chess, previous.to) && !previous.promotion) {
    swing = materialBalance(chess, color) - start
  }
  return swing
}

const canCapture = (chess: Chess, square: Square) =>
  chess.moves({ verbose: true }).some((m) => m.to === square && m.captured)

export interface MoveToExplain {
  fenBefore: string
  move: PlayedMove
  grade: Grade
  before: PositionAnalysis
  after: PositionAnalysis
}

export function explainMove({ fenBefore, move, grade, before, after }: MoveToExplain): Fact[] {
  if (after.score.kind === 'mate' && after.score.value === 0) return [{ kind: 'checkmate' }]
  if (!isFault(grade)) return []

  const facts: Fact[] = []
  if (isMating(before.score) && !isMated(after.score)) facts.push({ kind: 'missed-mate', in: before.score.value })
  if (isMating(after.score) && !isMated(before.score)) facts.push({ kind: 'allowed-mate', in: after.score.value })
  if (facts.length) return facts

  const played = materialSwing(fenBefore, [move.from + move.to + (move.promotion ?? ''), ...after.line], move.color)
  const best = materialSwing(fenBefore, before.line, move.color)
  // Sans différence avec la meilleure suite, le matériel n'explique pas la faute.
  if (played === null || best === null || best <= played) return []
  if (played < 0) {
    const enPrise = pieceEnPrise(move, after.line[0])
    if (enPrise) facts.push(enPrise)
    // La pièce en prise ne dit pas tout si la suite coûte davantage.
    if (!enPrise || -played > PIECE_VALUES[enPrise.piece]) facts.push({ kind: 'material-lost', points: -played })
  }
  if (best > 0) facts.push({ kind: 'missed-gain', points: best })
  return facts
}

/** La réponse adverse prend-elle une pièce sans reprise possible, ou avec une pièce de moindre valeur ? */
function pieceEnPrise(
  move: PlayedMove,
  reply: string | undefined,
): Extract<Fact, { piece: PieceSymbol }> | null {
  if (!reply) return null
  const chess = new Chess(move.fen)
  const capture = chess.move(reply)
  if (!capture.captured || capture.isEnPassant()) return null
  // Simple reprise d'une pièce aussi chère : c'est un échange, pas une pièce en prise.
  const recovered = move.captured && move.to === capture.to ? PIECE_VALUES[move.captured] : 0
  if (recovered >= PIECE_VALUES[capture.captured]) return null
  const base = { piece: capture.captured, square: capture.to }
  if (!canCapture(chess, capture.to)) return { kind: 'hanging', ...base, capture: capture.san }
  if (PIECE_VALUES[capture.piece] < PIECE_VALUES[capture.captured]) {
    return { kind: 'cheaper-attacker', ...base, attacker: capture.piece }
  }
  return null
}
