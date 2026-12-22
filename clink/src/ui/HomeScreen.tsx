import { useState } from 'react'
import { BOTS, type BotProfile } from '../bots/profiles'
import type { Color } from '../core/game'
import { BotGlass } from './BotGlass'
import { Credits } from './Credits'
import { Piece } from './Piece'

export type ColorChoice = Color | 'random'

const COLORS: { value: ColorChoice; label: string }[] = [
  { value: 'w', label: 'Blancs' },
  { value: 'random', label: 'Au hasard' },
  { value: 'b', label: 'Noirs' },
]

interface Props {
  initialBot: BotProfile
  initialColor: ColorChoice
  onStart: (bot: BotProfile, color: ColorChoice) => void
}

export function HomeScreen({ initialBot, initialColor, onStart }: Props) {
  const [bot, setBot] = useState(initialBot)
  const [color, setColor] = useState(initialColor)
  const [credits, setCredits] = useState(false)

  return (
    <main className="home">
      <header>
        <h1>Clink</h1>
        <p>Choisis ton adversaire. Plus son verre est plein, plus il est fort.</p>
      </header>

      <form
        onSubmit={(e) => {
          e.preventDefault()
          onStart(bot, color)
        }}
      >
        <fieldset className="bots">
          <legend className="visually-hidden">Adversaire</legend>
          {BOTS.map((b) => (
            <label key={b.id}>
              <input type="radio" name="bot" value={b.id} checked={b === bot} onChange={() => setBot(b)} />
              <BotGlass bot={b} />
              <span className="name">{b.name}</span>
              <span className="rating">≈ {b.rating}</span>
            </label>
          ))}
        </fieldset>

        <div className="start">
          <p className="pitch" aria-live="polite">
            <strong>
              {bot.name}, {bot.style.toLowerCase()}
            </strong>
            {bot.description}
          </p>
          <fieldset className="colors">
            <legend className="visually-hidden">Ta couleur</legend>
            {COLORS.map(({ value, label }) => (
              <label key={value}>
                <input type="radio" name="color" value={value} checked={value === color} onChange={() => setColor(value)} />
                <span className="swatch">
                  {value !== 'b' && <Piece type="k" color="w" />}
                  {value !== 'w' && <Piece type="k" color="b" />}
                </span>
                {label}
              </label>
            ))}
          </fieldset>
          <button type="submit" className="primary">
            Jouer contre {bot.name}
          </button>
        </div>
      </form>

      <footer>
        <p>Les niveaux Elo sont approximatifs et ne correspondent pas à un classement officiel.</p>
        <button type="button" className="link" onClick={() => setCredits(true)}>
          Crédits et licences
        </button>
      </footer>
      {credits && <Credits onClose={() => setCredits(false)} />}
    </main>
  )
}
