import { useEffect, useRef, useState, type KeyboardEvent, type PointerEvent, type ReactNode } from 'react'
import type { Color, LegalMove, MoveInput, Promotion, Square } from '../core/game'
import type { TrackedPiece } from '../core/pieces'
import { pieceLabel, PIECE_NAMES } from './labels'
import { Piece } from './Piece'

interface Props {
  pieces: TrackedPiece[]
  orientation: Color
  /** Coups que l'utilisateur peut jouer maintenant. */
  moves?: LegalMove[]
  lastMove?: { from: Square; to: Square }
  checked: Square | null
  onMove?: (move: MoveInput) => void
  /** Simple affichage : ni sélection, ni clavier. */
  readOnly?: boolean
  arrow?: { from: Square; to: Square }
  /** Marque posée sur le coin d'une case. */
  badge?: { square: Square; content: ReactNode }
}

const NO_MOVES: LegalMove[] = []

interface Drag {
  pointerId: number
  from: Square
  startX: number
  startY: number
  /** Position du pointeur en cases, depuis le coin haut gauche. */
  x: number
  y: number
  active: boolean
  wasSelected: boolean
}

const FILES = 'abcdefgh'
const PROMOTIONS: Promotion[] = ['q', 'n', 'r', 'b']
const DRAG_THRESHOLD = 5

const squareAt = (col: number, row: number, orientation: Color): Square | null => {
  if (col < 0 || col > 7 || row < 0 || row > 7) return null
  return (orientation === 'w' ? `${FILES[col]}${8 - row}` : `${FILES[7 - col]}${row + 1}`) as Square
}

const positionOf = (square: Square, orientation: Color) => {
  const col = FILES.indexOf(square[0]!)
  const row = 8 - Number(square[1])
  return orientation === 'w' ? { col, row } : { col: 7 - col, row: 7 - row }
}

export function Board(props: Props) {
  const { pieces, orientation, moves = NO_MOVES, lastMove, checked, onMove, readOnly = false, arrow, badge } = props
  const board = useRef<HTMLDivElement>(null)
  const [selected, setSelected] = useState<Square | null>(null)
  const [drag, setDrag] = useState<Drag | null>(null)
  const [promotion, setPromotion] = useState<LegalMove | null>(null)
  const [focus, setFocus] = useState<Square>(orientation === 'w' ? 'e2' : 'e7')

  const bySquare = new Map(pieces.map((p) => [p.square, p]))
  // Une sélection devenue injouable (tour de l'adversaire, partie finie) disparaît d'elle-même.
  const origin = selected && moves.some((m) => m.from === selected) ? selected : null
  const targets = new Map(moves.filter((m) => m.from === origin).map((m) => [m.to, m]))
  const pending = promotion && moves.includes(promotion) ? promotion : null
  const canMove = (square: Square) => moves.some((m) => m.from === square)

  const tryMove = (from: Square, to: Square): boolean => {
    const move = moves.find((m) => m.from === from && m.to === to)
    if (!move) return false
    setSelected(null)
    if (move.promotion) setPromotion(move)
    else onMove?.({ from, to })
    return true
  }

  /** Clic ou touche Entrée sur une case. */
  const activate = (square: Square) => {
    if (origin && tryMove(origin, square)) return
    setSelected(square !== origin && canMove(square) ? square : null)
  }

  const locate = (e: PointerEvent) => {
    const box = board.current!.getBoundingClientRect()
    return { x: ((e.clientX - box.left) / box.width) * 8, y: ((e.clientY - box.top) / box.height) * 8 }
  }

  const onPointerDown = (e: PointerEvent) => {
    if (e.button !== 0 || drag || pending) return
    const { x, y } = locate(e)
    const square = squareAt(Math.floor(x), Math.floor(y), orientation)
    if (!square) return
    setFocus(square)
    if (!canMove(square)) return // géré par le clic
    board.current!.setPointerCapture(e.pointerId)
    setDrag({
      pointerId: e.pointerId, from: square, x, y, startX: e.clientX, startY: e.clientY,
      active: false, wasSelected: square === origin,
    })
    setSelected(square)
  }

  const onPointerMove = (e: PointerEvent) => {
    if (drag?.pointerId !== e.pointerId) return
    const active = drag.active || Math.hypot(e.clientX - drag.startX, e.clientY - drag.startY) > DRAG_THRESHOLD
    if (active) setDrag({ ...drag, ...locate(e), active })
  }

  const onPointerUp = (e: PointerEvent) => {
    if (drag?.pointerId !== e.pointerId) return
    setDrag(null)
    if (!drag.active) {
      if (drag.wasSelected) setSelected(null)
      return
    }
    const { x, y } = locate(e)
    const square = squareAt(Math.floor(x), Math.floor(y), orientation)
    if (square && square !== drag.from) tryMove(drag.from, square)
  }

  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === 'Escape') return setSelected(null)
    const step = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key]
    if (!step) return
    e.preventDefault()
    const { col, row } = positionOf(focus, orientation)
    const next = squareAt(col + step[0]!, row + step[1]!, orientation)
    if (!next) return
    setFocus(next)
    board.current?.querySelector<HTMLElement>(`[data-square="${next}"]`)?.focus()
  }

  const hovered = drag?.active ? squareAt(Math.floor(drag.x), Math.floor(drag.y), orientation) : null

  return (
    <div className="board-frame">
      <div
        ref={board}
        className={readOnly ? 'board read-only' : 'board'}
        role="group"
        aria-label={readOnly ? 'Échiquier' : 'Échiquier. Flèches pour se déplacer, Entrée pour choisir une case.'}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={onPointerUp}
        onPointerCancel={() => setDrag(null)}
        onKeyDown={readOnly ? undefined : onKeyDown}
      >
        {Array.from({ length: 64 }, (_, i) => {
          const col = i % 8
          const row = Math.floor(i / 8)
          const square = squareAt(col, row, orientation)!
          const piece = bySquare.get(square)
          const target = targets.get(square)
          const classes = [
            'square',
            (col + row) % 2 ? 'dark' : 'light',
            (square === lastMove?.from || square === lastMove?.to) && 'last',
            square === origin && 'selected',
            square === checked && 'checked',
            target && (target.capture ? 'capture' : 'target'),
            target && square === hovered && 'hovered',
            canMove(square) && 'movable',
          ]
          return (
            <button
              key={square}
              type="button"
              data-square={square}
              data-piece={piece && piece.color + piece.type}
              className={classes.filter(Boolean).join(' ')}
              tabIndex={square === focus && !readOnly ? 0 : -1}
              aria-pressed={readOnly ? undefined : square === origin}
              aria-label={
                square +
                (piece ? `, ${pieceLabel(piece.type, piece.color)}` : '') +
                (square === checked ? ', en échec' : '') +
                (target ? ', coup possible' : '')
              }
              // Ses propres pièces réagissent dès l'appui, pour pouvoir glisser. Le reste attend le clic
              // complet : sinon, sur mobile, le même toucher choisirait aussi dans le menu de promotion.
              // detail vaut 0 quand le clic vient du clavier.
              onClick={(e) => (e.detail === 0 || !canMove(square)) && activate(square)}
            >
              {row === 7 && <span className="coord file" aria-hidden="true">{square[0]}</span>}
              {col === 0 && <span className="coord rank" aria-hidden="true">{square[1]}</span>}
            </button>
          )
        })}
        {pieces.map((piece) => {
          const dragged = drag?.active && drag.from === piece.square
          // En attente de promotion, le pion est déjà montré sur sa case d'arrivée.
          const square = pending?.from === piece.square ? pending.to : piece.square
          if (pending && piece.square === pending.to) return null
          const { col, row } = positionOf(square, orientation)
          const [x, y] = dragged ? [drag.x - 0.5, drag.y - 0.5] : [col, row]
          return (
            <div
              key={piece.id}
              className={`piece-slot${dragged ? ' dragged' : ''}`}
              style={{ transform: `translate(${x * 100}%, ${y * 100}%)` }}
            >
              <Piece type={piece.type} color={piece.color} />
            </div>
          )
        })}
        {arrow && <Arrow from={positionOf(arrow.from, orientation)} to={positionOf(arrow.to, orientation)} />}
        {badge && <Badge {...positionOf(badge.square, orientation)}>{badge.content}</Badge>}
      </div>
      {pending && (
        <PromotionPicker
          color={orientation}
          col={positionOf(pending.to, orientation).col}
          onPick={(choice) => {
            setPromotion(null)
            if (choice) onMove?.({ from: pending.from, to: pending.to, promotion: choice })
          }}
        />
      )}
    </div>
  )
}

