import { useState } from 'react'
import { BOTS, type BotProfile } from '../bots/profiles'
import type { Color } from '../core/game'
import { GameScreen } from './GameScreen'
import { HomeScreen, type ColorChoice } from './HomeScreen'

interface Match {
  id: number
  human: Color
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
  return (
    <GameScreen key={match.id} bot={bot} human={match.human} onRematch={() => start(color)} onLeave={() => setMatch(null)} />
  )
}
