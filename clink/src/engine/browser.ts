import engineUrl from 'stockfish/bin/stockfish-19-lite-single.js?url'
import wasmUrl from 'stockfish/bin/stockfish-19-lite-single.wasm?url'
import { Engine, type EngineTransport } from './engine'

function workerTransport(): EngineTransport {
  // Stockfish.js lit l'adresse de son fichier .wasm après le « # ».
  const wasm = new URL(wasmUrl, document.baseURI).href
  const worker = new Worker(`${new URL(engineUrl, document.baseURI).href}#${encodeURIComponent(wasm)}`)
  return {
    send: (command) => worker.postMessage(command),
    onLine: (listener) => worker.addEventListener('message', (e) => listener(String(e.data))),
    onError: (listener) =>
      worker.addEventListener('error', (e) => listener(new Error(e.message || 'Moteur indisponible'))),
    close: () => worker.terminate(),
  }
}

let engine: Engine | null = null

/** Un seul moteur pour toute l'application, recréé s'il est tombé en panne. */
export function getEngine(): Engine {
  if (!engine || engine.failed) engine = new Engine(workerTransport())
  return engine
}
