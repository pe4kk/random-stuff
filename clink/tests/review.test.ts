import { afterAll, describe, expect, it } from 'vitest'
import type { Score } from '../src/core/evaluation'
import { newGame, resign } from '../src/core/game'
import { analyzeGame, type PositionAnalysis } from '../src/review/analyze'
import type { Grade } from '../src/review/classify'
import { explainMove, materialSwing } from '../src/review/explain'
import { buildReview, formatLine } from '../src/review/review'
import { play } from './helpers'
import { nodeEngine } from './nodeEngine'

const cp = (value: number, ...line: string[]): PositionAnalysis => ({ score: { kind: 'cp', value }, line })
const mate = (value: number, ...line: string[]): PositionAnalysis => ({ score: { kind: 'mate', value }, line })

/** Explique le coup `san` joué depuis `fen`. */
const explain = (fen: string, san: string, before: PositionAnalysis, after: PositionAnalysis, grade: Grade = 'blunder') =>
  explainMove({ fenBefore: fen, move: play(san, fen).moves[0]!, grade, before, after })

describe('explications', () => {
  const OPEN = '4k3/8/3p4/8/8/5N2/8/4K3 w - - 0 1'

  it('pièce laissée en prise sans reprise possible', () => {
    expect(explain(OPEN, 'Ne5', cp(300, 'f3d4', 'e8d7'), cp(200, 'd6e5', 'e1e2'))).toEqual([
      { kind: 'hanging', piece: 'n', square: 'e5', capture: 'dxe5' },
    ])
  })

  it('pièce défendue mais attaquée par une pièce de moindre valeur', () => {
    const fen = '4k3/8/3p4/8/3P4/5N2/8/4K3 w - - 0 1'
    expect(explain(fen, 'Ne5', cp(400, 'f3g5', 'e8d7'), cp(50, 'd6e5', 'd4e5', 'e8e7'))).toEqual([
      { kind: 'cheaper-attacker', piece: 'n', square: 'e5', attacker: 'p' },
    ])
  })

  it('un échange égal n’est pas une pièce en prise', () => {
    const fen = '4k3/8/3p4/4n3/8/5N2/8/4K3 w - - 0 1'
    expect(explain(fen, 'Nxe5', cp(300, 'f3d4', 'e8d7'), cp(200, 'd6e5', 'e1e2'))).toEqual([])
  })

  it('matériel perdu plus tard dans la suite', () => {
    // Fourchette en c7 : le roi bouge, puis la tour a8 tombe.
    const fen = 'r3k3/7p/8/3N4/8/8/8/4K3 b q - 0 1'
    expect(explain(fen, 'h6', cp(200, 'e8d7', 'e1d2'), cp(500, 'd5c7', 'e8d7', 'c7a8', 'd7c8'))).toEqual([
      { kind: 'material-lost', points: 5 },
    ])
  })

  it('signale la perte totale quand elle dépasse la pièce en prise', () => {
    // Le pion c7 tombe sans reprise possible, et le cavalier attaque ensuite la tour a8.
    const fen = 'r3k3/2p4p/8/3N4/8/8/8/4K3 b q - 0 1'
    expect(explain(fen, 'h6', cp(200, 'a8c8', 'e1d2'), cp(600, 'd5c7', 'e8d7', 'c7a8', 'd7c8'))).toEqual([
      { kind: 'hanging', piece: 'p', square: 'c7', capture: 'Nxc7+' },
      { kind: 'material-lost', points: 6 },
    ])
  })

  it('gain de matériel manqué', () => {
    const fen = '4k3/8/8/3r4/8/5B2/8/4K3 w - - 0 1'
    expect(explain(fen, 'Kf2', cp(300, 'f3d5', 'e8d7'), cp(200, 'd5d2', 'f2e3'))).toEqual([
      { kind: 'missed-gain', points: 5 },
    ])
  })

  it('mats manqués, permis et donnés', () => {
    expect(explain(OPEN, 'Ke2', mate(2, 'f3d4'), cp(0, 'e8d7'))).toEqual([{ kind: 'missed-mate', in: 2 }])
    expect(explain(OPEN, 'Ke2', cp(0, 'f3d4'), mate(3, 'e8d7'))).toEqual([{ kind: 'allowed-mate', in: 3 }])
    expect(explain(OPEN, 'Ke2', cp(0), mate(0), 'best')).toEqual([{ kind: 'checkmate' }])
  })

  it('n’invente rien quand la raison n’est pas vérifiable', () => {
    expect(explain(OPEN, 'Ke2', cp(300, 'f3d4', 'e8d7'), cp(-20, 'e8d7', 'e2e3'))).toEqual([])
    expect(explain(OPEN, 'Ne5', cp(300, 'f3d4', 'e8d7'), cp(200, 'd6e5', 'e1e2'), 'good')).toEqual([])
  })

  it('ne compte pas le matériel au milieu d’un échange', () => {
    const fen = '4k3/8/3p4/4n3/8/5N2/8/4K3 w - - 0 1'
    expect(materialSwing(fen, ['f3e5'], 'w')).toBeNull()
    expect(materialSwing(fen, ['f3e5', 'd6e5'], 'w')).toBe(0)
  })
})

