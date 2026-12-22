import type { ReactNode } from 'react'
import type { Color, PieceSymbol } from '../core/game'

/** Pièces dessinées pour Clink : silhouettes tournées classiques, sur un même socle. */
const BASE = <path d="M25 91 V86 Q25 79 32 79 H68 Q75 79 75 86 V91 Z" />
const BODY = <path d="M43 52 C43 65 37 71 33 79 H67 C63 71 57 65 57 52 Z" />

const collar = (y: number, width: number) => <rect x={50 - width / 2} y={y} width={width} height="6" rx="3" />

const SHAPES: Record<PieceSymbol, ReactNode> = {
  p: (
    <>
      {BODY}
      {BASE}
      <circle cx="50" cy="36" r="13" />
      {collar(48, 28)}
    </>
  ),
  r: (
    <>
      <path d="M38 42 H62 L67 79 H33 Z" />
      {BASE}
      <path d="M28 19 H38 V27 H45 V19 H55 V27 H62 V19 H72 V36 L65 44 H35 L28 36 Z" />
    </>
  ),
  b: (
    <>
      {BODY}
      {BASE}
      <path d="M50 17 C60 26 67 33 67 42 C67 50 60 54 50 54 C40 54 33 50 33 42 C33 33 40 26 50 17 Z" />
      <circle cx="50" cy="13" r="4.5" />
      <path className="cut" d="M59 29 L49 41" />
      {collar(52, 32)}
    </>
  ),
  n: (
    <>
      <path d="M33 79 C33 66 48 60 49 47 C43 48 40 53 35 57 C30 61 21 57 21 50 C22 44 28 38 31 29 C33 22 39 18 45 17 L46 8 L55 17 C71 21 78 36 75 54 C73 64 69 70 69 79 Z" />
      {BASE}
      <circle className="eye" cx="43" cy="32" r="3" />
      <path className="cut" d="M60 27 C68 35 69 46 66 57" />
    </>
  ),
  q: (
    <>
      {BODY}
      {BASE}
      <path d="M24 24 L35 52 H65 L76 24 L62 38 L58 18 L50 36 L42 18 L38 38 Z" />
      <circle cx="24" cy="22" r="4.5" />
      <circle cx="42" cy="15" r="4.5" />
      <circle cx="58" cy="15" r="4.5" />
      <circle cx="76" cy="22" r="4.5" />
      {collar(50, 36)}
    </>
  ),
  k: (
    <>
      {BODY}
      {BASE}
      <path d="M47 6 H53 V12 H59 V18 H53 V30 H47 V18 H41 V12 H47 Z" />
      <path d="M35 52 C22 40 27 26 39 26 C46 26 50 31 50 35 C50 31 54 26 61 26 C73 26 78 40 65 52 Z" />
      {collar(50, 36)}
    </>
  ),
}

export function Piece({ type, color }: { type: PieceSymbol; color: Color }) {
  return (
    <svg className={`piece piece-${color}`} viewBox="0 0 100 100" aria-hidden="true">
      {SHAPES[type]}
    </svg>
  )
}
