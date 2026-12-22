import { spawn } from 'node:child_process'
import { createRequire } from 'node:module'
import { createInterface } from 'node:readline'
import { Engine } from '../src/engine/engine'

/** Le vrai Stockfish, le même fichier que dans le navigateur, lancé comme processus. */
export function nodeEngine(): Engine {
  const path = createRequire(import.meta.url).resolve('stockfish/bin/stockfish-19-lite-single.js')
  const child = spawn(process.execPath, [path], { stdio: ['pipe', 'pipe', 'ignore'] })
  const output = createInterface({ input: child.stdout })
  return new Engine({
    send: (command) => child.stdin.write(command + '\n'),
    onLine: (listener) => output.on('line', listener),
    onError: (listener) => child.on('error', listener),
    close: () => child.kill(),
  })
}
