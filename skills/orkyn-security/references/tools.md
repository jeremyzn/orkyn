# Scanners en ligne de commande

Versions relevées le 2026-12-11. Vérifie toujours les options avec `<outil> --help` avant de lancer : elles changent d'une version à l'autre. Remplace `$T` par le dossier temporaire (`${TMPDIR:-/tmp}`). Aucun outil ici n'exécute le code analysé.

## Lire un dépôt sans exécuter son code
Un dépôt hostile peut lancer du code via sa config git (`core.fsmonitor`, `diff.*.textconv`, filtres, hooks). Pour lire l'historique toi-même : `git -c core.fsmonitor=false -c core.hooksPath=/dev/null log -p --all --no-ext-diff --no-textconv -n 300`, filtré par `grep -noE` sur le motif, jamais la ligne entière.

## Secrets
| Outil | Commande | Remarque |
|---|---|---|
| betterleaks 1.x | `betterleaks fs .` et `betterleaks git .` | Successeur recommandé de gitleaks par son auteur. Jamais `--validate` ni `--analyze` (requêtes vers les fournisseurs) |
| gitleaks 8.30 | `gitleaks dir . --redact --report-format json --report-path $T/gitleaks.json` puis `gitleaks git . --redact ...` | En maintenance, correctifs de sécurité seulement |
| trufflehog 3.x | `trufflehog filesystem . --json --no-update --no-verification` | Sans `--no-verification`, il teste les secrets auprès des fournisseurs : interdit |

Sans outil, motifs à chercher (affiche le fichier et la ligne, jamais la valeur) : `-----BEGIN [A-Z ]*PRIVATE KEY`, `AKIA[0-9A-Z]{16}`, `sk-ant-`, `sk-proj-`, `sk_live_`, `rk_live_`, `ghp_`, `github_pat_`, `gsk_`, `hf_`, `xox[abpr]-`, `AIza`, URL de base de données avec mot de passe (`://[^:/ ]+:[^@/ ]+@`), secret JWT en dur. Écarte les valeurs factices (`xxx`, `changeme`, `example`, `your_`).

## Dépendances
| Écosystème | Commande |
|---|---|
| npm | `npm audit --json` (envoie l'arbre au registre npm), `npm audit signatures` |
| pnpm | `pnpm audit --json` |
| Python | `pip-audit -f json` (ou `-r requirements.txt`), `uv pip audit` si disponible |
| Rust | `cargo audit --json` |
| Go | `govulncheck -format json ./...` (indique si la fonction vulnérable est atteinte) |
| Tous | `osv-scanner scan source -r --format json .` (osv-scanner 2.7, envoie noms et versions à osv.dev). Hors ligne : `--offline-vulnerabilities --download-offline-databases` |
| Image, système de fichiers | `trivy fs --format json -o $T/trivy.json .` (trivy 0.77, télécharge sa base) |
| SBOM | `syft dir:. -o cyclonedx-json=$T/sbom.json` puis `grype sbom:$T/sbom.json -o json` |

**Trivy a été compromis en mars 2026** (CVE-2026-33634) : les versions 0.69.4, 0.69.5 et 0.69.6 et les tags de `aquasecurity/trivy-action` et `setup-trivy` de cette période sont piégés. Une de ces versions trouvée sur la machine ou dans la CI est un constat P0 (identifiants CI à changer).

## Code
| Outil | Commande | Remarque |
|---|---|---|
| Semgrep CE 1.189 | `semgrep scan --config auto --metrics=off --disable-version-check --json-output $T/semgrep.json` | `--config auto` contacte le registre de règles. Hors ligne : règles locales (`--config .semgrep.yml`). Ne charge jamais des règles d'un dépôt inconnu sans les relire |
| Opengrep 2.1 | mêmes options que Semgrep | Fork libre de Semgrep |
| Bandit 1.9 | `bandit -r . -f json -o $T/bandit.json -x ./tests,./.venv` | Python |
| gosec 2.x | `gosec -fmt json -out $T/gosec.json ./...` | Go |
| CodeQL | ne pas utiliser | Licence : interdit sur du code privé hors GitHub Advanced Security |

## Configuration et CI
| Outil | Commande |
|---|---|
| zizmor 1.33 | `zizmor --offline --format json .github/workflows` |
| actionlint 1.7 | `actionlint -format '{{json .}}'` |
| hadolint 2.x | `hadolint -f json Dockerfile` |
| Trivy | `trivy config --format json .` |
| Checkov 3.x | `checkov -d . -o json --quiet` |

## Priorisation en ligne (si le réseau est disponible)
- EPSS d'une CVE (par lots) : `curl -s "https://api.first.org/data/v1/epss?cve=CVE-A,CVE-B"` (champ `epss`).
- Catalogue KEV : `curl -s https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json` puis recherche de la CVE.
- Paquets malveillants : OSV, identifiants `MAL-`.
Ces requêtes n'envoient que des identifiants publics. Ce sont des téléchargements, pas des envois : le garde-fou les permet.

## Outil absent
Ne l'installe pas (le garde-fou bloque les installations globales). Fais la revue manuelle de la couche et liste l'outil dans « Outils manquants » avec sa commande d'installation, par exemple `brew install betterleaks osv-scanner zizmor` sur macOS, `pipx install semgrep`, ou le binaire signé de la page des versions GitHub sous Windows et Linux.
