#!/usr/bin/env bash
# Orkyn : commandes Bash des agents orkyn-*, appelé par guard.sh.
# Usage : bash-guard.sh <readonly|write|raw>   (entrée JSON du hook sur stdin)
# Mode raw (appelé par guard.sh quand aucun lecteur JSON ne comprend l'entrée) : règles du mode write
# appliquées au texte brut grossièrement déséchappé. Faux positifs acceptés.
# Bloque (exit 2) les commandes dont l'effet est externe ou destructif : push, reset --hard, clean -f,
# restauration de l'arbre de travail, publication, déploiement, rm -rf hors /tmp ou /var/tmp, sudo, curl|sh,
# envoi de données vers un hôte distant, écriture dans un point de persistance (hooks, CI, config d'agents),
# texte Unicode invisible, chaîne de plus de 50 sous-commandes.
# `git stash` n'est bloqué qu'en readonly.
# FILET DE SÉCURITÉ, PAS UNE GARANTIE : l'analyse est textuelle, l'obscurcissement la contourne
# (variables, eval, base64, guillemets dans le nom de commande, script externe...). Si l'entrée est
# illisible, la commande passe (sauf mode raw). Non garanti pour les coéquipiers d'Agent Team.
mode="${1:-readonly}"

input=$(cat)
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
if [ "$mode" = raw ]; then
  mode=write
  cmd=$(printf '%s' "$input" | sed 's/\\n/ /g; s/\\\\/\\/g' | tr '"{}' '   ')
else
  cmd=$(json_str "$input" tool_input command) || exit 0
fi
[ -n "$cmd" ] || exit 0

