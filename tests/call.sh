#!/usr/bin/env bash
# Banc de tests de l'appel Telegram (scripts/call.sh). Aucun appel réel : ORKYN_CALL_DRY_RUN affiche l'appel.
# Usage : bash tests/call.sh [racine du plugin]. Code retour : 0 si tout passe, 1 sinon.
R="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"; C="$R/scripts/call.sh"
pass=0 fail=0
export CLAUDE_PLUGIN_DATA ORKYN_CALL_DRY_RUN=1 ORKYN_CALL_MIN_SECONDS=0
ok() { if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "  ÉCHEC $3 : attendu « $2 », obtenu « $1 »"; fi; }
fresh() { CLAUDE_PLUGIN_DATA=$(mktemp -d); }
run() { printf '%s' "$3" | CLAUDE_PLUGIN_OPTION_TELEGRAM_USER="$1" bash "$C" "$2"; }
calls() { run "$1" "$2" "$3" | grep -c '^APPEL'; }
s() { printf '{"session_id":"%s"%s}' "$1" "${2:-}"; }

fresh
ok "$(calls '' wait "$(s a)")" 0 "option vide : aucun appel"
ok "$(calls '@moi_test' wait "$(s a)")" 1 "attente de réponse : appel"
ok "$(calls '@moi_test' wait "$(s a)")" 0 "un appel au plus par minute"

fresh
ok "$(run 'moi_test' wait "$(s a)" | grep -c 'APPEL @moi_test ')" 1 "pseudo sans @ : @ ajouté"
fresh
ok "$(calls '+33612345678' wait "$(s a)")" 1 "numéro international accepté"
fresh
ok "$(calls '@x&text=pirate' wait "$(s a)")" 0 "pseudo invalide : aucun appel"
ok "$(calls '@ab' wait "$(s a)")" 0 "pseudo trop court : aucun appel"

fresh
ok "$(calls '@moi_test' stop "$(s b)")" 0 "fin sans demande notée : aucun appel"
run '@moi_test' start "$(s b)"
ok "$(calls '@moi_test' stop "$(s b)")" 1 "fin de demande : appel"
fresh; run '@moi_test' start "$(s c)"
ok "$(printf '%s' "$(s c)" | CLAUDE_PLUGIN_OPTION_TELEGRAM_USER=@moi_test ORKYN_CALL_MIN_SECONDS=999 bash "$C" stop | grep -c APPEL)" 0 "demande courte : aucun appel"

fresh; run '@moi_test' start "$(s d)"
mkdir -p "$CLAUDE_PLUGIN_DATA/missions"; printf 'edits=2\nchecks=0\nblocked=0\n' > "$CLAUDE_PLUGIN_DATA/missions/d"
ok "$(calls '@moi_test' stop "$(s d ',"stop_hook_active":false')")" 0 "verrou de vérification en cours : appel différé"
ok "$(calls '@moi_test' stop "$(s d ',"stop_hook_active":true')")" 1 "vraie fin après le verrou : appel"

fresh
ok "$(run '@moi_test' start "$(s '../x')"; ls "$CLAUDE_PLUGIN_DATA/calls" 2>/dev/null | grep -c x)" 0 "identifiant de session dangereux ignoré"

echo "Appel Telegram : $pass réussis, $fail échoués"
[ "$fail" -eq 0 ]
