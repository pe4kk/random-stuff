import { useId } from 'react'
import type { BotProfile } from '../bots/profiles'

interface Look {
  skin: string
  hair: string
  /** Forme des cheveux, dessinée par-dessus le visage. */
  cut: string
  shirt: string
  glasses?: boolean
  serious?: boolean
}

const LOOKS: Record<string, Look> = {
  pip: { skin: '#f6cfae', hair: '#d98a3a', shirt: '#e0b040', cut: 'M27 42 Q30 16 52 18 Q74 18 73 42 Q60 28 46 34 Z' },
  margot: { skin: '#e2a57a', hair: '#7a2f1d', shirt: '#c4532f', cut: 'M24 62 Q18 16 50 16 Q82 16 76 62 L70 62 Q72 38 58 32 Q40 40 30 38 L30 62 Z' },
  basile: { skin: '#c98a5e', hair: '#3d3632', shirt: '#6e7f4f', glasses: true, cut: 'M28 40 Q30 20 50 20 Q70 20 72 40 Q50 30 28 40 Z' },
  ines: { skin: '#8d5a3b', hair: '#1a1412', shirt: '#4b7f95', cut: 'M26 46 Q20 14 50 14 Q80 14 74 46 Q66 30 50 30 Q34 30 26 46 Z' },
  octave: { skin: '#f3c6a5', hair: '#a39a90', shirt: '#7a5b72', glasses: true, cut: 'M27 44 Q24 30 34 24 L33 40 Z M73 44 Q76 30 66 24 L67 40 Z' },
  salome: { skin: '#b87850', hair: '#8b1e1e', shirt: '#b03a48', cut: 'M24 70 Q14 14 52 14 Q86 14 76 70 L69 66 Q74 40 50 30 Q30 38 31 66 Z' },
  viktor: { skin: '#efc3a0', hair: '#4a3426', shirt: '#4a4541', serious: true, cut: 'M28 38 L30 20 H70 L72 38 Q50 28 28 38 Z' },
  abysse: { skin: '#5c3a28', hair: '#14100e', shirt: '#1f1a17', serious: true, cut: 'M22 72 Q16 10 50 10 Q84 10 78 72 L70 60 Q72 34 50 30 Q28 34 30 60 Z' },
}

const INK = '#1f1a17'

/** Portrait dessiné pour Clink, un par bot. */
export function BotPortrait({ bot }: { bot: BotProfile }) {
  const clip = useId()
  const look = LOOKS[bot.id]
  if (!look) return null
  return (
    <svg className="portrait" viewBox="0 0 100 100" aria-hidden="true">
      <clipPath id={clip}>
        <circle cx="50" cy="50" r="48" />
      </clipPath>
      <g clipPath={`url(#${clip})`}>
        <rect width="100" height="100" fill="#ead2a8" />
        <path d="M12 104 Q14 76 50 76 Q86 76 88 104 Z" fill={look.shirt} />
        <rect x="42" y="62" width="16" height="20" rx="7" fill={look.skin} />
        <ellipse cx="50" cy="48" rx="21" ry="24" fill={look.skin} />
        <path d={look.cut} fill={look.hair} />
        <circle cx="42" cy="50" r="2.4" fill={INK} />
        <circle cx="58" cy="50" r="2.4" fill={INK} />
        <path d={`M43 61 Q50 ${look.serious ? 61 : 66} 57 61`} fill="none" stroke={INK} strokeWidth="2.2" strokeLinecap="round" />
        {look.glasses && (
          <g fill="none" stroke={INK} strokeWidth="2">
            <circle cx="42" cy="50" r="7" />
            <circle cx="58" cy="50" r="7" />
            <path d="M49 50 H51" />
          </g>
        )}
      </g>
      <circle cx="50" cy="50" r="48" fill="none" stroke="#d9a441" strokeWidth="3" />
    </svg>
  )
}