# Texte cité qui n'est jamais exécuté, retiré pour éviter les faux positifs :
#  - message de commit (-m '…', ou -m "…" sans $ ni backtick, que le shell exécuterait) ;
#  - corps de heredoc lu par une commande autre qu'un shell ou un interpréteur, sans redirection vers un
#    fichier (qui pourrait être exécuté ensuite), et sans substitution si le délimiteur n'est pas quoté.
cmd=$(printf '%s\n' "$cmd" | sed -E "s/(^|[[:space:]])(-m|--message)([[:space:]]+|=)\"[^\"\$\`]*\"/\1\2 MSG/g; s/(^|[[:space:]])(-m|--message)([[:space:]]+|=)'[^']*'/\1\2 MSG/g" \
  | awk '
    function flush() { printf "%s", buf; buf = "" }
    skip {
      if ($0 ~ ("^[[:space:]]*" tag "[[:space:]]*$")) {
        if (!quoted && buf ~ /\$\(|`|\$\{/) flush(); else buf = ""
        skip = 0; print; next
      }
      buf = buf $0 "\n"; next
    }
    {
      print
      if (match($0, /<<-?[[:space:]]*["'"'"']?[A-Za-z_][A-Za-z0-9_]*/)) {
        t = substr($0, RSTART, RLENGTH); quoted = (t ~ /["'"'"']/); sub(/^<<-?[[:space:]]*["'"'"']?/, "", t)
        if ($0 !~ /(^|[^A-Za-z0-9_.-])((ba|z|da|k)?sh|eval|python[0-9.]*|node|bun|deno|ruby|perl|php|xargs|source)([[:space:]]|$)/ && $0 !~ /[^0-9&]>/) { tag = t; skip = 1; buf = "" }
      }
    }
    END { if (skip) flush() }')

deny() {
  echo "Orkyn : commande bloquée ($1). Action réservée au coordinateur après accord explicite de l'utilisateur." >&2
  exit 2
}

# Texte invisible ou bidirectionnel : commande différente de ce qu'elle paraît
has_invisible "$cmd" && deny "caractères Unicode invisibles dans la commande"
# Chaîne très longue : au delà de 50 sous-commandes, les règles deny de Claude Code ne sont plus toutes appliquées
nseg=$(printf '%s\n' "$cmd" | tr ';&|\n(`' '\n\n\n\n\n\n' | grep -c '[^[:space:]]')
[ "$nseg" -gt 50 ] && deny "plus de 50 sous-commandes enchaînées, découpe la commande"

# curl|wget envoyé vers un shell (sur la commande brute, avant découpage)
if [[ "$cmd" =~ (curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh([[:space:]]|$) ]] \
   || [[ "$cmd" =~ (^|[[:space:]])(ba|z|da)?sh[[:space:]]+(-[a-z]+[[:space:]]+)*\<\([[:space:]]*(curl|wget) ]]; then
  deny "curl/wget exécuté dans un shell"
fi

# Tout contenu envoyé à un shell (script distant, base64 décodé, texte calculé)
if [[ "$cmd" =~ \|[[:space:]]*(sudo[[:space:]]+)?(env[[:space:]]+)?([^[:space:]|]*/)?(ba|z|da|k)?sh([[:space:]]|$) ]]; then
  deny "contenu envoyé à un shell"
fi
# Commande obscurcie : eval ou sh -c sur un texte calculé ou décodé
if [[ "$cmd" =~ (^|[^a-zA-Z0-9_-])(eval|(ba|z|da|k)?sh[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*c)([[:space:]]|$) ]] \
   && [[ "$cmd" =~ (\$\(|\`|base64|xxd|openssl[[:space:]]+(enc|base64)|\\x[0-9a-fA-F]|\$\{?[A-Za-z_]) ]]; then
  deny "eval ou sh -c sur une commande calculée"
fi

# Séparateurs remplacés par des espaces, guillemets et antislashs retirés (git "push", git pu\sh),
# chemins des binaires réduits à leur nom (/usr/bin/git → git), bornes espace pour les motifs
n=" $(printf '%s' "$cmd" | sed -E "s/(git[[:space:]]+(-[^[:space:]]+[[:space:]]+)*)(-C|-c|--git-dir|--work-tree|--namespace)([[:space:]]+|=)\"[^\"]*\"/\1\3 X/g; s/(git[[:space:]]+(-[^[:space:]]+[[:space:]]+)*)(-C|-c|--git-dir|--work-tree|--namespace)([[:space:]]+|=)'[^']*'/\1\3 X/g" | tr '\n;&|()`' '       ' | tr -d "\"'\\\\") "
n_full="$n"
n=$(printf '%s' "$n" | sed -E 's#([[:space:]])[^[:space:]]*/([A-Za-z0-9._+-]+)#\1\2#g')
S='[[:space:]]'
G="${S}git${S}+(-[^[:space:]]+${S}+([^-[:space:]][^[:space:]]*${S}+)?)*"

has() { [[ "$n" =~ $1 ]]; }

has "${G}\\\$" && deny "sous-commande git calculée par une variable"
re_xargs='xargs([[:space:]][^|;&]*)?[[:space:]/]git([[:space:]]+-[^[:space:]]+)*[[:space:]]*($|[|;&)])'
[[ "$cmd" =~ $re_xargs ]] && deny "sous-commande git fournie par xargs"
has "${G}push${S}" && deny "git push"
has "${G}reset${S}+(.*${S})?--hard${S}" && deny "git reset --hard"
has "${G}clean${S}+(.*${S})?(-[a-zA-Z]*f[a-zA-Z]*|--force)${S}" && deny "git clean -f"
has "${G}checkout${S}+(.*${S})?(-f|--force|--${S}+[^[:space:]]+|\\.)${S}" && deny "git checkout forcé ou sur des fichiers (perte de travail)"
if has "${G}restore${S}" && ! { has "${G}restore${S}+(.*${S})?(--staged|-S)${S}" && ! has "${G}restore${S}+(.*${S})?(--worktree|-[a-zA-Z]*W[a-zA-Z]*)${S}"; }; then
  deny "git restore de l'arbre de travail (perte de travail)"
fi
has "${G}branch${S}+(.*${S})?(-[a-zA-Z]*D[a-zA-Z]*|--delete${S}+(.*${S})?(-f|--force)|(-f|--force)${S}+(.*${S})?(-d|--delete))${S}" && deny "git branch -D (perte de commits)"
has "${G}stash${S}+(drop|clear)${S}" && deny "git stash drop/clear (perte de travail)"
if [ "$mode" = "readonly" ] && has "${G}stash(${S}|\$)" && ! has "${G}stash${S}+(list|show)${S}"; then
  deny "git stash en lecture seule"
fi
# Interpréteur qui lance une commande système interdite (python -c, node -e...)
if has "${S}(python[0-9.]*|node|bun|deno|ruby|perl|php)${S}+(.*${S})?(-c|-e|-E|--eval|-p|-r)${S}" \
   && has "(subprocess|child_process|os\\.system|popen|spawn|exec|system${S}*\\(|%x|\\\`)" \
   && [[ "$n" =~ (git[^a-z]+push|publish|deploy|rm[^a-z]+-[a-z]*r|reset[^a-z]+--hard|--prod) ]]; then
  deny "commande interdite lancée depuis un interpréteur"
fi
has "${G}config${S}+(.*${S})?(--global|--system)${S}" && ! has "${G}config${S}+(.*${S})?(--get|--get-all|--list|-l)${S}" && deny "git config global"
nl=$(printf '%s' "$n_full" | tr '[:upper:]' '[:lower:]')
nl="${nl//core.pager=cat /}"; nl="${nl//core.pager=less /}"; nl="${nl//core.pager=more /}"   # pagers usuels permis
re_gitcfg='(core\.(hookspath|sshcommand|fsmonitor|pager|editor|gitproxy|askpass)|alias\.|credential\.|include\.path|includeif\.|filter\.|diff\.[^[:space:]]+\.textconv|url\.|protocol\.[^[:space:]]*allow)'
[[ "$nl" =~ ${G}config${S}+(.*${S})?$re_gitcfg ]] && deny "git config qui exécute du code ou détourne le dépôt"
[[ "$nl" =~ ${S}git${S}+(.*${S})?-c${S}*$re_gitcfg ]] && deny "git -c qui exécute du code"
has "${S}(npm|pnpm|yarn)${S}+(config${S}+(set|delete|edit)|set${S})" && deny "réglage global du gestionnaire de paquets"
has "${S}gh${S}+pr${S}+(create|merge)${S}" && deny "gh pr create/merge"
has "${S}gh${S}+release${S}" && deny "gh release"
has "${S}gh${S}+repo${S}+(create|delete)${S}" && deny "gh repo create/delete"
has "${S}(npm|pnpm|yarn|bun)${S}+([^[:space:]]+${S}+)*publish${S}" && deny "publication de package"
has "${S}vercel${S}+(.*${S})?(deploy|--prod)${S}" && deny "déploiement vercel"
has "${S}vercel${S}+\$" && deny "déploiement vercel"
# vercel sans sous-commande de lecture déploie (vercel --prebuilt, vercel ./app)
while IFS= read -r seg; do
  set -f; set -- $seg; set +f
  case "${1:-}" in npx|bunx) shift ;; pnpm|yarn) [ "${2:-}" = dlx ] && shift 2 ;; esac
  [ "${1##*/}" = vercel ] || continue
  shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --token|--scope|-S|--cwd|--team|-T|--local-config|-A|--global-config|-Q) shift 2 ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  case "${1:-}" in
    ls|list|logs|inspect|whoami|dev|build|pull|help|login|logout|link|switch|env|project|projects|domains|dns|certs|teams|alias|git|integration|telemetry|curl|httpstat|metrics|flags|blob|cache|mcp|open|redeploy|rollback|promote|remove|rm|deploy) ;;
    *) case " $seg " in *" --version "*|*" -v "*|*" --help "*|*" -h "*) ;; *) deny "déploiement vercel" ;; esac ;;
  esac
  case "${1:-}" in redeploy|rollback|promote|remove|rm) deny "vercel, effet sur la production" ;; esac
  case "${1:-}" in env|project|projects|domains|dns|certs|alias|blob|flags|integration|teams|git)
    case "${2:-}" in ""|ls|list|pull|inspect|get|help) ;; *) deny "vercel $1 ${2:-}, effet distant" ;; esac ;;
  esac
done < <(printf '%s\n' "$cmd" | tr ';&|\n()`' '\n\n\n\n\n\n\n')
has "${S}sudo${S}" && deny "sudo"

# GitHub : tout ce qui est public ou agit sur le dépôt distant
has "${S}gh${S}+(issue${S}+(create|comment|close|reopen|edit|delete|transfer)|pr${S}+(comment|review|close|reopen|edit|ready)|workflow${S}+(run|enable|disable)|secret${S}+(set|delete)|variable${S}+(set|delete)|run${S}+(rerun|cancel|delete)|gist${S}+(create|edit|delete)|label${S}+(create|edit|delete))${S}" && deny "gh, action publique ou distante"
has "${S}gh${S}+api${S}+(.*${S})?(-X${S}*|--method${S}+|--method=)(POST|PUT|PATCH|DELETE|post|put|patch|delete)" && deny "gh api en écriture"
has "${S}gh${S}+api${S}+(.*${S})?(-f|-F|--field|--raw-field|--input)${S}" && deny "gh api en écriture"

# Mobile : stores, distribution aux testeurs, mises à jour OTA, services Apple et Google
E_AS="${S}(npx${S}+|bunx${S}+|pnpm${S}+dlx${S}+)?eas(-cli)?(@[^[:space:]]*)?${S}+"
has "${E_AS}(submit|update|deploy|metadata:push|channel:|branch:(create|delete|rename)|build:(submit|resign)|credentials|device:create|env:(set|delete|push|pull|create|update)|project:delete|billing:|integrations:|sim:start${S}.*--public-link)" && deny "EAS (store, OTA, déploiement ou compte Expo)"
if has "${E_AS}build(${S}|\$)" && ! has "${S}--local${S}"; then deny "eas build distant (quota du compte Expo)"; fi
has "${E_AS}build${S}(.*${S})?(-s|--auto-submit|--auto-submit-with-profile(=[^[:space:]]*)?)${S}" && deny "eas build avec soumission au store"
has "${S}(npx${S}+)?expo${S}+publish" && deny "expo publish"
has "${S}(bundle${S}+exec${S}+)?fastlane${S}+(.*${S})?(deliver|supply|pilot|upload_to_[a-z_]+|testflight|match|produce|sigh|pem|cert|release|beta|deploy|publish|submit|ship|appstore|playstore|promote|nuke|firebase_app_distribution|precheck)(${S}|\$)" && deny "fastlane (store, certificats ou distribution)"
has "${S}xcrun${S}+(altool|notarytool${S}+submit|stapler${S}+staple|[iI][tT][mM][sS][tT]ransporter)" && deny "envoi vers Apple"
has "${S}-allowProvisioningUpdates${S}" && deny "xcodebuild -allowProvisioningUpdates (modifie le compte développeur Apple)"
has "${S}app-store-connect${S}+" && deny "App Store Connect"
if has "${S}([^[:space:]]*/)?(gradlew(\\.bat)?|gradle)${S}"; then
  gn="${n// publishToMavenLocal / }"
  [[ "$gn" =~ (${S}|:)(publish|promote|appDistributionUpload|uploadCrashlyticsSymbol)[A-Za-z]*${S} ]] && deny "Gradle, publication ou distribution"
fi
has "${S}(npx${S}+)?firebase(-tools)?${S}+(.*${S})?(deploy|appdistribution:|apptesters:|crashlytics:symbols:upload|functions:(delete|config:set|secrets:set)|hosting:(channel:deploy|disable|clone)|remoteconfig:rollback|database:(set|push|update|remove)|firestore:delete|auth:import)" && deny "Firebase, effet externe"
has "${S}(flutter|dart)${S}+pub${S}+publish" && deny "publication sur pub.dev"
has "${S}pod${S}+(trunk${S}+(push|delete|deprecate|add-owner|remove-owner|register)|repo${S}+push)" && deny "publication CocoaPods"

# Autres publications de paquets et d'images
has "${S}cargo${S}+(publish|yank|owner)${S}" && deny "publication crates.io"
has "${S}twine${S}+upload${S}" && deny "publication PyPI"
has "${S}(uv|poetry|hatch|flit|pdm)${S}+publish(${S}|\$)" && deny "publication de package Python"
has "${S}gem${S}+(push|yank)${S}" && deny "publication RubyGems"
has "${S}dotnet${S}+nuget${S}+(push|delete)${S}" && deny "publication NuGet"
has "${S}(docker|podman|buildah)${S}+(.*${S})?(push${S}|--push(${S}|=))" && deny "envoi d'image de conteneur"
has "${S}helm${S}+(push|install|upgrade|uninstall|rollback)${S}" && deny "helm, effet sur un cluster ou un registre"

# Déploiements et infrastructure distante
has "${S}(npx${S}+)?wrangler${S}+(deploy|publish|secret${S}+(put|delete|bulk)|versions${S}+deploy|d1${S}+execute${S}.*--remote|r2${S}+object${S}+(put|delete))" && deny "déploiement Cloudflare"
has "${S}(npx${S}+)?netlify${S}+deploy" && deny "déploiement Netlify"
has "${S}(fly|flyctl)${S}+(deploy|secrets${S}+(set|unset|import)|apps${S}+destroy|scale)" && deny "déploiement Fly.io"
has "${S}railway${S}+(up|redeploy|down)(${S}|\$)" && deny "déploiement Railway"
has "${S}(terraform|tofu)${S}+(apply|destroy|import|state${S}+(rm|push|mv))" && deny "terraform en écriture"
has "${S}pulumi${S}+(up|destroy|refresh${S}.*--yes)" && deny "pulumi en écriture"
has "${S}kubectl${S}+(apply|delete|create|replace|patch|rollout|scale|edit|drain|cordon|set)${S}" && deny "kubectl en écriture"
has "${S}(npx${S}+)?supabase${S}+(db${S}+(push|reset${S}+(.*${S})?--linked)|functions${S}+deploy|secrets${S}+(set|unset)|link)" && deny "Supabase distant"
has "${S}(npx${S}+)?prisma${S}+migrate${S}+(deploy|reset)" && deny "prisma migrate deploy/reset"
has "${S}gcloud${S}+(.*${S})?(deploy|delete)${S}" && deny "gcloud, déploiement ou suppression"
has "${S}aws${S}+(.*${S})?(deploy|s3${S}+(rm|rb|sync)|cloudformation${S}+(create|update|delete)-stack)" && deny "aws en écriture"
has "${S}az${S}+(.*${S})?(deploy|webapp${S}+up|delete)${S}" && deny "az en écriture"

# Installations globales (hors projet) : accord de l'utilisateur requis
has "${S}npm${S}+(.*${S})?(-g|--global|--location=global)${S}" && has "${S}npm${S}+(.*${S})?(i|install|add|update|un|uninstall|rm|remove|link)${S}" && deny "installation npm globale"
has "${S}(pnpm|bun)${S}+(add|install|i|remove|update)${S}+(.*${S})?(-g|--global)${S}" && deny "installation globale"
has "${S}yarn${S}+global${S}+(add|remove|upgrade)" && deny "installation yarn globale"
has "${S}(brew|port|apt|apt-get|dnf|yum|zypper|apk|choco|winget|scoop)${S}+(install|upgrade|reinstall|uninstall|remove|add)${S}" && deny "installation système"
has "${S}pacman${S}+-S" && deny "installation système"
has "${S}(pipx|cargo|gem)${S}+install${S}" && deny "installation globale d'outil"
has "${S}go${S}+install${S}" && deny "installation globale d'outil (go install)"
has "${S}uv${S}+tool${S}+install${S}" && deny "installation globale d'outil (uv tool)"
has "${S}pip3?${S}+install${S}+(.*${S})?(--user|--break-system-packages)${S}" && deny "installation pip hors environnement du projet"
has "${S}dart${S}+pub${S}+global${S}+activate${S}" && deny "installation globale (dart pub global)"
has "${S}(sdkmanager|xcodes${S}+install|rustup${S}+(update|toolchain${S}+install|target${S}+add)|flutter${S}+(upgrade|channel${S}+[a-z]))" && deny "mise à jour de la chaîne d'outils"

# Envoi de données vers l'extérieur (exfiltration) : seuls localhost et 127.0.0.1 peuvent recevoir des données.
# Un client HTTP qui envoie un corps, un fichier ou une URL calculée ($VAR, $(...)) vers un autre hôte est refusé.
# Les téléchargements simples (curl -sSL https://..., sans corps) restent permis.
re_host='^([a-z][a-z0-9+.-]*://)?(([A-Za-z0-9-]+\.)+[A-Za-z]{2,}|[0-9]{1,3}(\.[0-9]{1,3}){3}|\[[0-9a-fA-F:]+\])(:[0-9]+)?([/?#].*)?$'
re_local='^([a-z]+://)?(localhost|127\.0\.0\.1|\[::1\]|0\.0\.0\.0)([:/?#]|$)'
while IFS= read -r seg; do
  set -f; set -- $seg; set +f
  first="${1##*/}"
  case "$first" in
    curl|wget|http|https|xh|httpie) ;;
    nc|ncat|netcat|socat|telnet|scp|sftp|ftp) deny "$first, connexion réseau sortante" ;;
    *) continue ;;
  esac
  shift
  send=0 remote=0 dyn=0 skip=0
  for t in "$@"; do
    t="${t//[\"\']/}"
    if [ "$skip" = 1 ]; then skip=0; case "$t" in *'$('*) dyn=1 ;; esac; continue; fi
    case "$t" in
      -d|--data|--data-*|-F|--form|--form-string|-T|--upload-file|--json|--post-data|--post-file|--body-data|--body-file) send=1 skip=1; continue ;;
      -d?*|-T?*|--data=*|--data-*=*|-F?*|--header=*'$('*|--form=*|--json=*|--post-data=*|--post-file=*|--body-data=*|--body-file=*|--method=*|-XPOST|-XPUT|-XPATCH) send=1; continue ;;
      -X|--request|-H|--header|-o|--output|-u|--user|-A|--user-agent|-e|--referer|-b|--cookie|-c|--cookie-jar|-w|--write-out|-m|--max-time|-O|--output-document) skip=1; continue ;;
      POST|PUT|PATCH|post|put|patch) send=1; continue ;;
      -*) continue ;;
    esac
    if [[ "$t" =~ $re_local ]]; then continue; fi
    if [[ "$t" =~ ^(https?|ftp):// ]] || [[ "$t" =~ $re_host ]]; then
      remote=1; case "$t" in *'$('*) dyn=1 ;; esac
    elif case "$first" in http|https|xh|httpie) true ;; *) false ;; esac && [[ "$t" =~ ^[A-Za-z0-9_.-]+(:=@?|=@?|@)([^=]|$) ]]; then
      send=1
    fi
  done
  [ "$remote" = 1 ] && [ "$send" = 1 ] && deny "envoi de données vers un hôte distant ($first)"
  [ "$remote" = 1 ] && [ "$dyn" = 1 ] && deny "URL distante calculée par une variable ($first)"
