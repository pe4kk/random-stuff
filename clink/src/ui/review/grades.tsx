import type { Grade } from '../../review/classify'

/** Chaque niveau a un symbole en plus de sa couleur : la couleur seule ne suffit pas à tous. */
export const GRADE_STYLE: Record<Grade, { label: string; symbol: string; color: string }> = {
  best: { label: 'Meilleur coup', symbol: '★', color: '#5fd4c4' },
  excellent: { label: 'Excellent', symbol: '✓✓', color: '#a5dcf5' },
  good: { label: 'Bon coup', symbol: '✓', color: '#e3d3ea' },
  inaccuracy: { label: 'Imprécision', symbol: '?!', color: '#ffe26a' },
  mistake: { label: 'Erreur', symbol: '?', color: '#ff9f4a' },
  blunder: { label: 'Gaffe', symbol: '??', color: '#ff5d6c' },
}

export function GradeBadge({ grade }: { grade: Grade }) {
  const { symbol, color } = GRADE_STYLE[grade]
  return (
    <svg className="grade-badge" viewBox="0 0 24 24" aria-hidden="true">
      <circle cx="12" cy="12" r="11" fill={color} stroke="#2b1230" strokeWidth="1.5" />
      <text x="12" y="16.500" textAnchor="middle" fontSize={symbol.length > 1 ? 11.5 : 14} fontWeight="800" fill="#2b1230"
        textLength={symbol === '✓✓' ? 14 : undefined}>
        {symbol}
      </text>
    </svg>
  )
}
