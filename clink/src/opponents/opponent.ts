import { chooseBotMove } from '../bots/chooseMove'
import type { BotProfile } from '../bots/profiles'
import { fromUci, type Game, type MoveInput } from '../core/game'
import { getEngine } from '../engine/browser'

/**
 * Tout ce qui peut répondre à un coup. L'écran de jeu ne connaît que cette interface :
 * un joueur en ligne pourra donc remplacer un bot sans changer le reste.
 */
export interface Opponent {
  name: string
  rating: string
  chooseMove(game: Game, signal: AbortSignal): Promise<MoveInput>
}

/** Temps minimal de réponse, pour laisser voir son propre coup. */
const MIN_THINKING = 600

export const botOpponent = (bot: BotProfile): Opponent => ({
  name: bot.name,
  rating: bot.rating,
  async chooseMove(game, signal) {
    const pause = new Promise((resolve) => setTimeout(resolve, MIN_THINKING))
    const engine = getEngine()
    // Début de partie : on efface ce que le moteur a retenu de la précédente.
    if (game.moves.length <= 1) await engine.reset()
    const uci = await chooseBotMove(bot, game, engine, { signal })
    await pause
    return fromUci(uci)
  },
})
