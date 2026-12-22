import { expect, test, type Page } from '@playwright/test'

const square = (page: Page, name: string) => page.locator(`[data-square="${name}"]`)

/** Joue contre Pip puis abandonne, en laissant toujours la dame blanche en prise. */
async function loseQueen(page: Page) {
  await page.goto('/')
  await page.getByRole('button', { name: 'Jouer contre Pip' }).click()
  for (const [i, [from, to]] of [['e2', 'e4'], ['d1', 'g4'], ['g4', 'd7']].entries()) {
    await expect(page.locator('.status.human')).toBeVisible({ timeout: 15_000 })
    if (!(await square(page, to!).getAttribute('data-piece')) && to === 'd7') break
    await square(page, from!).click()
    await square(page, to!).click()
    await expect(page.locator('[data-san]')).toHaveCount(i * 2 + 2, { timeout: 15_000 })
  }
  await page.getByRole('button', { name: 'Abandonner' }).click()
  await page.getByRole('dialog').getByRole('button', { name: 'Abandonner' }).click()
}

test('analyse une partie avec le vrai moteur et la parcourt', async ({ page }) => {
  const errors: string[] = []
  page.on('pageerror', (e) => errors.push(e.message))
  await loseQueen(page)
  const total = await page.locator('[data-san]').count()
  await page.getByRole('button', { name: 'Analyser la partie' }).click()
  await expect(page.getByRole('progressbar')).toBeVisible()
  await expect(page.locator('.summary')).toBeVisible({ timeout: 45_000 })
  await expect(page.locator('.move[data-grade]')).toHaveCount(total)

  // Clavier, boutons et liste mènent aux mêmes positions.
  await page.keyboard.press('ArrowRight')
  await expect(page.locator('.comment h2')).toContainText('1. e4')
  await expect(square(page, 'e4')).toHaveAttribute('data-piece', 'wp')
  await page.getByRole('button', { name: 'Coup précédent' }).click()
  await expect(square(page, 'e2')).toHaveAttribute('data-piece', 'wp')
  await page.getByRole('button', { name: 'Fin', exact: true }).click()
  await expect(page.getByRole('button', { name: 'Coup suivant' })).toBeDisabled()
  await page.locator('.move').nth(2).click()
  await expect(page.locator('.comment h2')).toContainText('2. Dg4')

  // Un coup qui n'est pas le meilleur montre une flèche et une suite.
  const weaker = page.locator('.move[data-grade]:not([data-grade="best"])').first()
  await weaker.click()
  await expect(page.locator('.arrow')).toBeVisible()
  await expect(page.locator('.best-line')).toBeVisible()

  // Toucher la courbe à droite mène à la fin.
  const plot = (await page.locator('.plot').boundingBox())!
  await page.mouse.click(plot.x + plot.width - 2, plot.y + 40)
  await expect(page.getByRole('button', { name: 'Coup suivant' })).toBeDisabled()
  expect(errors).toEqual([])
})

test('annuler l’analyse puis rejouer', async ({ page }) => {
  await loseQueen(page)
  await page.getByRole('button', { name: 'Analyser la partie' }).click()
  await page.getByRole('button', { name: 'Annuler et quitter' }).click()
  await page.getByRole('button', { name: 'Jouer contre Pip' }).click()
  await square(page, 'e2').click()
  await square(page, 'e4').click()
  await expect(page.locator('[data-san]')).toHaveCount(2, { timeout: 15_000 })
})
