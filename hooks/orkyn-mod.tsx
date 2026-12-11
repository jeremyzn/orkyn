// Orkyn : tableau de bord et budget de tokens par mission (mod Claude Code).
// Ne coûte aucun token au modèle, sauf de rares rappels.
// Par défaut, aucune limite : le panneau compte les tokens, et un seul rappel non bloquant part quand une mission
// dépasse le double de la taille habituelle de son niveau. Les vraies limites sont celles de l'abonnement (/usage).
// Une limite stricte (rappel à 80 %, arrêt et refus de nouveaux agents à 100 %) se choisit avec /orkyn-budget.
import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'

import type { AgentUsage, Mission, Niveau, Pending, Usage } from '../types'

const PANE = 'orkyn'
const TITLE = 'Orkyn'

// Taille habituelle d'une mission en tokens nouveaux (entrée hors cache, écriture de cache, sortie) par niveau.
// Simple repère, jamais une limite. Les lectures de cache sont affichées à part : elles coûtent environ dix fois moins.
export const REPERES: Record<Niveau, number> = {
  léger: 60_000,
  standard: 300_000,
  approfondi: 1_000_000,
}

const IDLE: Mission = {
  isActive: false,
  isRunning: false,
  prompt: '',
  startedAt: 0,
  level: null,
  budget: null,
  isWarned80: false,
  isWarned100: false,
}
const EMPTY: Usage = { mainFresh: 0, mainCached: 0, agents: {} }

const mission = atom({ plugin: 'orkyn', key: 'mission' } as const, IDLE, {
  shape: 'mission-2',
})
const usage = atom({ plugin: 'orkyn', key: 'usage' } as const, EMPTY, {
  shape: 'usage-1',
})
const pending = atom({ plugin: 'orkyn', key: 'pending' } as const, [] as Pending[], {
  shape: 'pending-1',
})
// Limite stricte choisie avec /orkyn-budget (clé neuve en 2.1.0 : l'ancien budget automatique n'est pas repris)
const customBudget = atom({ plugin: 'orkyn', key: 'limit' } as const, null as number | null)

// /orkyn, /orkyn:orkyn, et les workflows à fond /orkyn:audit et /orkyn:revue
const ORKYN_PROMPT = /^\s*\/orkyn(?::(orkyn|audit|revue))?(?=\s|$)/

export const isOrkynPrompt = (text: string): boolean => ORKYN_PROMPT.test(text)

// Workflow à fond : niveau approfondi d'office, sans attendre l'annonce du coordinateur
export const isDeepWorkflow = (text: string): boolean => {
  const m = ORKYN_PROMPT.exec(text)
  return !!m && (m[1] === 'audit' || m[1] === 'revue')
}

// « Niveau : approfondi », « niveau **standard** », « (niveau léger) »
// Une énumération (« Niveau : léger, standard ou approfondi », texte de l'aide) n'est pas une annonce.
const LEVEL = /niveau[\s:*_]*(léger|standard|approfondi)(?![\s*_]*(?:,|\/|ou\s)[\s*_]*(?:léger|standard|approfondi))/i
export const detectLevel = (text: string): Niveau | null => {
  const m = LEVEL.exec(text)
  return m && m[1] ? (m[1].toLowerCase() as Niveau) : null
}

