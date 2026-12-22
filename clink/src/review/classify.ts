import { winProbability, type Score } from '../core/evaluation'

/** Du meilleur au pire : l'ordre sert à comparer deux classements. */
export const GRADES = ['best', 'excellent', 'good', 'inaccuracy', 'mistake', 'blunder'] as const
export type Grade = (typeof GRADES)[number]

/**
 * Perte maximale de probabilité de gain pour chaque niveau. Les seuils 0,05, 0,10 et 0,15
 * sont ceux que Lichess publie (0,1, 0,2 et 0,3 sur son échelle de -1 à 1).
 */
const MAX_LOSS: [Grade, number][] = [
  ['excellent', 0.02],
  ['good', 0.05],
  ['inaccuracy', 0.1],
  ['mistake', 0.15],
]

/** Un mat plus long que cela est trop difficile à voir pour compter comme une faute. */
const VISIBLE_MATE = 5

export interface MoveToClassify {
  /** Évaluation avant le coup, du point de vue du joueur qui joue. */
  before: Score
  /** Évaluation après le coup, du point de vue de son adversaire, qui a alors le trait. */
  after: Score
  /** Le coup joué est-il celui que recommande le moteur ? */
  isEngineChoice: boolean
}

export interface Classification {
  grade: Grade
  /** Probabilité de gain perdue par le joueur, de 0 à 1. */
  loss: number
}

const gradeForLoss = (loss: number): Grade => MAX_LOSS.find(([, max]) => loss < max)?.[0] ?? 'blunder'

const worst = (a: Grade, b: Grade): Grade => (GRADES.indexOf(a) > GRADES.indexOf(b) ? a : b)

export const isFault = (grade: Grade): boolean => GRADES.indexOf(grade) >= GRADES.indexOf('inaccuracy')

/** Le camp au trait a un mat forcé. */
export const isMating = (score: Score) => score.kind === 'mate' && score.value > 0

/** Le camp au trait est mat, ou va l'être de force. */
export const isMated = (score: Score) => score.kind === 'mate' && score.value <= 0

export function classifyMove({ before, after, isEngineChoice }: MoveToClassify): Classification {
  // `after` est vu par l'adversaire : la probabilité du joueur est le complément.
  const chancesBefore = winProbability(before)
  const loss = Math.max(0, chancesBefore - (1 - winProbability(after)))

  // Le coup donne mat, ou c'est celui du moteur.
  if ((after.kind === 'mate' && after.value === 0) || isEngineChoice) return { grade: 'best', loss: 0 }

  // Mat forcé conservé : aussi rapide, le coup vaut le meilleur ; sinon il gagne quand même.
  if (isMating(before) && isMated(after)) {
    return { grade: -after.value < before.value ? 'best' : 'excellent', loss: 0 }
  }

  let grade = gradeForLoss(loss)
  // Une position déjà gagnée cache la perte d'un mat dans les probabilités : on fixe un minimum.
  if (isMating(before)) grade = worst(grade, before.value <= VISIBLE_MATE ? 'inaccuracy' : 'good')
  // De même quand on entre dans un mat forcé alors qu'on était déjà très mal.
  if (isMating(after) && !isMated(before)) grade = worst(grade, chancesBefore > 0.03 ? 'inaccuracy' : 'good')
  return { grade, loss }
}
