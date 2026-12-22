import type { Grade } from '../../review/classify'

/** Chaque niveau a un symbole en plus de sa couleur : la couleur seule ne suffit pas à tous. */
export const GRADE_STYLE: Record<Grade, { label: string; symbol: string; color: string }> = {
  best: { label: 'Meilleur coup', symbol: '★', color: '#6fb7d6' },
  excellent: { label: 'Excellent', symbol: '✓✓', color: '#b5c98a' },
  good: { label: 'Bon coup', symbol: '✓', color: '#e3d6c3' },
  inaccuracy: { label: 'Imprécision', symbol: '?!', color: '#f0c94f' },
  mistake: { label: 'Erreur', symbol: '?', color: '#ef9245' },
  blunder: { label: 'Gaffe', symbol: '??', color: '#e8604a' },
}

export function GradeBadge({ grade }: { grade: Grade }) {
  const { symbol, color } = GRADE_STYLE[grade]
  return (
    <svg className="grade-badge" viewBox="0 0 24 24" aria-hidden="true">
      <circle cx="12" cy="12" r="11" fill={color} stroke="#1f1a17" strokeWidth="1.5" />
      <text x="12" y="16.500" textAnchor="middle" fontSize={symbol.length > 1 ? 11.5 : 14} fontWeight="800" fill="#1f1a17"
        textLength={symbol === '✓✓' ? 14 : undefined}>
        {symbol}
      </text>
    </svg>
  )
}