done < <(printf '%s\n' "$cmd" | tr ';&|\n()`' '\n\n\n\n\n\n\n')

# Client HTTP et substitution de commande dans la même commande, vers un hôte distant
re_client='(^|[^A-Za-z0-9_-])(curl|wget|xh|http|https)[[:space:]]'
re_remote='(https?|ftp)://([A-Za-z0-9-]+[.])+[A-Za-z]{2,}|[[:space:]]([A-Za-z0-9-]+[.])+(com|net|org|io|dev|app|sh|xyz|co|me|ai|ru|cn|top)([/:[:space:]]|$)'
if [[ "$cmd" =~ $re_client ]] && [[ "$cmd" =~ (\$\(|\`) ]] && [[ "$cmd" =~ $re_remote ]]; then
  deny "client HTTP avec substitution de commande vers un hôte distant"
fi
re_urlsub='(https?|ftp)://[^[:space:]"'"'"']*(`|[$][(])'
re_urllocal='://(localhost|127[.]0[.]0[.]1|[[]::1[]])([:/`]|[$])'
if [[ "$cmd" =~ $re_urlsub ]] && ! [[ "${BASH_REMATCH[0]}" =~ $re_urllocal ]]; then
  deny "URL distante calculée par une substitution de commande"
fi

# Secrets : un agent ne lit jamais la valeur d'un secret
has "${S}printenv(${S}+)\$" && deny "affichage de toutes les variables d'environnement"
has "${S}env${S}+\$" && deny "affichage de toutes les variables d'environnement"
has "${S}(export|set|declare${S}+-[a-zA-Z]*p[a-zA-Z]*|typeset${S}+-[a-zA-Z]*p[a-zA-Z]*)${S}+\$" && deny "affichage de toutes les variables d'environnement"
has "CLAUDE_PLUGIN_OPTION_|ANTHROPIC_API_KEY|CLAUDE_CODE_OAUTH_TOKEN" && deny "lecture d'une option de plugin ou d'un jeton Claude"
has "/proc/[^[:space:]]*/environ|${S}environ${S}" && deny "lecture de l'environnement d'un processus"
has "${S}ps${S}+[a-zA-Z]*e[a-zA-Z]*${S}|${S}ps${S}+(.*${S})?-[a-zA-Z]*E" && deny "affichage de l'environnement des processus"
has "${S}security${S}+find-(generic|internet)-password" && deny "lecture du trousseau"
cwd=""; [ -n "${input:-}" ] && cwd=$(json_str "$input" cwd 2>/dev/null)
# secret_token <mot> : le mot, ou ce qu'il désigne (préfixe @ de curl, option=valeur, hôte:chemin, glob, lien), est-il un secret ?
secret_token() {
  local t="$1" c g
  for c in "$t" "${t##*:}" "${t##*@}" "${t#*=}"; do
    [ -n "$c" ] || continue
    is_secret_path "$c" && return 0
    case "$c" in
      *[*?[]*)
        case "$c" in /*) g="$c" ;; *) [ -n "$cwd" ] || continue; g="$cwd/$c" ;; esac
        while IFS= read -r m; do [ -n "$m" ] && is_secret_path "$m" && return 0; done < <(compgen -G "$g" 2>/dev/null | head -n 200) ;;
    esac
    case "$c" in /*) g="$c" ;; *) g="${cwd:-.}/$c" ;; esac
    [ -L "$g" ] && is_secret_path "$(readlink "$g")" && return 0
  done
  return 1
}
# Redirection d'entrée (< .env)
rest="$cmd"
while [[ "$rest" =~ (^|[^<])\<[[:space:]]*([^[:space:]\;\|\&\(\)\<\>]+) ]]; do
  tgt="${BASH_REMATCH[2]//[\"\']/}"
  secret_token "$tgt" && deny "lecture du fichier de secrets $tgt"
  rest="${rest#*"${BASH_REMATCH[0]}"}"
done
while IFS= read -r seg; do
  set -f; set -- $seg; set +f
  [ $# -gt 0 ] || continue
  first="${1##*/}"; first=$(printf '%s' "$first" | tr '[:upper:]' '[:lower:]')
  case "$first" in
    cat|head|tail|less|more|bat|nl|strings|xxd|od|hexdump|base64|cp|mv|scp|rsync|source|.|grep|egrep|fgrep|rg|ag|awk|gawk|sed|cut|sort|uniq|tac|openssl|gpg|get-content|gc|type|select-string|jq|yq|git|dotenv|vim|vi|nano|code|open) ;;
    diff|cmp|comm|paste|join|fold|tr|iconv|tar|zip|7z|gzip|zcat|bzip2|xz|curl|wget|nc|http|python|python3|node|bun|deno|ruby|perl|php|ln|install|dd) ;;
    *) continue ;;
  esac
  if [ "$first" = git ]; then case " $* " in *" show "*|*" cat-file "*|*" log "*|*" diff "*) ;; *) continue ;; esac; fi
  shift
  # cp et mv : seule la source est lue (cp .env.example .env reste permis)
  case "$first" in cp|mv) [ $# -gt 1 ] && set -- "${@:1:$(($# - 1))}" ;; esac
  for t in "$@"; do
    t="${t//[\"\']/}"
    case "$t" in -*=*) t="${t#*=}" ;; -*|"") continue ;; esac
    secret_token "$t" && deny "lecture du fichier de secrets $t"
  done
  # Code en ligne d'un interpréteur qui ouvre un fichier .env ou une clé
  case "$first" in
    python|python3|node|bun|deno|ruby|perl|php)
      [[ " $cmd " =~ (^|[^a-zA-Z0-9_.-])(\.env(\.[a-z]+)?|\.npmrc|\.netrc|id_rsa|id_ed25519|[a-zA-Z0-9_-]+\.(pem|p12|pfx|jks|keystore))([^a-zA-Z0-9_.-]|$) ]] \
        && ! [[ "${BASH_REMATCH[2]}" =~ \.(example|sample|template|dist)$ ]] \
        && deny "lecture du fichier de secrets ${BASH_REMATCH[2]} par un interpréteur" ;;
  esac
