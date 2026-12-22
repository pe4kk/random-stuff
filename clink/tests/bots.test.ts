import { afterAll, describe, expect, it } from 'vitest'
import { chooseBotMove, openingMove, pickHumanLike } from '../src/bots/chooseMove'
import { BOTS, type HumanLikeStrength } from '../src/bots/profiles'
import { winProbability } from '../src/core/evaluation'
import { fromUci, newGame, playMove } from '../src/core/game'
import type { EngineLine } from '../src/engine/uci'
import { play, seeded } from './helpers'
import { nodeEngine } from './nodeEngine'

const line = (move: string, value: number, kind: 'cp' | 'mate' = 'cp'): EngineLine => ({
  rank: 1, depth: 8, score: { kind, value }, pv: [move],
})
const strength: HumanLikeStrength = {
  kind: 'candidates', candidates: 10, depth: 6, temperature: 0.05, blunderRate: 0,
  mateVision: { within: 1, chance: 1 }, taste: {},
}
const share = (move: string, lines: EngineLine[], s = strength, game = newGame()) => {
  const random = seeded(1)
  let count = 0
  for (let i = 0; i < 2000; i++) if (pickHumanLike(game, lines, s, random) === move) count++
  return count / 2000
}

describe('probabilité de gain', () => {
  it('est symétrique et gère les mats', () => {
    expect(winProbability({ kind: 'cp', value: 0 })).toBe(0.5)
    expect(winProbability({ kind: 'cp', value: 250 }) + winProbability({ kind: 'cp', value: -250 })).toBeCloseTo(1)
    expect(winProbability({ kind: 'mate', value: 3 })).toBe(1)
    expect(winProbability({ kind: 'mate', value: -3 })).toBe(0)
  })
})

describe('profils', () => {
  it('propose 8 bots du plus faible au plus fort', () => {
    expect(BOTS).toHaveLength(8)
    const ratings = BOTS.map((b) => parseInt(b.rating))
    expect(ratings).toEqual([...ratings].sort((a, b) => a - b))
  })

  it('utilise UCI_Elo à partir de 1320, sans limite pour le dernier', () => {
    for (const bot of BOTS.slice(0, -1)) {
      const elo = parseInt(bot.rating)
      if (elo < 1320) expect(bot.strength.kind).toBe('candidates')
      else expect(bot.strength).toMatchObject({ kind: 'elo', elo })
    }
    expect(BOTS.at(-1)!.strength.kind).toBe('full')
  })

  it('ne contient que des débuts légaux', () => {
    for (const opening of BOTS.flatMap((b) => b.openings)) expect(() => play(opening)).not.toThrow()
  })
})

describe('débuts', () => {
  it('suit une ligne connue puis s’arrête', () => {
    expect(openingMove(['e4 e5 Nf3'], play('e4 e5'), () => 0)).toBe('Nf3')
    expect(openingMove(['e4 e5 Nf3'], play('e4 c5'), () => 0)).toBeNull()
    expect(openingMove(['e4 e5 Nf3'], play('e4 e5 Nf3'), () => 0)).toBeNull()
  })
})

describe('choix des bots faibles', () => {
  const lines = [line('e2e4', 40), line('d2d4', 20), line('g2g4', -300)]

  it('préfère les bons coups, sans toujours jouer le meilleur', () => {
    const [best, second, bad] = ['e2e4', 'd2d4', 'g2g4'].map((m) => share(m, lines))
    expect(best).toBeGreaterThan(second!)
    expect(second).toBeGreaterThan(0.2)
    expect(bad).toBeLessThan(0.01)
  })

  it('se trompe plus souvent quand le taux de gaffe monte', () => {
    expect(share('g2g4', lines, { ...strength, blunderRate: 0.6 })).toBeCloseTo(0.2, 1)
  })

  it('voit le mat selon sa vision', () => {
    const mate = [line('e2e4', 1, 'mate'), line('d2d4', 1500)]
    expect(share('e2e4', mate)).toBe(1)
    expect(share('e2e4', mate, { ...strength, mateVision: { within: 1, chance: 0 } })).toBeLessThan(1)
  })

  it('suit son goût pour les captures', () => {
    const game = play('e4 d5')
    const options = [line('e4e5', 30), line('e4d5', 30)]
    expect(share('e4d5', options, { ...strength, taste: { capture: 0.12 } }, game)).toBeGreaterThan(0.85)
  })
})

describe('avec le vrai Stockfish', () => {
  const engine = nodeEngine()
  afterAll(() => engine.dispose())

  it.each(BOTS.map((b) => [b.name, b] as const))('%s répond par un coup légal', async (_n, bot) => {
    const game = play('e4 e5 Nf3 d6 a3')
    const move = await chooseBotMove(bot, game, engine)
    expect(playMove(game, fromUci(move))).not.toBeNull()
  })

  it('Abysse trouve un mat en 2', async () => {
    const game = newGame('6k1/5ppp/8/8/8/8/R4PPP/R5K1 w - - 0 1')
    expect(await chooseBotMove(BOTS.at(-1)!, game, engine)).toBe('a2a8')
  })

  it('sait encore jouer quand il ne reste qu’un coup', async () => {
    const game = newGame('k7/8/1K6/8/8/8/8/7R b - - 0 1')
    for (const bot of BOTS) expect(await chooseBotMove(bot, game, engine)).toBe('a8b8')
  })
})
