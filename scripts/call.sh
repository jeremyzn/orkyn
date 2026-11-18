#!/usr/bin/env bash
# ORKYN : appel Telegram gratuit via CallMeBot (hooks UserPromptSubmit, Notification, Stop).
# Usage : call.sh <start|wait|stop>   (entrée JSON du hook sur stdin)
#  - start : note l'heure de la demande pour cette session.
#  - wait  : Claude Code attend une autorisation ou une réponse : appel.
#  - stop  : fin de la réponse : appel seulement si la demande a duré au moins ORKYN_CALL_MIN_SECONDS (180 par défaut).
# Le pseudo Telegram vient de l'option du plugin telegram_user (/plugin configure orkyn@orkyn), transmise par
# Claude Code dans CLAUDE_PLUGIN_OPTION_TELEGRAM_USER. Il n'est jamais écrit dans le dépôt.
# Option vide : sortie immédiate, rien n'est envoyé. Un appel au plus par minute.
# L'appel part en arrière-plan : la session n'attend jamais. Termine toujours avec le code 0.
set -u
type="${1:-}"
user="${CLAUDE_PLUGIN_OPTION_TELEGRAM_USER:-${CLAUDE_PLUGIN_OPTION_telegram_user:-}}"
user=$(printf '%s' "$user" | tr -d '[:space:]')
[ -n "$user" ] || exit 0
# Pseudo Telegram (@nom, 5 à 32 caractères) ou numéro international : rien d'autre ne part dans l'URL
case "$user" in @*) ;; +*) ;; *) printf '%s' "$user" | grep -qE '^[0-9]' || user="@$user" ;; esac
printf '%s' "$user" | grep -qE '^(@[A-Za-z0-9_]{5,32}|\+?[0-9]{8,15})$' || exit 0

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
data="${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/orkyn-data}"
dir="$data/calls"
mkdir -p "$dir" 2>/dev/null || exit 0

input=$(cat)
. "$here/lib.sh"
sid=$(json_str "$input" session_id 2>/dev/null) || exit 0
case "$sid" in ''|*/*|*..*) exit 0 ;; esac
now=$(date +%s)

call() {
  local last=0
  [ -f "$dir/last" ] && last=$(cat "$dir/last" 2>/dev/null)
  case "$last" in ''|*[!0-9]*) last=0 ;; esac
  [ $((now - last)) -ge 60 ] || return 0
  printf '%s\n' "$now" > "$dir/last"
  [ -n "${ORKYN_CALL_DRY_RUN:-}" ] && { printf 'APPEL %s %s\n' "$user" "$1"; return 0; }
  command -v curl >/dev/null 2>&1 || return 0
  nohup curl -sG -m 30 "https://api.callmebot.com/start.php" \
    --data-urlencode "user=$user" --data-urlencode "text=$1" \
    --data-urlencode "lang=fr-FR-Standard-A" --data-urlencode "rpt=2" >/dev/null 2>&1 &
}

case "$type" in
  start)
    find "$dir" -type f -name 'start-*' -mtime +2 -delete 2>/dev/null
    printf '%s\n' "$now" > "$dir/start-$sid" ;;
  wait)
    call "ORKYN. Claude Code attend ta réponse." ;;
  stop)
    [ -f "$dir/start-$sid" ] || exit 0
    # Le verrou de vérification (mission.sh) va bloquer cette fin : on attend la vraie fin, qui arrive avec
    # stop_hook_active à true, pour ne pas annoncer une tâche terminée trop tôt.
    if ! printf '%s' "$input" | grep -qE '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
      m="$data/missions/$sid"
      if [ -f "$m" ]; then
        edits=0 checks=0; . "$m" 2>/dev/null
        [ "${edits:-0}" -gt "${checks:-0}" ] 2>/dev/null && exit 0
      fi
    fi
    start=$(cat "$dir/start-$sid" 2>/dev/null); rm -f "$dir/start-$sid"
    case "$start" in ''|*[!0-9]*) exit 0 ;; esac
    [ $((now - start)) -ge "${ORKYN_CALL_MIN_SECONDS:-180}" ] && call "ORKYN. Ta tâche est terminée." ;;
esac
exit 0