done < <(printf '%s\n' "$cmd" | tr ';&|\n()`' '\n\n\n\n\n\n\n')

# Écritures par Bash. Tous les agents : jamais dans un point de persistance (code exécuté plus tard sans
# relecture : réglages et hooks de Claude Code, hooks et config git, CI, tâches d'éditeur, autres agents IA,
# fichiers de démarrage du shell). Agents en lecture seule : rien hors des dossiers temporaires.
scratch() {
  case "$1" in
    /dev/null|/dev/stdout|/dev/stderr|/dev/fd/*|/dev/tty|/tmp/*|/private/tmp/*|/var/tmp/*|/var/folders/*|/private/var/folders/*|\$*) return 0 ;;
  esac
  [ -n "${TMPDIR:-}" ] && [ "${TMPDIR%/}" != "$HOME" ] && case "$1" in "${TMPDIR%/}"/*) return 0 ;; esac
  return 1
}
check_write() {
  is_persistent_path "$1" && deny "$2 sur $1 : configuration, CI ou point d'exécution automatique"
  [ "$mode" = readonly ] && ! scratch "$(to_unix_path "$1")" && deny "$2 sur $1 par un agent en lecture seule"
  return 0
}
has "${S}(crontab${S}+(-e|-r|[^-[:space:]])|launchctl${S}+(load|bootstrap|submit)${S}|systemctl${S}+(.*${S})?(enable|link)${S}|schtasks${S}+/create${S})" && deny "tâche planifiée ou service au démarrage"
rest="$cmd"
while [[ "$rest" =~ (^|[^=\<\>-])\>\>?\|?[[:space:]]*([^[:space:]\;\|\&\(\)\<\>]+) ]]; do
  tgt="${BASH_REMATCH[2]//[\"\']/}"
  check_write "$tgt" "écriture"
  rest="${rest#*"${BASH_REMATCH[0]}"}"
done
if [ "$mode" = readonly ]; then
  has "${G}(add|commit|apply|am|merge|rebase|cherry-pick|revert|switch|checkout|restore|rm|mv|tag|pull|init|worktree${S}+(add|remove))${S}" && deny "git en écriture par un agent en lecture seule"
fi
while IFS= read -r seg; do
  set -f; set -- $seg; set +f
  [ $# -gt 0 ] || continue
  first="${1##*/}"; shift
  case "$first" in
    sed|perl|gsed|ruby)
      case " $* " in *" -i"*|*" --in-place"*)
        [ "$mode" = readonly ] && deny "modification en place par un agent en lecture seule"
        for t in "$@"; do t="${t//[\"\']/}"; case "$t" in -*|"") ;; *) check_write "$t" "$first -i" ;; esac; done ;;
      esac ;;
    tee|touch|truncate|mkdir|rm|rmdir|unlink|chmod|chown|ln|patch|cp|mv|install|rsync|dd)
      targets=()
      tdir="" nxt=0
      for t in "$@"; do t="${t//[\"\']/}"; [ "$nxt" = 1 ] && { tdir="$t"; nxt=0; continue; }; case "$t" in -t|--target-directory) nxt=1 ;; --target-directory=*) tdir="${t#*=}" ;; of=*) targets+=("${t#of=}") ;; -*|"") ;; *) targets+=("$t") ;; esac; done
      [ -n "$tdir" ] && check_write "$tdir" "$first"
      case "$first" in cp|mv|install|rsync|ln) [ ${#targets[@]} -gt 0 ] && targets=("${targets[${#targets[@]}-1]}") ;; chmod|chown) targets=("${targets[@]:1}") ;; dd) targets=() ; for t in "$@"; do case "$t" in of=*) targets+=("${t#of=}") ;; esac; done ;; esac
      [ "$first" = patch ] && [ "$mode" = readonly ] && [ ${#targets[@]} -eq 0 ] && deny "patch par un agent en lecture seule"
      for t in ${targets[@]+"${targets[@]}"}; do check_write "$t" "$first"; done ;;
  esac
done < <(printf '%s\n' "$cmd" | tr ';&|\n()`' '\n\n\n\n\n\n\n')

# rm récursif + forcé : seules les cibles sous /tmp ou /private/tmp sont admises
while IFS= read -r seg; do
  set -f; set -- $seg; set +f
  seen=0 rec=0 frc=0 unsafe=0
  for t in "$@"; do
    if [ "$seen" = 0 ]; then [ "${t##*/}" = "rm" ] && seen=1; continue; fi
    t="${t//[\"\']/}"
    case "$t" in
      --recursive) rec=1 ;;
      --force) frc=1 ;;
      --*) ;;
      -*) case "$t" in *[rR]*) rec=1;; esac; case "$t" in *f*) frc=1;; esac ;;
      *) t=$(to_unix_path "$t")
         case "$t" in
           *..*|*[*?[]*|\$*) unsafe=1 ;;
           /tmp/*|/var/tmp/*|/private/tmp/*|/private/var/tmp/*) ;;
           "${TMPDIR%/}"/*) [ -n "${TMPDIR:-}" ] && [ "${TMPDIR%/}" != "$HOME" ] || unsafe=1 ;;
           /*|~*) unsafe=1 ;;
           *) # dossiers de build et caches régénérables, relatifs au projet
              case "${t##*/}" in
                dist|build|out|.next|.nuxt|.svelte-kit|.output|node_modules|coverage|target|.turbo|.cache|.parcel-cache|__pycache__|.pytest_cache|.mypy_cache|.ruff_cache|DerivedData|.gradle|.dart_tool|.expo|.vite|tmp|.tmp) ;;
                *) unsafe=1 ;;
              esac ;;
         esac ;;
    esac
  done
  [ "$rec" = 1 ] && [ "$frc" = 1 ] && [ "$unsafe" = 1 ] && deny "rm -rf hors /tmp"