describe('suites', () => {
  it('numérote depuis les Blancs ou les Noirs', () => {
    expect(formatLine(newGame().startFen, ['e2e4', 'e7e5', 'g1f3'])).toBe('1. e4 e5 2. Nf3')
    expect(formatLine(play('e4').moves[0]!.fen, ['e7e5', 'g1f3'])).toBe('1… e5 2. Nf3')
  })
})

describe('review avec le vrai Stockfish', () => {
  const engine = nodeEngine()
  afterAll(() => engine.dispose())

  it('mat du berger : la gaffe des Noirs et le mat des Blancs', async () => {
    const game = play('e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#')
    const steps: number[] = []
    const analyses = await analyzeGame(game, engine, { onProgress: (done) => steps.push(done) })
    const { moves, positions } = buildReview(game, analyses)
    expect(steps).toEqual([0, 1, 2, 3, 4, 5, 6, 7, 8])
    expect(moves[5]).toMatchObject({ grade: 'blunder', facts: [{ kind: 'allowed-mate', in: 1 }] })
    expect(moves[6]).toMatchObject({ grade: 'best', facts: [{ kind: 'checkmate' }], better: null })
    expect(positions).toHaveLength(8)
    expect(positions.at(-1)!.whiteChances).toBe(1)
    expect(positions[0]!.whiteChances).toBeGreaterThan(0.45)
  })

  it('mat du lion : même logique quand les Noirs gagnent', async () => {
    const game = play('f3 e5 g4 Qh4#')
    const { moves, positions } = buildReview(game, await analyzeGame(game, engine))
    expect(moves[2]!.grade).toBe('blunder')
    expect(moves[3]!.grade).toBe('best')
    expect(positions.at(-1)!.whiteChances).toBe(0)
  })

  it('repère une dame laissée en prise', async () => {
    const game = resign(play('e4 e5 Qh5 Nc6 Qxh7 Rxh7'), 'w')
    const { moves } = buildReview(game, await analyzeGame(game, engine))
    expect(moves[4]).toMatchObject({ grade: 'blunder', facts: [{ kind: 'hanging', piece: 'q', square: 'h7', capture: 'Rxh7' }] })
    expect(moves[5]!.grade).toBe('best')
  })

  it('un pat compte comme une nulle', async () => {
    const game = play('Qc7', 'k7/8/8/2Q5/8/8/8/K7 w - - 0 1')
    const { moves, positions } = buildReview(game, await analyzeGame(game, engine))
    expect(positions.at(-1)!.whiteChances).toBe(0.5)
    expect(moves[0]!.grade).toBe('blunder')
  })

  it('analyse à pleine force même après un bot limité', async () => {
    const start = { startFen: newGame().startFen, moves: [] }
    await engine.search({ ...start, limit: { movetime: 50 }, elo: 1320, multiPv: 4 })
    const game = newGame('6k1/5ppp/8/8/8/8/R4PPP/R5K1 w - - 0 1')
    const [first] = await analyzeGame(game, engine)
    expect(first!.score).toEqual({ kind: 'mate', value: 1 } satisfies Score)
    expect(first!.line[0]).toBe('a2a8')
  })

  it('s’annule', async () => {
    const abort = new AbortController()
    const run = analyzeGame(play('e4 e5 Nf3 Nc6'), engine, { signal: abort.signal })
    setTimeout(() => abort.abort(), 100)
    await expect(run).rejects.toThrow()
  })
})
