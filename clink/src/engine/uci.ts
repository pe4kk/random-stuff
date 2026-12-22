import type { Score } from '../core/evaluation'

export interface EngineLine {
  /** Rang du coup : 1 pour le meilleur. */
  rank: number
  depth: number
  score: Score
  /** Suite calculée, en notation UCI (e2e4). Jamais vide. */
  pv: string[]
}

/** Lit une ligne « info … » de Stockfish. Ignore les scores provisoires. */
export function parseInfo(text: string): EngineLine | null {
  if (!text.startsWith('info ') || /\b(lowerbound|upperbound)\b/.test(text)) return null
  const depth = /\bdepth (\d+)/.exec(text)
  const score = /\bscore (cp|mate) (-?\d+)/.exec(text)
  const pv = /\bpv (.+)$/.exec(text)
  if (!depth || !score || !pv) return null
  return {
    depth: Number(depth[1]),
    rank: Number(/\bmultipv (\d+)/.exec(text)?.[1] ?? 1),
    score: { kind: score[1] as 'cp' | 'mate', value: Number(score[2]) },
    pv: pv[1]!.trim().split(/\s+/),
  }
}

/** `null` si la ligne n'est pas une réponse finale ; `move: null` si aucun coup n'existe. */
export function parseBestMove(text: string): { move: string | null } | null {
  const match = /^bestmove (\S+)/.exec(text)
  if (!match) return null
  return { move: match[1] === '(none)' ? null : match[1]! }
}
