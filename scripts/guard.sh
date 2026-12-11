#!/usr/bin/env bash
# Orkyn : point d'entrée unique des hooks PreToolUse du plugin (hooks/hooks.json).
# Usage : guard.sh <write|read|bash>   (entrée JSON du hook sur stdin)
# Les hooks de plugin s'appliquent à toutes les sessions et à tous les sous-agents : le rôle de l'appelant
# vient du champ agent_type (« orkyn:orkyn-<rôle> » pour un agent du plugin, absent pour la session principale).
#  - chemin rapide : une entrée qui ne contient pas « orkyn:orkyn- » ne vient pas d'un agent Orkyn, sortie
#    immédiate sans lancer de lecteur JSON (session principale et agents tiers jamais gênés ni ralentis).
#  - architect, researcher, qa, reviewer, security : lecture seule (memory-guard.sh readonly, bash-guard.sh readonly).
#  - developer : memory-guard.sh write, bash-guard.sh write.
#  - tout agent Orkyn, sur Read et Grep : secret-guard.sh (aucun fichier de secrets lu).
#  - entrée illisible (aucun lecteur JSON, voir lib.sh) : refus (exit 2) pour les agents Orkyn lecture seule.
#    Pour developer, contrôle grossier du texte brut (bash-guard.sh raw, écriture : config, .claude/, CI ou
#    hooks git). Sinon exit 0.
# FILET DE SÉCURITÉ, PAS UNE GARANTIE : non garanti pour les coéquipiers d'Agent Team.
type="${1:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
input=$(cat)

case "$input" in *orkyn:orkyn-*) ;; *) exit 0 ;; esac

deny() { echo "Orkyn : $1" >&2; exit 2; }

. "$here/lib.sh"
agent="" ok=1
agent=$(json_str "$input" agent_type) || ok=0

if [ "$ok" = 0 ]; then
  if printf '%s' "$input" | grep -qE 'orkyn:orkyn-(architect|researcher|qa|reviewer|security)'; then
    deny "action refusée (entrée du hook illisible) pour un agent Orkyn en lecture seule."
  fi
  if printf '%s' "$input" | grep -qE 'orkyn:orkyn-developer'; then
    case "$type" in
      bash) printf '%s' "$input" | bash "$here/bash-guard.sh" raw; exit $? ;;
      write)
        rest=$(printf '%s' "$input" | sed -E 's#\\/#/#g; s#"transcript_path" *: *"[^"]*"##; s#\.claude/agent-memory(-local)?/(orkyn-)?orkyn-developer/##g')
        if printf '%s' "$rest" | grep -qE 'settings(\.local)?\.json|\.mcp\.json|\.claude\.json|\.claude[/\\]|\.github[/\\]workflows|\.git[/\\](hooks|config)'; then
          deny "écriture refusée (entrée du hook illisible) : configuration, .claude/, CI ou hooks git."
        fi ;;
    esac
  fi
  exit 0
fi

name="${agent#orkyn:}"
case "$name" in
  orkyn-architect|orkyn-researcher|orkyn-qa|orkyn-reviewer|orkyn-security) role=ro ;;
  orkyn-developer) role=rw ;;
  *) exit 0 ;;
esac

relay() { printf '%s' "$input" | bash "$here/$1" "${@:2}"; exit $?; }

case "$type" in
  read) relay secret-guard.sh ;;
  bash) if [ "$role" = ro ]; then relay bash-guard.sh readonly; else relay bash-guard.sh write; fi ;;
  write) if [ "$role" = ro ]; then relay memory-guard.sh readonly "$name"; else relay memory-guard.sh write "$name"; fi ;;
esac
exit 0
