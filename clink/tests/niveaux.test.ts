import { afterAll, describe, expect, it } from 'vitest'
import { chooseBotMove } from '../src/bots/chooseMove'
import { BOTS } from '../src/bots/profiles'
import { fromUci, getOutcome, newGame, playMove, turnOf } from '../src/core/game'
import { seeded } from './helpers'
import { nodeEngine } from './nodeEngine'

/**
 * Tournoi entre bots voisins : vérifie l'ordre des niveaux, pas leur Elo exact.
 * Long, donc lancé seulement par `npm run test:niveaux`.
 * Variables facultatives : PARTIES (nombre par match) et GRAINE (autre tirage).
 */
const GAMES = Number(process.env.PARTIES ?? 20)
const SEED = Number(process.env.GRAINE ?? 0)

describe.runIf(process.env.TOURNOI)('tournoi', () => {
  const engine = nodeEngine()
  afterAll(() => engine.dispose())

  for (const [i, stronger] of BOTS.slice(1, 5).entries()) {
    const weaker = BOTS[i]!
    it(`${stronger.name} bat ${weaker.name}`, { timeout: 3_600_000 }, async () => {
      const random = seeded(SEED * 100 + i + 1)
      let points = 0
      let plies = 0
      for (let n = 0; n < GAMES; n++) {
        const strongColor = n % 2 ? 'b' : 'w'
        let game = newGame()
        await engine.reset()
        while (!getOutcome(game) && game.moves.length < 300) {
          const bot = turnOf(game) === strongColor ? stronger : weaker
          game = playMove(game, fromUci(await chooseBotMove(bot, game, engine, { random })))!
        }
        plies += game.moves.length
        const winner = getOutcome(game)?.winner
        points += winner === strongColor ? 1 : winner ? 0 : 0.5
      }
      console.log(`${stronger.name} – ${weaker.name} : ${points}/${GAMES}, ${Math.round(plies / GAMES)} demi-coups`)
      expect(points).toBeGreaterThan(GAMES / 2)
    })
  }
})
