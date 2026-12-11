#!/usr/bin/env bash
# Orkyn : contexte injecté au lancement de /orkyn.
# Lecture seule. Doit toujours se terminer avec le code 0 (un échec annulerait l'invocation du skill).
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$root/scripts/lib.sh"
proj="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || echo "$PWD")}"
at_home=0; [ "$(cd "$proj" 2>/dev/null && pwd -P)" = "$(cd "$HOME" 2>/dev/null && pwd -P)" ] && at_home=1
echo "- Niveau : à choisir par toi pour cette mission (léger, standard ou approfondi, aucun mode à régler)"
echo "- Date du jour : $(date +%Y-%m-%d 2>/dev/null || echo inconnue), sert de mois courant pour la fraîcheur des sources web"

teams="${CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS:-}"
if [ "$teams" = "1" ]; then echo "- Agent Teams : ACTIVÉES (CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1)"
else echo "- Agent Teams : désactivées, utiliser les sous-agents"; fi

agents=""
files=("$root"/agents/orkyn-*.md)
[ "$at_home" = 1 ] || files+=("$proj"/.claude/agents/orkyn-*.md)
for f in "${files[@]}"; do
  [ -f "$f" ] || continue
  n=$(sed -n 's/^name:[[:space:]]*//p' "$f" | head -n1)
  mdl=$(sed -n 's/^model:[[:space:]]*//p' "$f" | head -n1)
  if ! [[ "$n" =~ ^[a-z0-9-]+$ ]]; then agents="$agents (nom invalide ignoré)"; continue; fi
  if [ -z "$mdl" ]; then mdl=inherit; elif ! [[ "$mdl" =~ ^[a-z0-9-]+$ ]]; then mdl="modèle invalide ignoré"; fi
  agents="$agents orkyn:$n($mdl)"
done
echo "- Agents (subagent_type) :${agents:- aucun agent orkyn-* trouvé}"

mem=""
dirs=("$HOME"/.claude/agent-memory/orkyn-*)
[ "$at_home" = 1 ] || dirs+=("$proj"/.claude/agent-memory/orkyn-* "$proj"/.claude/agent-memory-local/orkyn-*)
for d in "${dirs[@]}"; do
  [ -d "$d" ] || continue
  l=0; [ -f "$d/MEMORY.md" ] && l=$(wc -l < "$d/MEMORY.md" | tr -d ' ')
  case "$d" in "$HOME"/.claude/agent-memory/*) s=user;; */agent-memory-local/*) s=local;; *) s=project;; esac
  mem="$mem $(basename "$d")[$s:${l}l]"
done
echo "- Mémoire agents :${mem:- vide}"
if [ -d "$proj/.claude/agent-memory-local" ] && [ ! -f "$proj/.claude/agent-memory-local/.gitignore" ]; then
  echo "- ⚠ .claude/agent-memory-local/ n'a pas de .gitignore : crée-le avec le contenu « * » avant toute autre action (mémoire locale à ne pas commiter)"
fi

echo "- Projet : $proj"
if git -C "$proj" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  br=$(git -C "$proj" branch --show-current 2>/dev/null)
  ch=$(git -C "$proj" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  echo "- Git : branche ${br:-détachée}, $ch fichier(s) modifié(s)"
else
  echo "- Git : pas un dépôt git"
fi

stack=""
for m in package.json tsconfig.json next.config.js next.config.mjs next.config.ts pnpm-lock.yaml yarn.lock bun.lockb bun.lock \
         pyproject.toml requirements.txt uv.lock Cargo.toml go.mod Gemfile composer.json pom.xml build.gradle build.gradle.kts \
         Package.swift Dockerfile compose.yaml docker-compose.yml Makefile deno.json src-tauri/tauri.conf.json vite.config.ts; do
  [ -e "$proj/$m" ] && stack="$stack $m"
done
echo "- Marqueurs de stack :${stack:- aucun}"
[ "$at_home" = 1 ] || bash "$root/scripts/project-map.sh" "$proj" "${1:-}"

# Fichiers qui exécutent du code ou configurent des agents IA (surface d'attaque du dépôt, sans les lire)
cfg=""
for m in .claude/settings.json .claude/settings.local.json .mcp.json .claude/hooks .vscode/tasks.json .devcontainer .cursor .gemini .codex AGENTS.md .github/workflows .husky .envrc; do
  [ -e "$proj/$m" ] && cfg="$cfg $m"
done
echo "- Exécution automatique et config d'agents du dépôt :${cfg:- aucune}"

# Sandbox natif de Claude Code (isole Bash et PowerShell, pas Read ni Write) : présence de "sandbox": { "enabled": true }
sb=""
sbfiles=("$HOME/.claude/settings.json")
[ "$at_home" = 1 ] || sbfiles+=("$proj/.claude/settings.json" "$proj/.claude/settings.local.json")
for f in "${sbfiles[@]}"; do
  [ -f "$f" ] || continue
  if tr -d ' \t\r\n' < "$f" 2>/dev/null | grep -qE '"sandbox":\{([^{}]|\{[^{}]*\})*"enabled":true'; then
    case "$f" in "$HOME"/.claude/*) sb="$sb utilisateur" ;; *settings.local.json) sb="$sb local" ;; *) sb="$sb projet" ;; esac
  fi
done
if [ -n "$sb" ]; then echo "- Sandbox Claude Code : activé (réglages${sb})"
else echo "- Sandbox Claude Code : non détecté. Les commandes des agents ne sont pas isolées : le signaler une fois dans le rapport d'une mission de sécurité, avec le modèle de réglages du README"; fi

# Outils présents (aucune installation : un outil absent est signalé, pas installé)
tools=""
for t in node npm pnpm bun python3 uv go cargo java \
         betterleaks gitleaks trufflehog semgrep opengrep osv-scanner trivy grype syft govulncheck pip-audit cargo-audit \
         bandit gosec zizmor actionlint hadolint checkov; do
  command -v "$t" >/dev/null 2>&1 && tools="$tools $t"
done
echo "- Outils présents :${tools:- aucun}"
if is_windows; then os=Windows; elif [ "$(uname -s)" = Darwin ]; then os=macOS; else os=Linux; fi
echo "- Système : $os"

[ -f "$proj/CLAUDE.md" ] || [ -f "$proj/.claude/CLAUDE.md" ] && echo "- CLAUDE.md projet présent"
exit 0
