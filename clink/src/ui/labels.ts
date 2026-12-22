import type { Color, Outcome, OutcomeReason, PieceSymbol } from '../core/game'

export const PIECE_NAMES: Record<PieceSymbol, string> = {
  p: 'pion', n: 'cavalier', b: 'fou', r: 'tour', q: 'dame', k: 'roi',
}

const FEMININE = new Set<PieceSymbol>(['r', 'q'])

export const pieceLabel = (type: PieceSymbol, color: Color): string =>
  `${PIECE_NAMES[type]} ${color === 'w' ? (FEMININE.has(type) ? 'blanche' : 'blanc') : FEMININE.has(type) ? 'noire' : 'noir'}`

const REASONS: Record<OutcomeReason, string> = {
  checkmate: 'Échec et mat',
  resignation: 'Abandon',
  stalemate: 'Pat : aucun coup possible, sans échec',
  'insufficient-material': 'Il ne reste pas assez de pièces pour mater',
  'threefold-repetition': 'La même position est apparue trois fois',
  'fifty-moves': 'Cinquante coups sans prise ni coup de pion',
}

export const outcomeText = (outcome: Outcome, human: Color) => ({
  title: outcome.winner === null ? 'Partie nulle' : outcome.winner === human ? 'Tu as gagné' : 'Tu as perdu',
  reason: REASONS[outcome.reason],
})

export const withArticle = (type: PieceSymbol): string => `${FEMININE.has(type) ? 'la' : 'le'} ${PIECE_NAMES[type]}`

export const capitalize = (text: string): string => text.charAt(0).toUpperCase() + text.slice(1)