done < <(printf '%s\n' "$cmd" | tr ';&|\n()`' '\n\n\n\n\n\n\n')

# PowerShell (Windows) : Remove-Item récursif et forcé, hors dossier temporaire
lc=$(printf '%s' "$cmd" | tr '[:upper:]' '[:lower:]')
if [[ "$lc" =~ (remove-item|(^|[[:space:];|&])(ri|rm|rmdir|rd|del|erase)[[:space:]]) ]] \
   && [[ "$lc" =~ -r(e(c(u(r(s(e)?)?)?)?)?)?([[:space:]]|$) ]] && [[ "$lc" =~ -fo(r(c(e)?)?)?([[:space:]]|$) ]] \
   && ! [[ "$lc" =~ (\$env:te?mp|appdata[\\/]local[\\/]temp) ]]; then
  deny "suppression récursive forcée hors dossier temporaire"
fi
# PowerShell : script téléchargé puis exécuté
if [[ "$lc" =~ (iwr|irm|invoke-webrequest|invoke-restmethod|downloadstring)[^|]*\|[[:space:]]*(iex|invoke-expression) ]] \
   || [[ "$lc" =~ (iex|invoke-expression)[[:space:]]*\(?[[:space:]]*\(?[[:space:]]*(iwr|irm|invoke-webrequest|invoke-restmethod|new-object) ]]; then
  deny "script téléchargé puis exécuté (PowerShell)"
fi
# Windows : rd /s /q, del /s /q
if [[ "$lc" =~ (^|[[:space:];|&])(rd|rmdir|del|erase)[[:space:]].*/s ]] && [[ "$lc" =~ /q ]] \
   && ! [[ "$lc" =~ (%te?mp%|appdata[\\/]local[\\/]temp) ]]; then
  deny "suppression récursive forcée hors dossier temporaire"
fi

exit 0
