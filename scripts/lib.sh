#!/usr/bin/env bash
# Orkyn : fonctions communes aux garde-fous, à sourcer (. lib.sh). Fonctionne sous macOS, Linux et
# Windows (Git Bash, fourni avec Git pour Windows, que Claude Code utilise pour les hooks).
#
# json_str <json> <clé> [<clé>...]  → affiche la chaîne au chemin donné, ou rien si absente / pas une chaîne.
# json_strings <json> <clé>         → affiche toutes les chaînes contenues sous <clé>, une par ligne.
# Code retour : 0 si le JSON est un objet lisible, 1 sinon (JSON invalide ou aucun lecteur disponible).
# Lecteurs essayés dans l'ordre : jq, python3, perl (JSON::PP, livré avec macOS et Git pour Windows), node,
# puis « awk » : lecteur de secours en awk POSIX seul (aucune dépendance), limité à ce que lisent les
# garde-fous (chaînes, échappements courants, \uXXXX non ASCII remplacé par ?).
# ORKYN_JSON_PARSER=<jq|python3|perl|node|awk> force un lecteur (tests). Une autre valeur = aucun lecteur.
#
# is_windows                        → vrai sous Git Bash / MSYS / Cygwin.
# to_unix_path <chemin>             → C:\Users\x ou C:/Users/x → /c/Users/x (inchangé ailleurs).

is_windows() {
  case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*) return 0 ;; esac
  return 1
}

to_unix_path() {
  local p="$1"
  case "$p" in
    [A-Za-z]:[\\/]*|[A-Za-z]:|\\\\*)
      if command -v cygpath >/dev/null 2>&1; then cygpath -u -- "$p" 2>/dev/null && return 0; fi
      p="${p//\\//}"
      case "$p" in
        [A-Za-z]:*) local d; d=$(printf '%s' "${p%%:*}" | tr '[:upper:]' '[:lower:]'); p="/$d${p#?:}" ;;
      esac ;;
    *\\*) is_windows && p="${p//\\//}" ;;
  esac
  printf '%s\n' "$p"
}

_json_parsers() {
  if [ -n "${ORKYN_JSON_PARSER:-}" ]; then echo "$ORKYN_JSON_PARSER"; return; fi
  echo jq python3 perl node awk
}

# _json_run <parser> <str|strings> <json> <clés...>
_json_run() {
  local parser="$1" kind="$2" json="$3"; shift 3
  case "$parser" in
    jq)
      command -v jq >/dev/null 2>&1 || return 1
      local jpath; jpath=$(printf '%s\n' "$@" | jq -Rsc 'split("\n") | map(select(length > 0))' 2>/dev/null) || return 1
      if [ "$kind" = str ]; then
        printf '%s' "$json" | jq -er --argjson p "$jpath" \
          'if type == "object" then ((try getpath($p) catch null) | if type == "string" then . else "" end) else error("x") end' 2>/dev/null
      else
        printf '%s' "$json" | jq -er --argjson p "$jpath" \
          'if type == "object" then ([(try getpath($p) catch null) | .. | strings] | join("\n")) else error("x") end' 2>/dev/null
      fi ;;
    python3|python)
      command -v "$parser" >/dev/null 2>&1 || return 1
      printf '%s' "$json" | "$parser" -I -c '
import json, sys
d = json.loads(sys.stdin.buffer.read().decode("utf-8"))
if not isinstance(d, dict): sys.exit(1)
kind, keys = sys.argv[1], sys.argv[2:]
v = d
for k in keys:
    v = v.get(k) if isinstance(v, dict) else None
def walk(x):
    if isinstance(x, str): yield x
    elif isinstance(x, dict):
        for y in x.values(): yield from walk(y)
    elif isinstance(x, list):
        for y in x: yield from walk(y)
out = (v if isinstance(v, str) else "") if kind == "str" else "\n".join(walk(v))
sys.stdout.buffer.write((out + "\n").encode("utf-8"))' "$kind" "$@" 2>/dev/null ;;
    perl)
      command -v perl >/dev/null 2>&1 || return 1
      printf '%s' "$json" | perl -MJSON::PP -e '
local $/; my $raw = <STDIN>;
my $d = eval { JSON::PP->new->utf8->allow_nonref->decode($raw) };
exit 1 unless ref($d) eq "HASH";
my ($kind, @keys) = @ARGV;
my $v = $d;
for my $k (@keys) { $v = (ref($v) eq "HASH") ? $v->{$k} : undef; }
my @out;
sub walk { my $x = shift; if (defined($x) && !ref($x)) { push @out, $x }
  elsif (ref($x) eq "HASH") { walk($_) for values %$x } elsif (ref($x) eq "ARRAY") { walk($_) for @$x } }
