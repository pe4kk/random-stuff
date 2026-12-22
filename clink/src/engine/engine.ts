import { parseBestMove, parseInfo, type EngineLine } from './uci'

/** Canal vers Stockfish : un Web Worker dans le navigateur, un processus dans les tests. */
export interface EngineTransport {
  send(command: string): void
  onLine(listener: (line: string) => void): void
  onError(listener: (error: Error) => void): void
  close(): void
}

export interface SearchRequest {
  startFen: string
  /** Coups joués depuis `startFen`, en UCI. */
  moves: string[]
  limit: { depth?: number; movetime?: number; nodes?: number }
  /** Nombre de coups candidats à renvoyer (1 par défaut). */
  multiPv?: number
  /** Force limitée (1320 à 3190). Absent : pleine force. */
  elo?: number
}

export interface SearchResult {
  bestMove: string | null
  /** Candidats du meilleur au moins bon, sans doublon. */
  lines: EngineLine[]
}

const START_TIMEOUT = 45_000
const REPLY_MARGIN = 30_000

/** Pilote un moteur UCI. Les recherches sont exécutées une par une, dans l'ordre. */
export class Engine {
  private queue: Promise<unknown>
  private listener: ((line: string) => void) | null = null
  private rejectPending: ((error: Error) => void) | null = null
  private failure: Error | null = null
  private options = new Map<string, string>()

  constructor(private transport: EngineTransport) {
    transport.onLine((line) => this.listener?.(line))
    transport.onError((error) => this.fail(error))
    this.queue = this.exchange(['uci'], (line) => line === 'uciok', START_TIMEOUT)
    this.queue.catch(() => {})
  }

  get failed(): boolean {
    return this.failure !== null
  }

  /** Vide la mémoire du moteur entre deux parties. */
  reset(): Promise<void> {
    return this.enqueue(async () => {
      await this.exchange(['ucinewgame', 'isready'], (line) => line === 'readyok', START_TIMEOUT)
    })
  }

  search(request: SearchRequest, signal?: AbortSignal): Promise<SearchResult> {
    return this.enqueue(async () => {
      signal?.throwIfAborted()
      const lines = new Map<number, EngineLine>()
      let bestMove: string | null = null
      const stop = () => this.transport.send('stop')
      signal?.addEventListener('abort', stop)
      try {
        const { limit } = request
        const moves = request.moves.length ? ` moves ${request.moves.join(' ')}` : ''
        await this.exchange(
          [
            ...this.optionCommands({
              MultiPV: String(request.multiPv ?? 1),
              UCI_LimitStrength: String(request.elo !== undefined),
              ...(request.elo !== undefined && { UCI_Elo: String(request.elo) }),
            }),
            `position fen ${request.startFen}${moves}`,
            'go' +
              (limit.depth ? ` depth ${limit.depth}` : '') +
              (limit.nodes ? ` nodes ${limit.nodes}` : '') +
              (limit.movetime ? ` movetime ${limit.movetime}` : ''),
          ],
          (line) => {
            const info = parseInfo(line)
            if (info) lines.set(info.rank, info)
            const best = parseBestMove(line)
            if (best) bestMove = best.move
            return best !== null
          },
          (limit.movetime ?? 0) + REPLY_MARGIN,
        )
      } finally {
        signal?.removeEventListener('abort', stop)
      }
      signal?.throwIfAborted()
      return { bestMove, lines: distinctLines([...lines.values()]) }
    })
  }

  dispose(): void {
    this.fail(new Error('Moteur arrêté'))
  }

  private enqueue<T>(task: () => Promise<T>): Promise<T> {
    const result = this.queue.then(() => {
      if (this.failure) throw this.failure
      return task()
    })
    // Une recherche annulée ne doit pas bloquer les suivantes ; une panne, si.
    this.queue = result.catch(() => {
      if (this.failure) throw this.failure
    })
    this.queue.catch(() => {})
    return result
  }

  private exchange(commands: string[], done: (line: string) => boolean, timeout: number) {
    return new Promise<void>((resolve, reject) => {
      const timer = setTimeout(() => this.fail(new Error('Le moteur ne répond pas')), timeout)
      const finish = () => {
        clearTimeout(timer)
        this.listener = null
        this.rejectPending = null
      }
      this.rejectPending = (error) => {
        finish()
        reject(error)
      }
      this.listener = (line) => {
        if (!done(line)) return
        finish()
        resolve()
      }
      for (const command of commands) this.transport.send(command)
    })
  }

  private optionCommands(wanted: Record<string, string>): string[] {
    return Object.entries(wanted)
      .filter(([name, value]) => this.options.get(name) !== value)
      .map(([name, value]) => {
        this.options.set(name, value)
        return `setoption name ${name} value ${value}`
      })
  }

  private fail(error: Error): void {
    if (this.failure) return
    this.failure = error
    this.transport.close()
    this.rejectPending?.(error)
  }
}

/** Une recherche interrompue peut citer deux fois le même coup : on garde le calcul le plus profond. */
function distinctLines(lines: EngineLine[]): EngineLine[] {
  const byMove = new Map<string, EngineLine>()
  for (const line of lines) {
    const known = byMove.get(line.pv[0]!)
    if (!known || line.depth > known.depth) byMove.set(line.pv[0]!, line)
  }
  return [...byMove.values()].sort((a, b) => a.rank - b.rank)
}
