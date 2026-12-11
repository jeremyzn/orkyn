#!/usr/bin/env bash
# Orkyn : lectures de fichiers (Read, Grep) des agents orkyn-*, appelé par guard.sh.
# Usage : secret-guard.sh   (entrée JSON du hook sur stdin)
# Bloque (exit 2) la lecture d'un fichier de secrets (voir is_secret_path dans lib.sh) : un agent n'a jamais
# besoin de la valeur d'un secret. Pour savoir quelles variables existent, il lit le modèle (.env.example)
# ou liste les noms avec une commande qui masque les valeurs.
# Grep : le motif de fichiers (glob) est contrôlé, et une recherche sur un dossier sans glob ni type est
# refusée si ce dossier contient un fichier de secrets que la recherche lirait (non ignoré par git).
# Entrée illisible : laisse passer (une lecture ne modifie rien, et les permissions Claude Code s'appliquent).
# FILET DE SÉCURITÉ, PAS UNE GARANTIE : Bash reste capable de lire un fichier (bash-guard.sh couvre les
# lecteurs courants). Non garanti pour les coéquipiers d'Agent Team.
input=$(cat)
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

refuse() {
  echo "Orkyn : lecture refusée sur $1 (fichier de secrets). Lis le modèle (.env.example) ou seulement les noms des variables, jamais les valeurs.${2:+ $2}" >&2
  exit 2
}

for k in file_path path notebook_path; do
  p=$(json_str "$input" tool_input "$k") || exit 0
  [ -n "$p" ] || continue
  is_secret_path "$p" && refuse "$p"
done

tool=$(json_str "$input" tool_name 2>/dev/null)
[ "$tool" = Grep ] || exit 0

# Motif de fichiers : chaque alternative de {a,b} est testée comme un nom de fichier
glob=$(json_str "$input" tool_input glob 2>/dev/null)
if [ -n "$glob" ]; then
  set -f
  globs="$glob"
  case "$glob" in
    *\{*\}*) pre="${glob%%\{*}" rest="${glob#*\{}" alts="${rest%%\}*}" post="${rest#*\}}"
      globs=""; for a in $(printf '%s' "$alts" | tr ',' ' '); do globs="$globs $pre$a$post"; done ;;
  esac
  for g in $globs; do
    g="${g##*/}"
    case "$g" in .env*|*.env|*.env.*) case "$g" in *.example|*.sample|*.template|*.dist) ;; *) refuse "$glob" ;; esac ;; esac
    is_secret_path "${g//\*/x}" && refuse "$glob"
  done
  exit 0
fi
ftype=$(json_str "$input" tool_input type 2>/dev/null)
[ -n "$ftype" ] && exit 0

# Recherche sur un dossier sans filtre : refusée si elle peut lire un fichier de secrets
dir=$(json_str "$input" tool_input path 2>/dev/null)
[ -n "$dir" ] || dir=$(json_str "$input" cwd 2>/dev/null)
[ -n "$dir" ] || dir="$PWD"
dir=$(to_unix_path "$dir")
[ -d "$dir" ] || exit 0
if git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  # Fichiers suivis ou non ignorés : ceux que Grep (ripgrep, qui respecte .gitignore) parcourt
  list=$(git -C "$dir" ls-files -co --exclude-standard -- '*.env' '*.env.*' '*.pem' '*.key' '*.p12' '*.pfx' '*.jks' \
    '*.keystore' '*id_rsa*' '*id_ed25519*' '*.npmrc' '*.netrc' '*credentials*' '*secrets.*' '*.tfstate' '*.tfvars' \
    '*key.properties' '*.dev.vars' '*.envrc' 2>/dev/null | head -n 500)
else
  list=$(find "$dir" -maxdepth 4 \( -name node_modules -o -name .git \) -prune -o -type f \( -name '.env*' -o -name '*.env' \
    -o -name '*.pem' -o -name '*.key' -o -name '*.p12' -o -name '*.jks' -o -name '*.keystore' -o -name 'id_rsa*' \
    -o -name 'credentials*' -o -name '*.tfvars' -o -name '.npmrc' -o -name 'key.properties' \) -print 2>/dev/null | head -n 500)
fi
while IFS= read -r f; do
  [ -n "$f" ] && is_secret_path "$f" && refuse "$f" "Cette recherche le parcourrait : ajoute un glob (par exemple *.ts) ou un type, ou cible un dossier sans secrets."
done <<< "$list"
exit 0