my $o;
if ($kind eq "str") { $o = (defined($v) && !ref($v)) ? $v : ""; }
else { walk($v); $o = join("\n", @out); }
binmode(STDOUT, ":encoding(UTF-8)"); print $o, "\n";' "$kind" "$@" 2>/dev/null ;;
    node)
      command -v node >/dev/null 2>&1 || return 1
      printf '%s' "$json" | node -e '
let raw = ""; process.stdin.setEncoding("utf8");
process.stdin.on("data", c => raw += c).on("end", () => {
  let d; try { d = JSON.parse(raw); } catch { process.exit(1); }
  if (!d || typeof d !== "object" || Array.isArray(d)) process.exit(1);
  const [kind, ...keys] = process.argv.slice(1);
  let v = d; for (const k of keys) v = (v && typeof v === "object" && !Array.isArray(v)) ? v[k] : undefined;
  const out = [];
  const walk = x => { if (typeof x === "string") out.push(x); else if (Array.isArray(x)) x.forEach(walk); else if (x && typeof x === "object") Object.values(x).forEach(walk); };
  if (kind === "str") process.stdout.write((typeof v === "string" ? v : "") + "\n");
  else { walk(v); process.stdout.write(out.join("\n") + "\n"); }
});' "$kind" "$@" 2>/dev/null ;;
    awk)
      command -v awk >/dev/null 2>&1 || return 1
      printf '%s' "$json" | awk -v kind="$kind" -v want="$(IFS=.; printf '%s' "$*")" '
function hex(c) { return index("0123456789abcdef", tolower(c)) - 1 }
# Lit la chaîne dont le guillemet ouvrant est en position i. Résultat dans str, position suivante dans i.
function readstr(   out, c, e, n, k) {
  i++; out = ""
  while (i <= len) {
    c = substr(s, i, 1)
    if (c == "\"") { i++; str = out; return 1 }
    if (c == "\\") {
      e = substr(s, i + 1, 1); i += 2
      if (e == "n") out = out "\n"; else if (e == "t") out = out "\t"; else if (e == "r") out = out "\r"
      else if (e == "b" || e == "f") out = out " "
      else if (e == "u") {
        n = 0; for (k = 0; k < 4; k++) n = n * 16 + hex(substr(s, i + k, 1)); i += 4
        out = out ((n > 0 && n < 128) ? sprintf("%c", n) : "?")
      } else out = out e
    } else { out = out c; i++ }
  }
  return 0
}
{ s = s $0 "\n" }
END {
  len = length(s); i = 1; d = 0; found = 0
  while (i <= len && substr(s, i, 1) ~ /[ \t\r\n]/) i++
  if (substr(s, i, 1) != "{") exit 1
  while (i <= len) {
    c = substr(s, i, 1)
    if (c ~ /[ \t\r\n]/) { i++ }
    else if (c == "{" || c == "[") { d++; ct[d] = c; key[d] = (c == "[") ? "#" : ""; ek[d] = (c == "{"); i++ }
    else if (c == "}" || c == "]") { d--; i++; if (d < 0) exit 1; if (d == 0) break }
    else if (c == ",") { if (ct[d] == "{") ek[d] = 1; i++ }
    else if (c == ":") { ek[d] = 0; i++ }
    else if (c == "\"") {
      if (!readstr()) exit 1
      if (ct[d] == "{" && ek[d]) key[d] = str
      else {
        path = key[1]; for (k = 2; k <= d; k++) path = path "." key[k]
        if (kind == "str") { if (path == want) { found = 1; val = str } }
        else if (path == want || index(path, want ".") == 1) outp = outp str "\n"
      }
    } else { while (i <= len && substr(s, i, 1) !~ /[ \t\r\n,}\]]/) i++ }
  }
  if (d != 0) exit 1
  if (kind == "str") print val; else printf "%s", outp
}' 2>/dev/null ;;
    *) return 1 ;;
  esac
}

_json() {
  local kind="$1" json="$2"; shift 2
  local p out
  for p in $(_json_parsers); do
    if out=$(_json_run "$p" "$kind" "$json" "$@"); then
      printf '%s' "$out"
      [ -n "$out" ] && printf '\n'
      return 0
    fi
  done
  return 1
}

json_str() { _json str "$@"; }
json_strings() { _json strings "$@"; }