export const parsePending = (text: string): Pending[] => {
  const at = text.search(/À valider par vous/i)
  if (at < 0) return []
  const items: Pending[] = []
  for (const line of text.slice(at).split('\n')) {
    // Ligne entière, commande comprise : le bouton « ok N » approuve exactement ce qui est affiché.
    const m = /^\s*(\d+)\.\s+(.+?)\s*$/.exec(line)
    if (m && m[1] && m[2]) {
      const label = m[2].replace(/[*`]/g, '')
      items.push({ number: m[1], label: label.length > 160 ? `${label.slice(0, 159)}…` : label })
    }
  }
  return items.slice(0, 9)
}

export const totalFresh = (u: Usage): number =>
  u.mainFresh + Object.values(u.agents).reduce((s, a) => s + a.fresh, 0)

export const fmt = (n: number): string =>
  n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)} M` : n >= 1000 ? `${Math.round(n / 1000)} k` : `${n}`

export type Notice = { kind: 'repere' | '80' | '100'; text: string }

// Rappel à envoyer après une étape, ou null. Sans limite : un seul rappel, au double du repère du niveau.
export const budgetNotice = (used: number, ms: Mission): Notice | null => {
  if (ms.budget === null) {
    if (!ms.level || ms.isWarned80) return null
    const repere = REPERES[ms.level]
    if (used < repere * 2) return null
    return {
      kind: 'repere',
      text: `[Orkyn] La mission a consommé ${fmt(used)} tokens, plus du double d'une mission ${ms.level} habituelle (${fmt(repere)}). Aucune limite n'est active : continue, mais vérifie que chaque nouvel agent est vraiment utile.`,
    }
  }
  if (used >= ms.budget && !ms.isWarned100) {
    return {
      kind: '100',
      text: `[Budget Orkyn] Limite choisie par l'utilisateur atteinte : ${fmt(used)} tokens sur ${fmt(ms.budget)}. Conclus maintenant : termine la modification en cours, lance la vérification ciblée et rends le rapport. Plus aucun nouvel agent (refusé). Mets ce qui reste dans « Actions restantes ».`,
    }
  }
  if (used >= ms.budget * 0.8 && !ms.isWarned80) {
    return {
      kind: '80',
      text: `[Budget Orkyn] 80 % de la limite choisie par l'utilisateur : ${fmt(used)} tokens sur ${fmt(ms.budget)}. Finis la tâche en cours sans ouvrir de nouveau chantier, et prépare le rapport.`,
    }
  }
  return null
}

const bar = (ratio: number, width: number): string => {
  const full = Math.max(0, Math.min(width, Math.round(ratio * width)))
  return '█'.repeat(full) + '░'.repeat(width - full)
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'orkyn-panneau',
      description: 'Orkyn : ouvre le tableau de bord (mission, tokens, budget)',
    })
    await $.command.register({
      name: 'orkyn-budget',
      description: 'Orkyn : limite stricte de tokens par mission (200k, 1m), ou off pour aucune limite',
    })
    return next(e)
  })

  on('command.run', { command: 'orkyn-panneau' }, async $ => {
    await $.ui.open({ id: PANE, title: TITLE })
    return { text: 'Tableau de bord Orkyn ouvert.' }
  })

  on('command.run', { command: 'orkyn-budget' }, async ($, e) => {
    const arg = (e.args ?? '').trim().toLowerCase().replace(/[\s_.]/g, '')
    if (arg === '' || arg === 'auto' || arg === 'off' || arg === 'aucun' || arg === 'non') {
      await update($, customBudget, () => null)
      await update($, mission, ms => ({ ...ms, budget: null, isWarned80: false, isWarned100: false }))
      return { text: 'Orkyn : aucune limite de tokens. Le panneau continue de compter, vos limites Claude restent visibles avec /usage.' }
    }
    const m = /^(\d+)(k|m)?$/.exec(arg)
    if (!m) return { text: 'Usage : /orkyn-budget 200k, /orkyn-budget 1m ou /orkyn-budget off' }
    const n = Number(m[1]) * (m[2] === 'm' ? 1_000_000 : m[2] === 'k' ? 1000 : 1)
    await update($, customBudget, () => n)
    // Une nouvelle limite rouvre la mission en cours : les rappels repartent de zéro.
    await update($, mission, ms => ({ ...ms, budget: n, isWarned80: false, isWarned100: false }))
    return { text: `Orkyn : limite stricte de ${fmt(n)} tokens par mission.` }
  })

  // Nouvelle mission : chaque /orkyn remet les compteurs à zéro et ouvre le panneau.
  on('prompt.submit', async ($, e, next) => {
    if (isOrkynPrompt(e.text)) {
      const custom = await read($, customBudget)
      const startedAt = await $.clock.now()
      const deep = isDeepWorkflow(e.text)
      await update($, mission, () => ({
        ...IDLE,
        isActive: true,
        isRunning: true,
        prompt: e.text.replace(ORKYN_PROMPT, '').trim().slice(0, 80) || e.text.trim().slice(0, 80),
        startedAt,
        level: deep ? ('approfondi' as const) : null,
        budget: custom,
      }))
      await update($, usage, () => EMPTY)
      await update($, pending, () => [])
      void $.ui.open({ id: PANE, title: TITLE })
    }
    return next(e)
  })

  on('agent.spawn', async ($, e, next) => {
    const ms = await read($, mission)
    if (ms.isActive && ms.budget !== null && ms.isWarned100) {
      return {
        deny: `Limite Orkyn atteinte (${fmt(ms.budget)} tokens) : aucun nouvel agent. Conclus avec ce que tu as, ou l'utilisateur relève ou retire la limite avec /orkyn-budget.`,
      }
    }
    const r = await next(e)
    if (ms.isActive && r.agentId) {
      const id = r.agentId
      const type = (e.subagentType ?? 'agent').replace(/^orkyn:orkyn-/, '')
      await update($, usage, u => {
        const prev: AgentUsage | undefined = u.agents[id]
        return { ...u, agents: { ...u.agents, [id]: { type, fresh: prev?.fresh ?? 0, cached: prev?.cached ?? 0, isDone: false } } }
      })
    }
    return r
  })

  on('turn.step', async function* ($, e, next) {
    const r = yield* next(e)
    const ms = await read($, mission)
    if (!ms.isActive || !r || !r.usage) return r
    const fresh = r.usage.input_tokens + r.usage.cache_creation_input_tokens + r.usage.output_tokens
    const cached = r.usage.cache_read_input_tokens
    const agentId = e.agentId
    const u = await update($, usage, cur => {
      if (!agentId) return { ...cur, mainFresh: cur.mainFresh + fresh, mainCached: cur.mainCached + cached }
      const a: AgentUsage = cur.agents[agentId] ?? { type: 'agent', fresh: 0, cached: 0, isDone: false }
      return { ...cur, agents: { ...cur.agents, [agentId]: { ...a, fresh: a.fresh + fresh, cached: a.cached + cached } } }
    })

    if (!agentId && ms.level === null && r.answer) {
      const level = detectLevel(r.answer)
      if (level) await update($, mission, cur => ({ ...cur, level }))
    }

    const now = await read($, mission)
    const notice = budgetNotice(totalFresh(u), now)
    if (notice) {
      await update($, mission, cur => ({ ...cur, isWarned80: true, isWarned100: cur.isWarned100 || notice.kind === '100' }))
      $.ui.toast(notice.kind === 'repere' ? `Orkyn : mission plus longue que d'habitude (${fmt(totalFresh(u))} tokens)` : `Orkyn : ${notice.kind} % de la limite (${fmt(totalFresh(u))} tokens)`)
      await $.session
        .append({ message: { type: 'user', content: [{ type: 'text', text: notice.text }] } })
        .catch(() => undefined)
    }
    return r
  })

  on('turn.complete', async ($, e, next) => {
    const r = await next(e)
    const ms = await read($, mission)
    if (!ms.isActive) return r
    if (e.agentId) {
      const id = e.agentId
      await update($, usage, u => (u.agents[id] ? { ...u, agents: { ...u.agents, [id]: { ...u.agents[id], isDone: true } } } : u))
    } else {
      await update($, mission, cur => ({ ...cur, isRunning: false }))
      await update($, pending, () => parsePending(e.answer ?? ''))
    }
    return r
  })

  on('turn.start', async ($, e, next) => {
    if (!e.agentId) {
      const ms = await read($, mission)
      if (ms.isActive && !ms.isRunning) await update($, mission, cur => ({ ...cur, isRunning: true }))
    }
    return next(e)
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text, Button } = $.ui.resolve(e)
    const ms = await read($, mission)
    const u = await read($, usage)
    const todo = await read($, pending)
    const width = Math.max(10, Math.min(30, (e.props.bodyColumns ?? 40) - 12))

    if (!ms.isActive) {
      return (
        <Box flexDirection="column">
          <Text dimColor>Aucune mission Orkyn dans cette session.</Text>
          <Text dimColor>Lancez /orkyn suivi de votre demande.</Text>
        </Box>
      )
    }

    const used = totalFresh(u)
    // Avec une limite : jauge de la limite. Sans limite : jauge du repère du niveau, jamais rouge.
    const ref = ms.budget ?? (ms.level ? REPERES[ms.level] : null)
    const ratio = ref && ref > 0 ? used / ref : 0
    const color = ms.budget === null ? (ratio >= 1 ? 'yellow' : 'green') : ratio >= 1 ? 'red' : ratio >= 0.8 ? 'yellow' : 'green'
    const agents = Object.values(u.agents)
    const cached = u.mainCached + agents.reduce((s, a) => s + a.cached, 0)

    return (
      <Box flexDirection="column">
        <Text bold>{ms.prompt || 'Mission Orkyn'}</Text>
        <Text dimColor>
          {ms.isRunning ? 'en cours' : 'terminée'} · niveau {ms.level ?? 'en attente'}
        </Text>
        <Text> </Text>
        <Text>{ms.budget === null ? 'Tokens' : 'Limite'}</Text>
        {ref !== null && (
          <Text color={color}>
            {bar(ratio, width)} {Math.round(ratio * 100)} %
          </Text>
        )}
        <Text dimColor>
          {ms.budget === null
            ? `${fmt(used)} tokens${ms.level ? ` · repère ${ms.level} ${fmt(REPERES[ms.level])}` : ''} · sans limite`
            : `${fmt(used)} sur ${fmt(ms.budget)} tokens`}{' '}
          · cache relu {fmt(cached)}
        </Text>
        <Text> </Text>
        <Text>Coordinateur : {fmt(u.mainFresh)}</Text>
        {agents.length === 0 && <Text dimColor>Aucun agent lancé</Text>}
        {agents.map(a => (
          <Text dimColor={a.isDone}>
            {a.isDone ? '✓' : '…'} {a.type} : {fmt(a.fresh)}
          </Text>
        ))}
        {todo.length > 0 && (
          <Box flexDirection="column">
            <Text> </Text>
            <Text bold>À valider par vous</Text>
            {todo.map(p => (
              <Box>
                <Button
                  key={`ok-${p.number}`}
                  label={`ok ${p.number}`}
                  onPress={() => {
                    void $.prompt.submit({ text: `ok ${p.number}`, asUser: true })
                    void update($, pending, list => list.filter(x => x.number !== p.number))
                  }}
                />
                <Text> {p.label}</Text>
              </Box>
            ))}
            <Box>
              <Button
                key="ok-tout"
                variant="primary"
                label="ok tout"
                onPress={() => {
                  void $.prompt.submit({ text: 'ok tout', asUser: true })
                  void update($, pending, () => [])
                }}
              />
              <Button
                key="non"
                label="non"
                onPress={() => {
                  void $.prompt.submit({ text: 'non', asUser: true })
                  void update($, pending, () => [])
                }}
              />
            </Box>
          </Box>
        )}
      </Box>
    )
  })
}
