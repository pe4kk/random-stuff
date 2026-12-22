import { Chess } from 'chess.js'
import { describe, expect, it } from 'vitest'
import {
  checkedKing, currentFen, fromUci, getOutcome, legalMoves, newGame, playMove, resign,
  toFrenchSan, toPgn, toUci, turnOf, type Game,
} from '../src/core/game'
import { trackPieces } from '../src/core/pieces'
import { play, seeded } from './helpers'

describe('coups', () => {
  it('refuse un coup illégal sans modifier la partie', () => {
    const game = newGame()
    expect(playMove(game, { from: 'e2', to: 'e5' })).toBeNull()
    expect(game.moves).toHaveLength(0)
    expect(turnOf(game)).toBe('w')
  })

  it('refuse une promotion sans pièce choisie, accepte la sous-promotion', () => {
    const game = newGame('8/P6k/8/8/8/8/8/K7 w - - 0 1')
    expect(playMove(game, { from: 'a7', to: 'a8' })).toBeNull()
    expect(playMove(game, fromUci('a7a8n'))?.moves[0]).toMatchObject({ san: 'a8=N', promotion: 'n' })
  })

  it('regroupe les quatre promotions en une seule case d’arrivée', () => {
    const moves = legalMoves(newGame('8/P6k/8/8/8/8/8/K7 w - - 0 1')).filter((m) => m.from === 'a7')
    expect(moves).toEqual([{ from: 'a7', to: 'a8', capture: false, promotion: true }])
  })

  it('convertit la notation UCI dans les deux sens', () => {
    for (const uci of ['e2e4', 'a7a8q']) expect(toUci(fromUci(uci))).toBe(uci)
  })

  it('traduit la notation en français', () => {
    expect(['Nf3', 'Bxe5+', 'Qh7#', 'Rad1', 'Kg1', 'e8=Q', 'O-O', 'bxc3'].map(toFrenchSan)).toEqual([
      'Cf3', 'Fxe5+', 'Dh7#', 'Tad1', 'Rg1', 'e8=D', 'O-O', 'bxc3',
    ])
  })
})

describe('fin de partie', () => {
  it.each<[string, Game, unknown]>([
    ['mat par les Blancs', play('e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#'), { winner: 'w', reason: 'checkmate' }],
    ['mat par les Noirs', play('f3 e5 g4 Qh4#'), { winner: 'b', reason: 'checkmate' }],
    ['partie en cours', play('e4 e5'), null],
    ['pat', play('Qc7', 'k7/8/8/2Q5/8/8/8/K7 w - - 0 1'), { winner: null, reason: 'stalemate' }],
    ['matériel insuffisant', play('Kxb2', '8/8/8/8/7k/8/1r6/K7 w - - 0 1'), { winner: null, reason: 'insufficient-material' }],
    ['triple répétition', play('Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1 Ng8'), { winner: null, reason: 'threefold-repetition' }],
    ['règle des 50 coups', play('Rb1', '7k/8/8/8/8/8/8/R3K3 w - - 99 80'), { winner: null, reason: 'fifty-moves' }],
    ['abandon', resign(play('e4'), 'b'), { winner: 'w', reason: 'resignation' }],
  ])('%s', (_name, game, expected) => {
    expect(getOutcome(game)).toEqual(expected)
  })

  it('n’accepte plus de coup ni d’abandon ensuite', () => {
    const over = play('f3 e5 g4 Qh4#')
    expect(resign(over, 'b')).toBe(over)
    expect(playMove(resign(newGame(), 'w'), { from: 'e2', to: 'e4' })).toBeNull()
  })

  it('signale le roi en échec', () => {
    expect(checkedKing(play('e4 f6 Qh5+'))).toBe('e8')
    expect(checkedKing(newGame())).toBeNull()
  })
})

describe('PGN', () => {
  it('exporte les coups et le résultat', () => {
    const pgn = toPgn(play('f3 e5 g4 Qh4#'), { White: 'Moi', Black: 'Pip' })
    expect(pgn).toContain('[White "Moi"]')
    expect(pgn).toContain('[Result "0-1"]')
    expect(pgn).toContain('1. f3 e5 2. g4 Qh4# 0-1')
  })
})

describe('suivi des pièces', () => {
  const onBoard = (game: Game) => trackPieces(game).map((p) => p.square + p.color + p.type).sort()
  const expected = (game: Game) =>
    new Chess(currentFen(game)).board().flat().flatMap((c) => (c ? [c.square + c.color + c.type] : [])).sort()

  it('suit roques, prise en passant et promotion', () => {
    for (const game of [
      play('e4 e5 Nf3 Nc6 Bc4 Bc5 O-O'),
      play('d4 d5 Nc3 Nc6 Bf4 Bf5 Qd2 Qd7 O-O-O O-O-O'),
      play('e4 a6 e5 d5 exd6'),
      play('h4 g5 hxg5 h6 gxh6 a6 h7 a5 hxg8=Q'),
    ]) expect(onBoard(game)).toEqual(expected(game))
  })

  it('reste exact sur des parties aléatoires', () => {
    const random = seeded(7)
    for (let n = 0; n < 15; n++) {
      let game = newGame()
      for (let i = 0; i < 120 && !getOutcome(game); i++) {
        const moves = new Chess(currentFen(game)).moves({ verbose: true })
        game = playMove(game, fromUci(moves[Math.floor(random() * moves.length)]!.lan))!
      }
      expect(onBoard(game)).toEqual(expected(game))
      expect(new Set(trackPieces(game).map((p) => p.id)).size).toBe(expected(game).length)
    }
  })
})