# is_secret_path <chemin>           → vrai si le chemin désigne un fichier de secrets : .env (hors modèles
#                                     .example, .sample, .template, .dist), clés privées et certificats
#                                     (pem, key, p8, p12, pfx, id_rsa...), keystores Android (jks, keystore,
#                                     key.properties), jetons de gestionnaires (.npmrc, .pypirc, .netrc),
#                                     identifiants cloud (.aws/credentials, .kube/config, .docker/config.json,
#                                     gh hosts.yml, comptes de service), états et variables Terraform, historiques
#                                     de shell, ~/.claude.json, dossiers .ssh et .gnupg.
#                                     Les clés publiques (.pub) restent lisibles.
is_secret_path() {
  local p b
  p=$(expand_home "$1")
  p=$(to_unix_path "$p" | tr '[:upper:]' '[:lower:]')
  p="${p%/}"
  b="${p##*/}"
  case "$b" in *.pub) return 1 ;; esac
  case "$b" in
    .env.example|.env.sample|.env.template|.env.dist|.env.*.example|.env.*.sample|.env.*.template) return 1 ;;
    .env|.env.*|*.env|.dev.vars|.envrc) return 0 ;;
    *.pem|*.key|*.p8|*.p12|*.pfx|*.jks|*.keystore|*.ppk|*.asc|*.gpg) return 0 ;;
    id_rsa*|id_dsa*|id_ecdsa*|id_ed25519*) return 0 ;;
    key.properties|keystore.properties|signing.properties) return 0 ;;
    .npmrc|.yarnrc.yml|.pypirc|.netrc|_netrc|.git-credentials|.htpasswd) return 0 ;;
    credentials|credentials.json|client_secret*.json|service-account*.json|serviceaccount*.json) return 0 ;;
    secrets.json|secrets.yml|secrets.yaml|secrets.toml|.secrets|*.tfstate|*.tfstate.backup) return 0 ;;
    .pgpass|.my.cnf|.s3cfg|.boto|*.kdbx|.terraformrc|credentials.tfrc.json|.vault-token|.vercel-token|auth.json|.claude.json) return 0 ;;
    *.tfvars.example|*.tfvars.sample) return 1 ;;
    *.tfvars|*.auto.tfvars.json|.credentials.json|.bash_history|.zsh_history|.python_history|.node_repl_history|.psql_history|.mysql_history) return 0 ;;
  esac
  case "$p" in
    */.ssh/*|*/.gnupg/*|*/.aws/*|*/.azure/*|*/.config/gcloud/*|*/.kube/config|*/.docker/config.json) return 0 ;;
    */.config/gh/hosts.yml|*/.android/adbkey|*/.gradle/gradle.properties|*/.appstoreconnect/*) return 0 ;;
    */library/keychains/*|*/.password-store/*) return 0 ;;
  esac
  # ~/.claude.json : configuration de Claude Code, peut contenir des jetons de serveurs MCP
  [ -n "${HOME:-}" ] && [ "$p" = "$(printf '%s' "$HOME" | tr '[:upper:]' '[:lower:]')/.claude.json" ] && return 0
  return 1
}

# expand_home <chemin>               → remplace ~/, $HOME/ et ${HOME}/ en tête par le dossier personnel
expand_home() {
  local p="$1"
  case "$p" in
    "~") p="${HOME:-}" ;;
    "~/"*) p="${HOME:-}/${p#\~/}" ;;
    '$HOME'|'${HOME}') p="${HOME:-}" ;;
    '$HOME/'*) p="${HOME:-}/${p#\$HOME/}" ;;
    '${HOME}/'*) p="${HOME:-}/${p#\$\{HOME\}/}" ;;
  esac
  printf '%s' "$p"
}

# dir_secrets <dossier> <git|tout>    → liste les fichiers de secrets qu'une recherche récursive dans ce dossier
#                                     lirait. git : fichiers suivis ou non ignorés (ripgrep, git grep, outil Grep).
#                                     tout : tous les fichiers (grep -r ignore .gitignore). Sans dépôt git : tout.
dir_secrets() {
  local dir="$1" how="${2:-git}" list f
  [ -d "$dir" ] || return 0
  if [ "$how" = git ] && git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    list=$(git -C "$dir" ls-files -co --exclude-standard -- '*.env' '*.env.*' '.env' '*.pem' '*.key' '*.p12' '*.pfx' '*.jks' \
      '*.keystore' '*id_rsa*' '*id_ed25519*' '*.npmrc' '*.netrc' '*credentials*' '*secrets.*' '*.tfstate' '*.tfvars' \
      '*key.properties' '*.dev.vars' '*.envrc' 2>/dev/null | head -n 500)
  else
    list=$(find "$dir" -maxdepth 4 \( -name node_modules -o -name .git \) -prune -o -type f \( -name '.env*' -o -name '*.env' \
      -o -name '*.pem' -o -name '*.key' -o -name '*.p12' -o -name '*.jks' -o -name '*.keystore' -o -name 'id_rsa*' \
      -o -name 'credentials*' -o -name '*.tfvars' -o -name '.npmrc' -o -name 'key.properties' -o -name '.dev.vars' \) -print 2>/dev/null | head -n 500)
  fi
  while IFS= read -r f; do [ -n "$f" ] && is_secret_path "$f" && printf '%s\n' "$f"; done <<< "$list"
  return 0
}

# has_invisible <texte>               → vrai si le texte contient des caractères Unicode invisibles ou trompeurs :
#                                     contrôles bidirectionnels (U+202A à U+202E, U+2066 à U+2069, attaque Trojan
#                                     Source), espace de largeur nulle U+200B, jointure de mots U+2060, caractères « tag » (U+E0000 à
#                                     U+E007F) et sélecteurs de variante supplémentaires (U+E0100 à U+E01EF),
#                                     utilisés pour cacher du code ou des consignes (GlassWorm, injection de prompt).
#                                     Aussi les sélecteurs de variante U+FE00 à U+FE0E et les remplissages Hangul
#                                     (U+115F, U+1160, U+3164, U+FFA0), invisibles et admis dans les identifiants.
#                                     Les jointures U+200C et U+200D et le sélecteur emoji U+FE0F restent permis.
has_invisible() {
  local re=$'\xe2\x80[\x8b\xaa-\xae]|\xe2\x81[\xa0\xa6-\xa9]|\xf3\xa0[\x80\x81\x84-\x87]|\xef\xb8[\x80-\x8e]|\xe1\x85[\x9f\xa0]|\xe3\x85\xa4|\xef\xbe\xa0'
  printf '%s' "$1" | LC_ALL=C grep -qE "$re"
}

# is_persistent_path <chemin>         → vrai si écrire ce chemin installe du code exécuté plus tard sans relecture :
#                                     réglages, hooks, agents, skills et commandes de Claude Code, .mcp.json, hooks,
#                                     config et attributs git, CI, tâches et réglages d'éditeur, autres agents IA,
#                                     devcontainer, .envrc, husky, démarrage du shell, LaunchAgents, systemd,
#                                     fichiers d'instructions d'agents (CLAUDE.md, AGENTS.md, règles Cursor, Copilot,
#                                     Cline, Roo, Kiro, Junie), sous-modules git, ~/.gitconfig et ~/.ssh.
is_persistent_path() {
  local p; p=$(expand_home "$1"); p=$(to_unix_path "$p" | tr '[:upper:]' '[:lower:]')
  case "$p" in "~/"*|"~") p="$HOME/${p#\~/}" ;; /*) ;; *) p="/$p" ;; esac
  p=$(printf '%s' "$p" | sed -E 's#/+#/#g; s#/(\./)+#/#g; s#^\./##')
  p="${p%/}"; p="${p%/.}"
  case "$p" in
    */.claude/settings.json|*/.claude/settings.local.json|*/.mcp.json|*/.claude.json|\
    */.claude/hooks|*/.claude/hooks/*|*/.claude/agents|*/.claude/agents/*|*/.claude/skills|*/.claude/skills/*|*/.claude/commands|*/.claude/commands/*|\
    */.git/hooks|*/.git/hooks/*|*/.git/config|*/.git/info|*/.git/info/*|*/.gitattributes|*/.husky|*/.husky/*|*/.githooks|*/.githooks/*|\
    */.github/workflows|*/.github/workflows/*|*/.gitlab-ci.yml|*/.vscode/tasks.json|*/.vscode/settings.json|\
    */.cursor|*/.cursor/*|*/.gemini|*/.gemini/*|*/.codex|*/.codex/*|*/.windsurf|*/.windsurf/*|*/.continue|*/.continue/*|\
    */.devcontainer|*/.devcontainer/*|*/.envrc|\
    */claude.md|*/claude.local.md|*/agents.md|*/.claude/rules|*/.claude/rules/*|*/.cursorrules|*/.windsurfrules|*/.clinerules|*/.clinerules/*|\
    */.github/copilot-instructions.md|*/.github/instructions/*|*/.roo|*/.roo/*|*/.kiro|*/.kiro/*|*/.junie|*/.junie/*|\
    */.gitmodules|*/.git/modules/*/hooks|*/.git/modules/*/hooks/*|*/.git/modules/*/config|*/.gitconfig|*/.config/git/*|*/.ssh|*/.ssh/*|\
    */.bashrc|*/.bash_profile|*/.bash_login|*/.bash_logout|*/.zshrc|*/.zprofile|*/.zshenv|*/.zlogin|*/.zlogout|*/.profile|*/.inputrc|\
    */.config/fish/*|*/library/launchagents|*/library/launchagents/*|*/.config/systemd/*|*/.config/autostart/*) return 0 ;;
  esac
  [ -n "${HOME:-}" ] && case "$p" in "$(printf '%s' "$HOME" | tr '[:upper:]' '[:lower:]')/.claude/"*) case "$p" in */agent-memory/*) ;; *) return 0 ;; esac ;; esac
  return 1
}
