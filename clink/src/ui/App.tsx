import { useState } from 'react'
import { BOTS, type BotProfile } from '../bots/profiles'
import type { Color, Game } from '../core/game'
import { GameScreen } from './GameScreen'
import { HomeScreen, type ColorChoice } from './HomeScreen'
import { ReviewScreen } from './review/ReviewScreen'

interface Match {
  id: number
  human: Color
  /** Partie terminée en cours d'analyse. */
  reviewed?: Game
}

const draw = (choice: ColorChoice): Color => (choice === 'random' ? (Math.random() < 0.5 ? 'w' : 'b') : choice)

export function App() {
  const [bot, setBot] = useState<BotProfile>(BOTS[0]!)
  const [color, setColor] = useState<ColorChoice>('w')
  const [match, setMatch] = useState<Match | null>(null)

  const start = (choice: ColorChoice) => setMatch((m) => ({ id: (m?.id ?? 0) + 1, human: draw(choice) }))

  if (!match) {
    return (
      <HomeScreen
        initialBot={bot}
        initialColor={color}
        onStart={(chosenBot, chosenColor) => {
          setBot(chosenBot)
          setColor(chosenColor)
          start(chosenColor)
        }}
      />
    )
  }
  const common = { bot, human: match.human, onRematch: () => start(color), onLeave: () => setMatch(null) }
  if (match.reviewed) return <ReviewScreen {...common} game={match.reviewed} />
  return <GameScreen key={match.id} {...common} onReview={(reviewed) => setMatch({ ...match, reviewed })} />
}