interface Cell {
  col: number
  row: number
}

function Arrow({ from, to }: { from: Cell; to: Cell }) {
  const [dx, dy] = [to.col - from.col, to.row - from.row]
  const length = Math.hypot(dx, dy)
  const angle = (Math.atan2(dy, dx) * 180) / Math.PI
  // Dessinée à l'horizontale puis tournée ; une unité vaut une case.
  const end = length - 0.12
  return (
    <svg className="arrow" viewBox="0 0 8 8" aria-hidden="true">
      <path
        transform={`translate(${from.col + 0.5} ${from.row + 0.5}) rotate(${angle})`}
        d={`M0.3,-0.08 H${end - 0.36} V-0.24 L${end},0 L${end - 0.36},0.24 V0.08 H0.3 Z`}
      />
    </svg>
  )
}

function Badge({ col, row, children }: Cell & { children: ReactNode }) {
  return (
    // Décalée vers le coin de la case, sans sortir de l'échiquier.
    <div className="board-badge" style={{ left: `${Math.min(col * 12.5 + 8.3, 94.8)}%`, top: `${Math.max(row * 12.5 - 1, 0.3)}%` }}>
      {children}
    </div>
  )
}

function PromotionPicker(props: { color: Color; col: number; onPick: (choice: Promotion | null) => void }) {
  const { color, col, onPick } = props
  const first = useRef<HTMLButtonElement>(null)
  useEffect(() => first.current?.focus(), [])
  return (
    <div className="promotion-veil" onClick={() => onPick(null)} onKeyDown={(e) => e.key === 'Escape' && onPick(null)}>
      <div
        className="promotion"
        role="dialog"
        aria-label="Choisis la pièce de promotion"
        style={{ left: `${col * 12.5}%` }}
        onClick={(e) => e.stopPropagation()}
      >
        {PROMOTIONS.map((type, i) => (
          <button key={type} ref={i === 0 ? first : null} type="button" aria-label={PIECE_NAMES[type]} onClick={() => onPick(type)}>
            <Piece type={type} color={color} />
          </button>
        ))}
      </div>
    </div>
  )
}
