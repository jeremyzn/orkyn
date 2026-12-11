#!/usr/bin/env bash
# Orkyn : verrou « pas de fin de mission sans vérification » (hooks UserPromptSubmit, PostToolUse, Stop).
# Usage : mission.sh <start|edit|bash|stop>   (entrée JSON du hook sur stdin)
#  - start : un message qui commence par /orkyn, /orkyn:audit ou /orkyn:revue ouvre une mission pour cette session.
#  - edit  : une modification d'un fichier de code pendant la mission est comptée.
#  - bash  : une commande qui lance un test, un lint, un typecheck, une analyse ou un build est comptée (is_check).
#  - stop  : si du code a changé depuis la dernière vérification, bloque la fin UNE fois par modification,
#            avec la consigne de vérifier ou d'expliquer dans « Non vérifié ».
# Hors mission Orkyn : sortie immédiate, rien n'est bloqué. Zéro token tant qu'il ne bloque pas.
# Termine toujours avec le code 0 (un hook qui échoue ne doit jamais gêner la session).
set -u
type="${1:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
data="${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/orkyn-data}"
dir="$data/missions"

# Chemin rapide : aucune mission ouverte nulle part, rien à faire (sauf start).
if [ "$type" != start ]; then
  [ -d "$dir" ] || exit 0
  [ -n "$(ls -A "$dir" 2>/dev/null)" ] || exit 0
fi

input=$(cat)
. "$here/lib.sh"
sid=$(json_str "$input" session_id 2>/dev/null) || exit 0
case "$sid" in ''|*/*|*..*) exit 0 ;; esac
f="$dir/$sid"

load() { edits=0 checks=0 blocked=0; [ -f "$f" ] && . "$f" 2>/dev/null; }
# Écriture atomique : des hooks parallèles (sous-agents) ne laissent jamais un fichier à moitié écrit
save() { printf 'edits=%s\nchecks=%s\nblocked=%s\n' "$edits" "$checks" "$blocked" > "$f.$$" 2>/dev/null && mv -f "$f.$$" "$f" 2>/dev/null; }

# is_check <commande> : vrai si un des segments lance un test, un lint, un typecheck, une analyse ou un build
# (le premier mot est un lanceur). « ls tests/ » ou « cat build.gradle » ne comptent pas.
is_check() {
  local seg
  while IFS= read -r seg; do
    seg=$(printf '%s' "$seg" | sed -E 's/^[[:space:]]*(time[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*//')
    # Afficher la version ou l'aide ne vérifie rien (pytest --version, npm test --help)
    printf '%s' " $seg " | grep -qE '[[:space:]](--version|-V|--help|-h)[[:space:]]' && continue
    printf '%s' "$seg" | grep -qiE '^((npx|bunx|pnpm[[:space:]]+(exec|dlx)|yarn[[:space:]]+dlx|uv[[:space:]]+run|poetry[[:space:]]+run|python[0-9.]*[[:space:]]+-m)[[:space:]]+)?([^[:space:]]*/)?(pytest|vitest|jest|mocha|ava|tap|playwright|cypress|rspec|phpunit|tsc|vue-tsc|eslint|biome|oxlint|prettier[[:space:]].*--check|ruff|mypy|pyright|flake8|pylint|unittest|golangci-lint|shellcheck|semgrep|opengrep|betterleaks|gitleaks|osv-scanner|zizmor|actionlint|hadolint|ktlint|detekt|gradlew?|mvnw?|dotnet[[:space:]]+(test|build)|make[[:space:]]+(test|check|lint|build)|deno[[:space:]]+(test|check|lint)|cargo[[:space:]]+(test|check|clippy|build)|go[[:space:]]+(test|vet|build)|swift[[:space:]]+(test|build)|(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+[a-z:-]*(test|lint|check|typecheck|type-check|build|verify|e2e|ci)[a-z:-]*|bun[[:space:]]+test|claude[[:space:]]+plugin[[:space:]]+(validate|test)|(ba|z)?sh[[:space:]]+[^[:space:]]*(test|check|guards|lint|verify)[^[:space:]]*)([[:space:]]|$)' && return 0
  done < <(printf '%s\n' "$1" | tr ';&|\n' '\n\n\n\n')
  return 1
}

case "$type" in
  start)
    prompt=$(json_str "$input" prompt 2>/dev/null) || exit 0
    if printf '%s' "$prompt" | head -n1 | grep -qE '^[[:space:]]*/orkyn(:(orkyn|audit|revue))?([[:space:]]|$)'; then
      mkdir -p "$dir" 2>/dev/null || exit 0
      find "$dir" -type f -mtime +7 -delete 2>/dev/null
      edits=0 checks=0 blocked=0; save
    elif [ -f "$f" ] && ! printf '%s' "$prompt" | grep -qiE '^[[:space:]]*(ok|oui|non|vas-y|vas y|go|continue|d.accord)([[:space:][:punct:]]|$)'; then
      rm -f "$f"   # autre demande que /orkyn ou une réponse à « À valider » : la mission est finie
    fi ;;
  edit)
    [ -f "$f" ] || exit 0
    path=$(json_str "$input" tool_input file_path 2>/dev/null)
    [ -n "$path" ] || path=$(json_str "$input" tool_input notebook_path 2>/dev/null)
    case "$path" in
      *.md|*.mdx|*.txt|*.rst|*/.claude/*|*/agent-memory*|"$data"/*|'') exit 0 ;;
    esac
    load; edits=$((edits + 1)); save ;;
  bash)
    [ -f "$f" ] || exit 0
    cmd=$(json_str "$input" tool_input command 2>/dev/null) || exit 0
    if is_check "$cmd"; then
      load; checks=$edits; save
    fi ;;
  stop)
    [ -f "$f" ] || exit 0
    load
    if [ "$edits" -gt "$checks" ] && [ "$blocked" != "$edits" ]; then
      blocked=$edits; save
      printf '%s\n' '{"decision":"block","reason":"Orkyn : du code a été modifié depuis la dernière vérification. Avant de rendre le rapport, lance la vérification ciblée (voir « Commandes du projet » dans le contexte de la mission). Si aucune vérification n’est possible, dis le clairement dans « Non vérifié » avec la raison, puis termine."}'
    fi ;;
esac
exit 0
