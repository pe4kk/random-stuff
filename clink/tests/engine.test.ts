import { afterEach, describe, expect, it } from 'vitest'
import { START_FEN } from '../src/core/game'
import { Engine } from '../src/engine/engine'
import { parseBestMove, parseInfo } from '../src/engine/uci'
import { nodeEngine } from './nodeEngine'

describe('lecture du protocole UCI', () => {
  it('lit centipions, mats et variantes', () => {
    expect(parseInfo('info depth 14 seldepth 24 multipv 2 score cp -26 nodes 1 nps 1 time 7 pv b1c3 b8c6')).toEqual({
      depth: 14, rank: 2, score: { kind: 'cp', value: -26 }, pv: ['b1c3', 'b8c6'],
    })
    expect(parseInfo('info depth 5 score mate -2 pv a1a2')?.score).toEqual({ kind: 'mate', value: -2 })
  })
  it('ignore les lignes incomplètes ou provisoires', () => {
    expect(parseInfo('info depth 0 score mate 0')).toBeNull()
    expect(parseInfo('info depth 9 score cp 30 lowerbound pv e2e4')).toBeNull()
    expect(parseInfo('info string hello')).toBeNull()
  })
  it('lit la réponse finale', () => {
    expect(parseBestMove('bestmove e2e4 ponder e7e5')).toEqual({ move: 'e2e4' })
    expect(parseBestMove('bestmove (none)')).toEqual({ move: null })
    expect(parseBestMove('info depth 1')).toBeNull()
  })
})

describe('moteur', () => {
  let engine: Engine
  afterEach(() => engine.dispose())
  const start = { startFen: START_FEN, moves: [] }

  it('renvoie plusieurs candidats distincts et classés', async () => {
    engine = nodeEngine()
    const { bestMove, lines } = await engine.search({ ...start, limit: { depth: 8 }, multiPv: 5 })
    expect(lines).toHaveLength(5)
    expect(lines[0]!.pv[0]).toBe(bestMove)
    expect(new Set(lines.map((l) => l.pv[0])).size).toBe(5)
  })

  it('interrompt une recherche annulée puis continue à répondre', async () => {
    engine = nodeEngine()
    const abort = new AbortController()
    const long = engine.search({ ...start, limit: { movetime: 15_000 } }, abort.signal)
    const next = engine.search({ ...start, limit: { depth: 4 } })
    setTimeout(() => abort.abort(), 500)
    const startedAt = Date.now()
    await expect(long).rejects.toThrow()
    expect((await next).bestMove).toMatch(/^[a-h][1-8]/)
    expect(Date.now() - startedAt).toBeLessThan(5000)
  })

  it('remonte une panne aux recherches en cours et suivantes', async () => {
    let crash: (e: Error) => void = () => {}
    engine = new Engine({ send() {}, onLine() {}, onError: (l) => (crash = l), close() {} })
    const search = engine.search({ ...start, limit: { depth: 1 } })
    crash(new Error('panne'))
    await expect(search).rejects.toThrow('panne')
    await expect(engine.search({ ...start, limit: { depth: 1 } })).rejects.toThrow('panne')
    expect(engine.failed).toBe(true)
  })
})
