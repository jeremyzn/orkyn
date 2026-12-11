import { expect, test } from 'claude-code/testing'
import type { TurnStepResult } from 'claude-code'

import { budgetNotice, detectLevel, fmt, isDeepWorkflow, isOrkynPrompt, parsePending } from '../hooks/orkyn-mod'
import type { Mission } from '../types'

const PANE = {
  plugin: 'orkyn',
  component: 'Pane',
  requestId: 'orkyn',
  props: {
    title: 'Orkyn',
    isFocused: false,
    bodyColumns: 40,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 30 },
    view: {},
  },
} as const

const step = (answer: string, fresh: number, agentId?: string) => ({
  turnId: 't1',
  index: 0,
  model: 'claude-sonnet-5-5',
  messageCount: 1,
  ...(agentId ? { agentId } : {}),
})

const result = (answer: string, fresh: number): TurnStepResult => ({
  turnId: 't1',
  index: 0,
  answer,
  toolUses: [],
  stopReason: 'end_turn' as const,
  usage: {
    model: 'claude-sonnet-5-5',
    input_tokens: fresh,
    output_tokens: 0,
    cache_read_input_tokens: 1000,
    cache_creation_input_tokens: 0,
  },
})

test('fonctions pures : commande, niveau, actions à valider, format', async () => {
  expect(isOrkynPrompt('/orkyn ajoute un bouton')).toBe(true)
  expect(isOrkynPrompt('/orkyn:orkyn aide')).toBe(true)
  expect(isOrkynPrompt('/orkynx')).toBe(false)
  expect(isOrkynPrompt('ajoute /orkyn')).toBe(false)
  expect(isOrkynPrompt('/orkyn:audit src')).toBe(true)
  expect(isOrkynPrompt('/orkyn:revue')).toBe(true)
  expect(isOrkynPrompt('/orkyn:autre')).toBe(false)
  expect(isDeepWorkflow('/orkyn:audit src')).toBe(true)
  expect(isDeepWorkflow('/orkyn corrige le bug')).toBe(false)
  expect(detectLevel('Niveau : standard, plusieurs fichiers.')).toBe('standard')
  expect(detectLevel('**Niveau** : approfondi')).toBe('approfondi')
  expect(detectLevel('Niveau léger : question simple.')).toBe('léger')
  expect(detectLevel('## Rapport Orkyn (niveau approfondi)')).toBe('approfondi')
  expect(detectLevel('rien')).toBe(null)
  expect(detectLevel('Niveau : léger, standard ou approfondi, choisi automatiquement')).toBe(null)
  expect(detectLevel('Niveau : léger, standard ou approfondi.\nNiveau : approfondi, sécurité')).toBe('approfondi')
  expect(detectLevel('niveau léger ou standard')).toBe(null)

  const base: Mission = { isActive: true, isRunning: true, prompt: '', startedAt: 0, level: 'léger', budget: null, isWarned80: false, isWarned100: false }
  // Sans limite : rien avant le double du repère, un seul rappel non bloquant ensuite
  expect(budgetNotice(119_000, base)).toBe(null)
  expect(budgetNotice(120_000, base)?.kind).toBe('repere')
  expect(budgetNotice(500_000, { ...base, isWarned80: true })).toBe(null)
  expect(budgetNotice(10_000_000, { ...base, level: null })).toBe(null)
  // Limite choisie avec /orkyn-budget : 80 % puis 100 %
  const lim: Mission = { ...base, budget: 100_000 }
  expect(budgetNotice(79_000, lim)).toBe(null)
  expect(budgetNotice(80_000, lim)?.kind).toBe('80')
  expect(budgetNotice(100_000, { ...lim, isWarned80: true })?.kind).toBe('100')
  expect(budgetNotice(150_000, { ...lim, isWarned80: true, isWarned100: true })).toBe(null)
  const items = parsePending(
    '### À valider par vous\n1. Pousser sur GitHub : livraison → `git push`\n2. Publier la version : store\nRépondez « ok 1 »',
  )
  expect(items.length).toBe(2)
  expect(items[0]?.label).toBe('Pousser sur GitHub : livraison → git push')
  expect(items[1]?.label).toBe('Publier la version : store')
  expect(parsePending('Pas de bloc').length).toBe(0)
  expect(fmt(950)).toBe('950')
  expect(fmt(12_400)).toBe('12 k')
  expect(fmt(1_250_000)).toBe('1.3 M')
})

test('panneau vide hors mission, sur chaque surface', async $ => {
  for (const surface of ['terminal', 'desktop', 'vscode', 'mobile'] as const) {
    const ui = await $.ui.mount({ ...PANE, surface })
    expect((await ui.find({ type: 'Text', text: /Aucune mission/ }))?.text).toBe(
      'Aucune mission Orkyn dans cette session.',
    )
    await ui.unmount()
  }
})

test('une mission /orkyn compte les tokens et détecte le niveau, sans limite par défaut', async ($, on) => {
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('clock.now', () => ({ value: 1_700_000_000_000 }))
  on('prompt.submit', (_, e) => ({ text: e.text }))
  const appended: string[] = []
  on('ui.toast', () => ({ value: undefined }))
  on('session.append', (_, e, next) => {
    const block = (e.message.content as readonly { text?: string }[])[0]
    appended.push(block?.text ?? '')
    return next(e)
  })
  let next = result('Niveau léger : question simple.', 10_000)
  on('turn.step', async function* () {
    return next
  })

  await $.prompt.submit({ text: '/orkyn explique guard.sh', wait: false, origin: { kind: 'composer' } })
  for await (const _ of $.turn.step(step('', 0))) void _

  let ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  expect((await ui.find({ type: 'Text', text: /explique guard/ }))?.text).toBe('explique guard.sh')
  expect(await ui.find({ type: 'Text', text: /niveau léger/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /10 k tokens · repère léger 60 k · sans limite/ })).toBeDefined()
  await ui.unmount()

  // 50 k : au delà de l'ancien seuil de 80 %, aucun rappel sans limite
  next = result('', 40_000)
  for await (const _ of $.turn.step(step('', 0))) void _
  expect(appended.length).toBe(0)

  // 130 k : plus du double du repère léger, un seul rappel non bloquant
  next = result('', 80_000)
  for await (const _ of $.turn.step(step('', 0))) void _
  next = result('', 80_000)
  for await (const _ of $.turn.step(step('', 0))) void _
  expect(appended.length).toBe(1)
  expect(appended[0]).toContain('plus du double')
  expect(appended[0]).toContain('Aucune limite')
})
