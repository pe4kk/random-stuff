import { Chess } from 'chess.js'
import type { Color, Game, PieceSymbol, Square } from './game'

export interface TrackedPiece {
  /** Identité stable pendant toute la partie : permet d'animer les déplacements. */
  id: string
  type: PieceSymbol
  color: Color
  square: Square
}

/** Pièces présentes sur l'échiquier, chacune suivie depuis sa case de départ. */
export function trackPieces(game: Game): TrackedPiece[] {
  const bySquare = new Map<Square, TrackedPiece>()
  for (const cell of new Chess(game.startFen).board().flat()) {
    if (cell) bySquare.set(cell.square, { ...cell, id: cell.square })
  }
  const relocate = (from: Square, to: Square, type?: PieceSymbol) => {
    const piece = bySquare.get(from)
    if (!piece) return
    bySquare.delete(from)
    bySquare.set(to, { ...piece, square: to, type: type ?? piece.type })
  }
  for (const move of game.moves) {
    if (move.enPassant) bySquare.delete(`${move.to[0]}${move.from[1]}` as Square)
    relocate(move.from, move.to, move.promotion)
    if (move.rook) relocate(move.rook.from, move.rook.to)
  }
  // Ordre constant, sinon le navigateur interrompt les animations.
  return [...bySquare.values()].sort((a, b) => (a.id < b.id ? -1 : 1))
}
