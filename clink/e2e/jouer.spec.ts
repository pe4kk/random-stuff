import { expect, test, type Page } from '@playwright/test'
import { Chess } from 'chess.js'

const square = (page: Page, name: string) => page.locator(`[data-square="${name}"]`)

async function start(page: Page, bot: string, color = 'Blancs') {
  await page.goto('/')
  await page.locator('.bots label', { hasText: bot }).click()
  await page.locator('.colors label', { hasText: color }).click()
  await page.getByRole('button', { name: `Jouer contre ${bot}` }).click()
}

/** Clic à la souris sur ordinateur, vrai toucher sur mobile. */
async function click(page: Page, from: string, to: string) {
  const touch = test.info().project.use.hasTouch
  for (const name of [from, to]) await (touch ? square(page, name).tap() : square(page, name).click())
}

/** Remplace Stockfish par un moteur qui récite des coups : rend la partie prévisible. */
async function scriptedEngine(page: Page, replies: string[]) {
  await page.route('**/stockfish-*.js', (route) =>
    route.fulfill({
      contentType: 'text/javascript',
      body: `let side
        const replies = ${JSON.stringify(replies)}
        onmessage = ({ data }) => {
          if (data === 'uci') postMessage('uciok')
          if (data === 'isready') postMessage('readyok')
          if (data.startsWith('position')) side = data.split(' moves ')[1]?.split(' ').length % 2 ? 'g8f6' : 'g1f3'
          if (data.startsWith('go')) {
            // Pendant l'analyse, les répliques sont épuisées : évaluation neutre et coup générique.
            const move = replies.shift() ?? side
            postMessage('info depth 1 score cp 0 pv ' + move)
            postMessage('bestmove ' + move)
          }
        }`,
    }),
  )
}

const sans = (page: Page) => page.locator('[data-san]').evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.san!))

test('joue une partie entière contre le vrai moteur', async ({ page }) => {
  test.setTimeout(240_000)
  const errors: string[] = []
  page.on('pageerror', (e) => errors.push(e.message))
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()))
  await start(page, 'Abysse')
  const chess = new Chess()
  // Coups volontairement quelconques : Abysse doit mater.
  for (let n = 0; n < 80; n++) {
    await expect(page.locator('.status')).toHaveClass(/human|over/, { timeout: 15_000 })
    if (await page.locator('.status.over').count()) break
    chess.reset()
    for (const san of await sans(page)) chess.move(san)
    const move = chess.moves({ verbose: true }).filter((m) => !m.promotion)[0]!
    await click(page, move.from, move.to)
  }
  await expect(page.locator('.status')).toContainText('Tu as perdu. Échec et mat.')
  await page.getByRole('button', { name: 'Revanche' }).click()
  await expect(page.locator('[data-san]')).toHaveCount(0)
  expect(errors).toEqual([])
})

test('glisser-déposer, coups légaux et coup illégal', async ({ page }) => {
  await scriptedEngine(page, ['e7e5'])
  await start(page, 'Abysse')
  await square(page, 'g1').click()
  await expect(page.locator('.square.target')).toHaveCount(2)
  await square(page, 'g1').click()
  await expect(page.locator('.square.target')).toHaveCount(0)

  const drag = async (from: string, to: string) => {
    const [a, b] = [(await square(page, from).boundingBox())!, (await square(page, to).boundingBox())!]
    await page.mouse.move(a.x + a.width / 2, a.y + a.height / 2)
    await page.mouse.down()
    await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2, { steps: 6 })
    await page.mouse.up()
  }
  await drag('e2', 'e5')
  await expect(square(page, 'e2')).toHaveAttribute('data-piece', 'wp')
  await drag('e2', 'e4')
  await expect(square(page, 'e4')).toHaveAttribute('data-piece', 'wp')
  await expect(square(page, 'e5')).toHaveAttribute('data-piece', 'bp')
  expect(await sans(page)).toEqual(['e4', 'e5'])
})

test('promotion : choix de la pièce, annulation possible', async ({ page }) => {
  await scriptedEngine(page, ['g7g5', 'h7h6', 'a7a6', 'a6a5', 'b7b6'])
  await start(page, 'Abysse')
  for (const [i, [from, to]] of [['h2', 'h4'], ['h4', 'g5'], ['g5', 'h6'], ['h6', 'h7']].entries()) {
    await expect(page.locator('.status.human')).toBeVisible()
    await click(page, from!, to!)
    await expect(page.locator('[data-san]')).toHaveCount(i * 2 + 2)
  }
  await click(page, 'h7', 'g8')
  await expect(page.getByRole('dialog').getByRole('button')).toHaveCount(4)
  await page.keyboard.press('Escape')
  await expect(square(page, 'h7')).toHaveAttribute('data-piece', 'wp')
  await click(page, 'h7', 'g8')
  await page.getByRole('button', { name: 'cavalier', exact: true }).click()
  await expect(square(page, 'g8')).toHaveAttribute('data-piece', 'wn')
  await expect(page.locator('[data-san="hxg8=N"]')).toHaveText('hxg8=C')
})

test('avec les Noirs : échiquier retourné, le bot commence', async ({ page }) => {
  await scriptedEngine(page, ['e2e4'])
  await start(page, 'Abysse', 'Noirs')
  await expect(square(page, 'e4')).toHaveAttribute('data-piece', 'wp')
  const [h1, a8] = [(await square(page, 'h1').boundingBox())!, (await square(page, 'a8').boundingBox())!]
  expect(h1.y).toBeLessThan(a8.y)
  expect(h1.x).toBeLessThan(a8.x)
})

test('jouable au clavier', async ({ page }) => {
  await scriptedEngine(page, ['e7e5'])
  await start(page, 'Abysse')
  await square(page, 'e2').focus()
  await page.keyboard.press('Enter')
  await page.keyboard.press('ArrowUp')
  await page.keyboard.press('ArrowUp')
  await page.keyboard.press('Enter')
  await expect(square(page, 'e4')).toHaveAttribute('data-piece', 'wp')
})

test('mat, abandon et nouvelle partie', async ({ page }) => {
  await scriptedEngine(page, ['e7e5', 'a7a6', 'a6a5'])
  await start(page, 'Abysse')
  for (const [i, [from, to]] of [['e2', 'e4'], ['f1', 'c4'], ['d1', 'h5']].entries()) {
    await click(page, from!, to!)
    await expect(page.locator('[data-san]')).toHaveCount(i * 2 + 2)
  }
  await click(page, 'h5', 'f7')
  await expect(page.locator('.status')).toContainText('Tu as gagné. Échec et mat.')

  await page.getByRole('button', { name: 'Revanche' }).click()
  await page.getByRole('button', { name: 'Abandonner' }).click()
  await page.getByRole('dialog').getByRole('button', { name: 'Abandonner' }).click()
  await expect(page.locator('.status')).toContainText('Tu as perdu. Abandon.')
  await page.getByRole('button', { name: 'Nouvelle partie' }).click()
  await expect(page.getByRole('heading', { name: 'Clink' })).toBeVisible()
})

test('moteur en panne : message puis relance', async ({ page }) => {
  await page.route('**/stockfish-*.js', (route) => route.fulfill({ contentType: 'text/javascript', body: 'throw new Error("panne")' }))
  await start(page, 'Abysse')
  await click(page, 'e2', 'e4')
  await expect(page.locator('.status')).toContainText('Le moteur s’est arrêté.')
  await page.unroute('**/stockfish-*.js')
  await page.getByRole('button', { name: 'Relancer le moteur' }).click()
  await expect(page.locator('[data-san]')).toHaveCount(2, { timeout: 15_000 })
})
