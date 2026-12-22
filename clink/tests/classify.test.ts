import { describe, expect, it } from 'vitest'
import type { Score } from '../src/core/evaluation'
import { classifyMove, type Grade } from '../src/review/classify'

const cp = (value: number): Score => ({ kind: 'cp', value })
const mate = (value: number): Score => ({ kind: 'mate', value })
/** `before` vu par le joueur, `after` vu par son adversaire, comme le donne le moteur. */
const grade = (before: Score, after: Score, isEngineChoice = false) =>
  classifyMove({ before, after, isEngineChoice }).grade

describe('perte de probabilité de gain', () => {
  it.each<[string, Score, Score, Grade]>([
    ['aucune perte', cp(30), cp(-30), 'excellent'],
    ['perte de 1,8 point', cp(0), cp(20), 'excellent'],
    ['perte de 3,7 points', cp(0), cp(40), 'good'],
    ['perte de 6,4 points', cp(0), cp(70), 'inaccuracy'],
    ['perte de 12 points', cp(0), cp(135), 'mistake'],
    ['perte de 25 points', cp(0), cp(300), 'blunder'],
    ['gain total retourné', cp(500), cp(500), 'blunder'],
  ])('%s', (_name, before, after, expected) => expect(grade(before, after)).toBe(expected))

  it('juge la même perte en centipions selon la position', () => {
    // 200 centipions perdus : grave à égalité, sans importance quand tout est gagné.
    expect(grade(cp(0), cp(200))).toBe('blunder')
    expect(grade(cp(1500), cp(-1300))).toBe('excellent')
    expect(grade(cp(-1300), cp(1500))).toBe('excellent')
  })

  it('ne donne jamais de perte négative', () => {
    expect(classifyMove({ before: cp(0), after: cp(-200), isEngineChoice: false })).toEqual({ grade: 'excellent', loss: 0 })
  })

  it('classe toujours le choix du moteur comme meilleur', () => {
    expect(grade(cp(20), cp(60), true)).toBe('best')
    expect(grade(mate(-1), mate(1), true)).toBe('best')
  })
})

describe('mats', () => {
  it('donner mat est le meilleur coup, même s’il diffère de celui du moteur', () => {
    expect(grade(mate(1), mate(0))).toBe('best')
    expect(grade(cp(900), mate(0))).toBe('best')
  })

  it('garder le mat : aussi vite ou plus lentement', () => {
    // Mat en 3 avant le coup : au mieux, il reste mat en 2 après.
    expect(grade(mate(3), mate(-2))).toBe('best')
    expect(grade(mate(3), mate(-6))).toBe('excellent')
  })

  it('manquer un mat visible est toujours une faute', () => {
    expect(grade(mate(2), cp(-2000))).toBe('inaccuracy')
    expect(grade(mate(2), cp(-300))).toBe('blunder')
    expect(grade(mate(2), cp(0))).toBe('blunder')
  })

  it('manquer un mat lointain en restant gagnant n’est pas une faute', () => {
    expect(grade(mate(14), cp(-2000))).toBe('good')
  })

  it('permettre un mat', () => {
    expect(grade(cp(0), mate(1))).toBe('blunder')
    expect(grade(cp(-700), mate(3))).toBe('inaccuracy')
    expect(grade(cp(-1500), mate(3))).toBe('good')
    expect(grade(mate(2), mate(2))).toBe('blunder')
  })

  it('un mat déjà inévitable n’est plus une faute', () => {
    expect(grade(mate(-4), mate(2))).toBe('excellent')
    expect(grade(mate(-4), cp(100))).toBe('excellent')
  })

  it('gâcher un gain par un pat est une gaffe', () => {
    expect(grade(mate(3), cp(0))).toBe('blunder')
    expect(grade(cp(900), cp(0))).toBe('blunder')
  })
})
