import type { ReactNode } from 'react'
import type { Color, PieceSymbol } from '../core/game'

/**
 * Pièces dessinées pour Clink : des silhouettes d'échecs posées sur un pied de verre.
 * Toutes partagent la même base ; le reflet clair rappelle le verre.
 */
const FOOT = 'C58 71 62 77 74 82 Q76 88 72 88 H28 Q24 88 26 82 C38 77 42 71'

const SHAPES: Record<PieceSymbol, { body: ReactNode; shine: string }> = {
  p: {
    body: (
      <>
        <path d={`M57 52 ${FOOT} 43 52 Z`} />
        <circle cx="50" cy="42" r="15" />
      </>
    ),
    shine: 'M41 42 A9 9 0 0 1 48 33',
  },
  r: {
    body: (
      <path
        d={`M27 18 H39 V27 H45 V18 H55 V27 H61 V18 H73 V40 C73 50 65 55 57 57 ${FOOT} 43 57 C35 55 27 50 27 40 Z`}
      />
    ),
    shine: 'M34 34 V40 Q34 46 40 49',
  },
  b: {
    body: (
      <>
        <path d={`M50 17 C64 28 71 37 71 46 C71 54 64 59 57 60 ${FOOT} 43 60 C36 59 29 54 29 46 C29 37 36 28 50 17 Z`} />
        <circle cx="50" cy="13" r="5.5" />
        <path className="cut" d="M61 30 L49 43" />
      </>
    ),
    shine: 'M36 46 Q37 39 43 33',
  },
  n: {
    body: (
      <>
        <path d="M30 82 C33 72 45 67 46 55 C40 57 37 63 30 63 C22 63 16 56 19 50 C26 40 28 29 41 23 L42 11 L54 20 C73 26 79 45 72 63 C70 71 70 77 74 82 Q76 88 72 88 H28 Q24 88 30 82 Z" />
        <circle className="eye" cx="42" cy="36" r="3.4" />
        <path className="cut" d="M60 33 C66 42 66 52 62 62" />
      </>
    ),
    shine: 'M27 50 Q31 44 33 39',
  },
  q: {
    body: (
      <>
        <path d={`M17 27 L33 40 L36 18 L50 36 L64 18 L67 40 L83 27 L74 53 Q69 60 57 61 ${FOOT} 43 61 Q31 60 26 53 Z`} />
        <circle cx="17" cy="25" r="5" />
        <circle cx="36" cy="16" r="5" />
        <circle cx="64" cy="16" r="5" />
        <circle cx="83" cy="25" r="5" />
      </>
    ),
    shine: 'M31 48 Q34 53 41 54',
  },
  k: {
    body: (
      <>
        <path d="M46 7 H54 V13 H61 V21 H54 V31 H46 V21 H39 V13 H46 Z" />
        <path d={`M50 34 C58 24 78 25 78 40 C78 51 69 59 57 61 ${FOOT} 43 61 C31 59 22 51 22 40 C22 25 42 24 50 34 Z`} />
        <path className="cut" d="M50 36 V52" />
      </>
    ),
    shine: 'M30 41 Q30 35 36 34',
  },
}

export function Piece({ type, color }: { type: PieceSymbol; color: Color }) {
  const { body, shine } = SHAPES[type]
  return (
    <svg className={`piece piece-${color}`} viewBox="0 0 100 100" aria-hidden="true">
      {body}
      <path className="shine" d={shine} />
    </svg>
  )
}
