/**
 * Évaluation d'une position, toujours du point de vue du camp au trait
 * (c'est la convention du protocole UCI).
 */
export type Score =
  | { kind: 'cp'; value: number }
  /** Mat en `value` coups ; négatif si c'est le camp au trait qui se fait mater. */
  | { kind: 'mate'; value: number }

/**
 * Convertit une évaluation en probabilité de gain (0 à 1) pour le camp au trait.
 * Courbe logistique publiée par Lichess : https://lichess.org/page/accuracy
 */
export function winProbability(score: Score): number {
  if (score.kind === 'mate') return score.value > 0 ? 1 : 0
  return 1 / (1 + Math.exp(-0.00368208 * score.value))
}
