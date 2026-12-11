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

# resolve_link <chemin> : suit un lien symbolique (dix niveaux au plus), sans readlink -f (absent de macOS ancien)
resolve_link() {
  local p="$1" t n=0
  while [ -L "$p" ] && [ $n -lt 10 ]; do
    t=$(readlink "$p") || break
    case "$t" in /*) p="$t" ;; *) p="$(dirname "$p")/$t" ;; esac
    n=$((n+1))
  done
  printf '%s' "$p"
}

for k in file_path path notebook_path; do
  p=$(json_str "$input" tool_input "$k") || exit 0
  [ -n "$p" ] || continue
  is_secret_path "$p" && refuse "$p"
  u=$(to_unix_path "$p")
  [ -L "$u" ] && is_secret_path "$(resolve_link "$u")" && refuse "$p" "C'est un lien vers un fichier de secrets."
done

tool=$(json_str "$input" tool_name 2>/dev/null)
[ "$tool" = Grep ] || exit 0

# Noms de fichiers de secrets usuels : un motif qui en attrape un oblige à vérifier le dossier
SECRET_NAMES=".env .env.local .env.production .env.development id_rsa id_ed25519 .npmrc .netrc credentials credentials.json secrets.json x.pem x.key x.p12 x.jks x.keystore key.properties .dev.vars .envrc x.tfvars x.tfstate"

# Motif de fichiers : chaque alternative de {a,b} est comparée aux noms de secrets usuels
glob=$(json_str "$input" tool_input glob 2>/dev/null)
globs=""
if [ -n "$glob" ]; then
  set -f
  globs="$glob"
  case "$glob" in
    *\{*\}*) pre="${glob%%\{*}" rest="${glob#*\{}" alts="${rest%%\}*}" post="${rest#*\}}"
      globs=""; for a in $(printf '%s' "$alts" | tr ',' ' '); do globs="$globs $pre$a$post"; done ;;
  esac
  hit=0
  for g in $globs; do
    g="${g##*/}"
    is_secret_path "${g//\*/x}" && refuse "$glob"
    for nm in $SECRET_NAMES; do [[ "$nm" == $g ]] && hit=1; done
  done
  set +f
  # Motif sans rapport avec un secret (*.ts, src/**/*.py) : rien à vérifier
  [ "$hit" = 1 ] || exit 0
else
  ftype=$(json_str "$input" tool_input type 2>/dev/null)
  [ -n "$ftype" ] && exit 0
fi

# Recherche sans filtre, ou avec un motif qui peut attraper un secret : refusée si elle lirait un fichier de secrets
dir=$(json_str "$input" tool_input path 2>/dev/null)
[ -n "$dir" ] || dir=$(json_str "$input" cwd 2>/dev/null)
[ -n "$dir" ] || dir="$PWD"
dir=$(to_unix_path "$dir")
[ -f "$dir" ] && { is_secret_path "$(resolve_link "$dir")" && refuse "$dir"; exit 0; }
[ -d "$dir" ] || exit 0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  if [ -n "$globs" ]; then
    m=0; set -f; for g in $globs; do [[ "${f##*/}" == ${g##*/} ]] && m=1; done; set +f
    [ "$m" = 1 ] || continue
  fi
  refuse "$f" "Cette recherche le parcourrait : ajoute un glob (par exemple *.ts) ou un type, ou cible un dossier sans secrets."
done < <(dir_secrets "$dir" git)
exit 0
