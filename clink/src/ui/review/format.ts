import type { Fact } from '../../review/explain'
import type { ReviewedPosition } from '../../review/review'
import { capitalize, PIECE_NAMES, withArticle } from '../labels'
import { toFrenchSan } from '../../core/game'

/** Évaluation affichée du point de vue des Blancs, comme c'est l'usage : +1,2 ou −M3. */
export function formatScore({ score, turn }: ReviewedPosition): string {
  if (score.kind === 'mate' && score.value === 0) return 'Mat'
  const value = turn === 'w' ? score.value : -score.value
  const sign = value > 0 ? '+' : value < 0 ? '−' : ''
  if (score.kind === 'mate') return `${sign}M${Math.abs(value)}`
  return sign + (Math.abs(value) / 100).toFixed(1).replace('.', ',')
}

const points = (n: number) => `${n} point${n > 1 ? 's' : ''} de matériel`

export function factText(fact: Fact): string {
  switch (fact.kind) {
    case 'checkmate':
      return 'Échec et mat.'
    case 'missed-mate':
      return `Mat en ${fact.in} manqué.`
    case 'allowed-mate':
      return `Ce coup permet un mat en ${fact.in}.`
    case 'hanging':
      return `${capitalize(withArticle(fact.piece))} en ${fact.square} est en prise : après ${toFrenchSan(fact.capture)}, aucune pièce ne peut reprendre.`
    case 'cheaper-attacker':
      return `Une pièce de moindre valeur (${PIECE_NAMES[fact.attacker]}) peut prendre ${withArticle(fact.piece)} en ${fact.square}.`
    case 'material-lost':
      return `La suite calculée perd ${points(fact.points)}.`
    case 'missed-gain':
      return `Le meilleur coup gagnait ${points(fact.points)}.`
  }
}
