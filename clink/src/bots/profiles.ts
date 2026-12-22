/** Bots sous 1320 Elo : ils choisissent parmi plusieurs coups, parfois un moins bon. */
export interface HumanLikeStrength {
  kind: 'candidates'
  /** Nombre de coups candidats demandés à Stockfish (MultiPV). */
  candidates: number
  depth: number
  /** Tolérance à la perte de probabilité de gain. Plus c'est haut, plus le bot se trompe. */
  temperature: number
  /** Probabilité de jouer un candidat au hasard, par inattention. */
  blunderRate: number
  /** Mats que le bot sait voir : en combien de coups, et avec quelle probabilité. */
  mateVision: { within: number; chance: number }
  /** Attirance pour certains coups, en probabilité de gain. */
  taste: { capture?: number; check?: number; castle?: number; pawn?: number; quiet?: number }
}

export type Strength =
  | HumanLikeStrength
  /** Force réglée par Stockfish lui-même (UCI_LimitStrength + UCI_Elo). */
  | { kind: 'elo'; elo: number; movetime: number }
  /** Aucune limite de force. */
  | { kind: 'full'; movetime: number }

export interface BotProfile {
  id: string
  name: string
  /** Niveau approximatif, tel qu'affiché. */
  rating: string
  style: string
  description: string
  color: string
  /** Remplissage de son verre, de 0 à 1. */
  level: number
  strength: Strength
  /** Débuts favoris, en notation internationale. Donnent un style sans changer la force. */
  openings: string[]
}

export const BOTS: readonly BotProfile[] = [
  {
    id: 'pip',
    name: 'Pip',
    rating: '400',
    style: 'Étourdi',
    description: 'Vient d’apprendre les règles et oublie souvent ses pièces.',
    color: '#ffd9a0',
    level: 0.1,
    strength: {
      kind: 'candidates',
      candidates: 30,
      depth: 4,
      temperature: 0.16,
      blunderRate: 0.3,
      mateVision: { within: 1, chance: 0.5 },
      taste: { pawn: 0.04 },
    },
    openings: [],
  },
  {
    id: 'margot',
    name: 'Margot',
    rating: '700',
    style: 'Gourmande',
    description: 'Capture tout ce qui passe et réfléchit ensuite.',
    color: '#ff9f6b',
    level: 0.22,
    strength: {
      kind: 'candidates',
      candidates: 24,
      depth: 6,
      temperature: 0.08,
      blunderRate: 0.14,
      mateVision: { within: 1, chance: 0.85 },
      taste: { capture: 0.12, check: 0.05 },
    },
    openings: [],
  },
  {
    id: 'basile',
    name: 'Basile',
    rating: '1000',
    style: 'Prudent',
    description: 'Roque vite, évite les échanges et laisse parfois filer une occasion.',
    color: '#f2c230',
    level: 0.34,
    strength: {
      kind: 'candidates',
      candidates: 16,
      depth: 8,
      temperature: 0.045,
      blunderRate: 0.06,
      mateVision: { within: 2, chance: 0.9 },
      taste: { castle: 0.1, quiet: 0.03 },
    },
    openings: [],
  },
  {
    id: 'ines',
    name: 'Inès',
    rating: '1320',
    style: 'Régulière',
    description: 'Développe ses pièces simplement et attend ton erreur.',
    color: '#8fd6c9',
    level: 0.46,
    strength: { kind: 'elo', elo: 1320, movetime: 400 },
    openings: ['e4 e5 Nf3 Nc6 Bc4 Bc5', 'e4 e5 Nf3 Nc6 Bc4 Nf6 d3', 'd4 d5 Nf3 Nf6 e3'],
  },
  {
    id: 'octave',
    name: 'Octave',
    rating: '1650',
    style: 'Classique',
    description: 'Occupe le centre avec les grands débuts de toujours.',
    color: '#6fb1e8',
    level: 0.58,
    strength: { kind: 'elo', elo: 1650, movetime: 500 },
    openings: ['d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7', 'd4 Nf6 c4 e6 Nc3 d5', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6'],
  },
  {
    id: 'salome',
    name: 'Salomé',
    rating: '2000',
    style: 'Offensive',
    description: 'Choisit les débuts les plus tranchants pour attaquer tôt.',
    color: '#ff6f7d',
    level: 0.7,
    strength: { kind: 'elo', elo: 2000, movetime: 600 },
    openings: [
      'e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 g6',
      'e4 c5 d4 cxd4 c3 dxc3 Nxc3',
      'e4 e5 f4 exf4 Nf3',
      'd4 Nf6 c4 g6 Nc3 Bg7 e4 d6',
    ],
  },
  {
    id: 'viktor',
    name: 'Viktor',
    rating: '2500',
    style: 'Solide',
    description: 'Construit une position sans faille, puis serre lentement.',
    color: '#c7a6ff',
    level: 0.84,
    strength: { kind: 'elo', elo: 2500, movetime: 800 },
    openings: ['c4 e5 Nc3 Nf6 g3', 'e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5', 'd4 d5 c4 c6 Nf3 Nf6 Nc3 e6'],
  },
  {
    id: 'abysse',
    name: 'Abysse',
    rating: '3000+',
    style: 'Sans limite',
    description: 'Stockfish à pleine force. Aucun humain ne gagne ici.',
    color: '#3d2bd1',
    level: 1,
    strength: { kind: 'full', movetime: 1500 },
    openings: [],
  },
]
