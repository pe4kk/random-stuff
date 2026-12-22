import { Dialog } from './Dialog'

const LIBRARIES = [
  ['Stockfish.js 19.0.2', 'moteur d’échecs, GPL-3.0', 'https://github.com/nmrugg/stockfish.js/tree/v19.0.2'],
  ['Stockfish', 'projet d’origine, GPL-3.0', 'https://github.com/official-stockfish/Stockfish'],
  ['chess.js', 'règles du jeu, BSD-2-Clause', 'https://github.com/jhlywa/chess.js'],
  ['React', 'interface, MIT', 'https://github.com/facebook/react'],
  ['Source Serif 4', 'police de caractères, OFL-1.1', 'https://fontsource.org/fonts/source-serif-4'],
] as const

export function Credits({ onClose }: { onClose: () => void }) {
  return (
    <Dialog title="Crédits et licences" onClose={onClose}>
      <p>
        Clink est un logiciel libre, distribué sous{' '}
        <a href="./licence.txt" target="_blank" rel="noreferrer">
          licence GNU GPL version 3
        </a>{' '}
        et sans aucune garantie. Les pièces et les personnages ont été dessinés pour ce projet.
      </p>
      <ul>
        {LIBRARIES.map(([name, role, url]) => (
          <li key={name}>
            <a href={url} target="_blank" rel="noreferrer">
              {name}
            </a>{' '}
            : {role}
          </li>
        ))}
      </ul>
      <div className="actions">
        <button type="button" onClick={onClose}>
          Fermer
        </button>
      </div>
    </Dialog>
  )
}
