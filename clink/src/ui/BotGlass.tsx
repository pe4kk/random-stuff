import { useId } from 'react'
import type { BotProfile } from '../bots/profiles'

/** Portrait d'un bot : un verre d'autant plus rempli que le bot est fort. */
export function BotGlass({ bot }: { bot: BotProfile }) {
  const clip = useId()
  const top = 86 - bot.level * 66
  return (
    <svg className="glass" viewBox="0 0 80 100" aria-hidden="true">
      <clipPath id={clip}>
        <path d="M13 12 H67 L61 84 Q60 90 54 90 H26 Q20 90 19 84 Z" />
      </clipPath>
      <g clipPath={`url(#${clip})`}>
        <rect width="80" height="100" fill="#fff" opacity=".16" />
        <path d={`M0 ${top} Q20 ${top - 6} 40 ${top} T80 ${top} V100 H0 Z`} fill={bot.color} />
        <path d="M20 16 L25 82" stroke="#fff" strokeWidth="5" strokeLinecap="round" opacity=".35" />
      </g>
      <path d="M10 9 H70 L63.500 85 Q62 93 54 93 H26 Q18 93 16.500 85 Z" fill="none" stroke="#fff" strokeWidth="4" strokeLinejoin="round" />
      <circle cx="31" cy="48" r="7" fill="#fff" />
      <circle cx="49" cy="48" r="7" fill="#fff" />
      <circle cx="32.500" cy="49" r="3.400" fill="#2b1230" />
      <circle cx="50.500" cy="49" r="3.400" fill="#2b1230" />
      <path d="M35 63 Q40 67 45 63" stroke="#fff" strokeWidth="3.500" strokeLinecap="round" fill="none" />
    </svg>
  )
}
