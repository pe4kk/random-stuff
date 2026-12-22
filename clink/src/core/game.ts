import { Chess, type Color, type PieceSymbol, type Square } from 'chess.js'

export type { Color, PieceSymbol, Square }
export type Promotion = 'q' | 'r' | 'b' | 'n'

export interface MoveInput {
  from: Square
  to: Square
  promotion?: Promotion
}

export interface PlayedMove extends MoveInput {
  color: Color
  piece: PieceSymbol
  captured?: PieceSymbol
  /** Notation internationale (Nf3). Pour l'affichage, voir `toFrenchSan`. */
  san: string
  /** Position après le coup. */
  fen: string
  enPassant: boolean
  /** Déplacement de la tour en cas de roque. */
  rook?: { from: Square; to: Square }
}

/**
 * Une partie est une donnée simple et immuable : une position de départ et des coups.
 * Elle peut donc être sauvegardée, rejouée ou envoyée telle quelle.
 */
export interface Game {
  startFen: string
  moves: readonly PlayedMove[]
  resignedBy?: Color
}

export type OutcomeReason =
  | 'checkmate'
  | 'resignation'
  | 'stalemate'
  | 'insufficient-material'
  | 'threefold-repetition'
  | 'fifty-moves'

export interface Outcome {
  winner: Color | null
  reason: OutcomeReason
}

export const START_FEN = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'

export const opposite = (color: Color): Color => (color === 'w' ? 'b' : 'w')

export const newGame = (startFen = START_FEN): Game => ({ startFen, moves: [] })

export const currentFen = (game: Game): string => game.moves.at(-1)?.fen ?? game.startFen

export const turnOf = (game: Game): Color => (currentFen(game).split(' ')[1] === 'b' ? 'b' : 'w')

/** Nombre d'apparitions de la position actuelle : pièces, trait, roques et prise en passant. */
function repetitions(game: Game): number {
  const key = (fen: string) => fen.split(' ').slice(0, 4).join(' ')
  const current = key(currentFen(game))
  return [game.startFen, ...game.moves.map((m) => m.fen)].filter((fen) => key(fen) === current).length
}

/** Joue un coup et renvoie la nouvelle partie, ou `null` si le coup est impossible. */
export function playMove(game: Game, input: MoveInput): Game | null {
  if (getOutcome(game)) return null
  const chess = new Chess(currentFen(game))
  let move
  try {
    move = chess.move(input)
  } catch {
    return null
  }
  const rank = move.from[1]
  const rook = move.isKingsideCastle()
    ? { from: `h${rank}` as Square, to: `f${rank}` as Square }
    : move.isQueensideCastle()
      ? { from: `a${rank}` as Square, to: `d${rank}` as Square }
      : undefined
  const played: PlayedMove = {
    from: move.from,
    to: move.to,
    promotion: move.promotion as Promotion | undefined,
    color: move.color,
    piece: move.piece,
    captured: move.captured,
    san: move.san,
    fen: move.after,
    enPassant: move.isEnPassant(),
    rook,
  }
  return { ...game, moves: [...game.moves, played] }
}

export function resign(game: Game, color: Color): Game {
  return getOutcome(game) ? game : { ...game, resignedBy: color }
}

export function getOutcome(game: Game): Outcome | null {
  if (game.resignedBy) return { winner: opposite(game.resignedBy), reason: 'resignation' }
  const chess = new Chess(currentFen(game))
  if (chess.isCheckmate()) return { winner: opposite(chess.turn()), reason: 'checkmate' }
  if (chess.isStalemate()) return { winner: null, reason: 'stalemate' }
  if (chess.isInsufficientMaterial()) return { winner: null, reason: 'insufficient-material' }
  if (repetitions(game) >= 3) return { winner: null, reason: 'threefold-repetition' }
  if (chess.isDrawByFiftyMoves()) return { winner: null, reason: 'fifty-moves' }
  return null
}

export interface LegalMove {
  from: Square
  to: Square
  capture: boolean
  promotion: boolean
}

/** Coups légaux, une seule entrée par case d'arrivée même en cas de promotion. */
export function legalMoves(game: Game): LegalMove[] {
  const moves = new Map<string, LegalMove>()
  for (const m of new Chess(currentFen(game)).moves({ verbose: true })) {
    moves.set(m.from + m.to, {
      from: m.from,
      to: m.to,
      capture: m.captured !== undefined,
      promotion: m.promotion !== undefined,
    })
  }
  return [...moves.values()]
}

/** Case du roi en échec, s'il y en a un. */
export function checkedKing(game: Game): Square | null {
  const chess = new Chess(currentFen(game))
  if (!chess.inCheck()) return null
  return chess.findPiece({ type: 'k', color: chess.turn() })[0] ?? null
}

export const toUci = (m: MoveInput): string => m.from + m.to + (m.promotion ?? '')

export const fromUci = (uci: string): MoveInput => ({
  from: uci.slice(0, 2) as Square,
  to: uci.slice(2, 4) as Square,
  promotion: (uci[4] as Promotion | undefined) ?? undefined,
})

const FRENCH: Record<string, string> = { K: 'R', Q: 'D', R: 'T', B: 'F', N: 'C' }

/** Nf3 devient Cf3 : R roi, D dame, T tour, F fou, C cavalier. */
export const toFrenchSan = (san: string): string => san.replace(/[KQRBN]/g, (l) => FRENCH[l] ?? l)

/** Format PGN standard, lisible par les autres logiciels d'échecs. */
export function toPgn(game: Game, headers: Record<string, string> = {}): string {
  const chess = new Chess(game.startFen)
  for (const { from, to, promotion } of game.moves) chess.move({ from, to, promotion })
  for (const [key, value] of Object.entries(headers)) chess.setHeader(key, value)
  const outcome = getOutcome(game)
  const result = !outcome
    ? '*'
    : outcome.winner === null
      ? '1/2-1/2'
      : outcome.winner === 'w'
        ? '1-0'
        : '0-1'
  chess.setHeader('Result', result)
  return chess.pgn()
}
