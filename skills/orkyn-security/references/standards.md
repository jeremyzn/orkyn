# Référentiels et checklists de revue manuelle

Relevés le 2026-12-11 sur les sources primaires (OWASP, MITRE, avis GHSA des éditeurs). Ne traite que ce que le projet contient réellement. Pour une faille de version, lis la version dans le lockfile avant de conclure.

## Web et API : OWASP Top 10:2025, ASVS 5.0
| # | Catégorie | À vérifier |
|---|---|---|
| A01 | Broken Access Control (inclut SSRF) | Chaque route, action serveur et requête vérifie l'identité **et** le droit sur la ressource (IDOR, BOLA). Pas de contrôle uniquement côté client ni uniquement dans un middleware. URL fournies par l'utilisateur et appelées par le serveur filtrées (hôtes internes, `169.254.169.254`, redirections). Redirection ouverte (`?next=`, `?redirect=`). |
| A02 | Security Misconfiguration | Mode debug, CORS réfléchi ou `*` avec identifiants, en-têtes (voir plus bas), comptes par défaut, listes de répertoires, GraphQL avec introspection ou batching en production. |
| A03 | Software Supply Chain Failures | Voir [supply-chain.md](supply-chain.md). |
| A04 | Cryptographic Failures | MD5, SHA1 ou ECB pour la sécurité, mots de passe hachés avec argon2id, bcrypt ou scrypt, aléatoire cryptographique pour les jetons, vérification TLS jamais désactivée (`rejectUnauthorized: false`, `verify=False`, `InsecureSkipVerify`). |
| A05 | Injection | SQL et NoSQL paramétrés (`$where`, `$regex`), pas de shell ni `eval` avec des données externes, chemins normalisés (traversée), XSS (`dangerouslySetInnerHTML`, `innerHTML`, `v-html`, URL `javascript:`), injection de template (SSTI), en-têtes (CRLF). |
| A06 | Insecure Design | Limites métier (quantités négatives, double dépense, rejeu), pas de limite de débit sur login, réinitialisation, OTP et formulaires. |
| A07 | Authentication Failures | Cookies `HttpOnly`, `Secure`, `SameSite`, rotation de session après connexion, comparaison en temps constant, MFA possible. JWT : algorithme imposé côté serveur (jamais `none`), `exp` vérifié, aucune donnée sensible dans la charge utile, rôle jamais lu sans vérifier la signature. OIDC : PKCE en S256, pas de flux mot de passe (ROPC), émetteur en HTTPS. |
| A08 | Software or Data Integrity Failures | Désérialisation non sûre (`pickle`, `yaml.load`, `ObjectInputStream`, `node-serialize`), webhooks et mises à jour non signés. |
| A09 | Security Logging and Alerting Failures | Événements de sécurité journalisés, **aucun** secret ni donnée personnelle dans les logs. |
| A10 | Mishandling of Exceptional Conditions | Erreurs qui ouvrent l'accès (fail open), stack traces renvoyées au client, exceptions avalées. |

API (OWASP API Top 10 2023) : autorisation au niveau des **propriétés** (mass assignment, champs sensibles renvoyés), consommation illimitée (pagination, taille, coût des appels payants), fonctions d'administration accessibles à un simple utilisateur (BFLA), endpoints marqués protégés dans la spec OpenAPI mais sans contrôle dans le code.

CWE Top 25 2025, les dix premiers : XSS (79), injection SQL (89), CSRF (352), autorisation manquante (862), écriture hors limites (787), traversée de chemin (22), use after free (416), lecture hors limites (125), injection de commande (78), injection de code (94). Une édition 2026 est annoncée : revérifie sur cwe.mitre.org avant de la citer.

## Failles de version à contrôler en priorité
Compare la version du lockfile à la version corrigée. Version vulnérable et fonction utilisée : P0 si exécution de code à distance, sinon selon CVSS et atteignabilité.
| Composant | Faille | Corrigé en |
|---|---|---|
| React Server Components (`react-server-dom-*`) | CVE-2025-55182 « React2Shell », RCE, puis suites de décembre 2025 et janvier 2026 | 19.0.1, 19.1.2, 19.2.1 au minimum. Recommandé : 19.0.9, 19.1.10, 19.2.9, 19.3.1 (GHSA-xqc2-xf4c-x3h3, RCE, octobre 2026) |
| Next.js | Publication de sécurité de mai 2026 (13 avis, contournements d'authentification, SSRF), GHSA-673q-mjm6-r5xr (RCE par `use cache`, 16.0 à 16.4.0) | 15.5.18 ou 16.4.1 au minimum sur ces branches |
| Next.js ancien | CVE-2025-29927, contournement du middleware par `x-middleware-subrequest` | 12.3.5, 13.5.9, 14.2.25, 15.2.3. Une authentification qui repose seulement sur le middleware est un constat même corrigé |
| Vite | CVE-2026-53571, contournement de `server.fs.deny` sous Windows | 6.4.3, 7.3.5, 8.0.16 |
| Tauri | CVE-2026-42184, pages distantes qui atteignent l'IPC locale | 2.11.1 |
| Electron | avis de 2026 (GHSA-5q23-9fhh-mfv4, GHSA-jr5w-w6x2-84p9) | dernière version stable soutenue |
| Express et son écosystème | multer, path-to-regexp, body-parser, morgan (publications 2026) | versions de la publication du 2026-08-31 ou plus récentes |
| Trivy | compromission de mars 2026 | jamais 0.69.4 à 0.69.6 (voir tools.md) |

## En-têtes HTTP et cookies (OWASP HTTP Headers Cheat Sheet)
- `Strict-Transport-Security: max-age=63072000, includeSubDomains, preload` (avec des points-virgules dans la vraie valeur).
- CSP stricte : nonce ou hash avec `'strict-dynamic'`, `object-src 'none'`, `base-uri 'none'`, `frame-ancestors 'none'`, Trusted Types si possible. `unsafe-inline` ou `unsafe-eval` dans `script-src` : P2.
- `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy` qui coupe caméra, micro et géolocalisation non utilisés, `Cross-Origin-Opener-Policy: same-origin`.
- `Cache-Control: no-store` sur les réponses authentifiées ou sensibles.
- À retirer : `X-Powered-By`, `Server` détaillé. `X-XSS-Protection` absent ou à 0.
- Cookies de session : préfixe `__Host-`, `Secure`, `HttpOnly`, `SameSite=Lax` ou `Strict`, `Path=/`, sans `Domain`.
- Fichiers servis par erreur : `.env`, `.git/`, dumps SQL, `terraform.tfstate`, `actuator`, sources maps de production avec secrets.

## Applications de bureau
- **Tauri 2** : l'IPC est la frontière de confiance. Capabilities minimales par fenêtre, scopes de fichiers et de shell étroits, aucune URL distante dans les capabilities, CSP définie sans `data:` ni `blob:` dans `script-src`, isolation pattern pour les applications sensibles, validation côté Rust de toute entrée IPC.
- **Electron** : `contextIsolation` et `sandbox` actifs, `nodeIntegration` désactivé, `webSecurity` jamais désactivé, émetteur de chaque message IPC vérifié, navigation et nouvelles fenêtres limitées, pas de `shell.openExternal` sur une entrée non fiable, protocole personnalisé plutôt que `file://`, fuses inutiles coupées (`runAsNode`, `nodeCliInspect`).

## Infrastructure et conteneurs
Dockerfile qui tourne en root, `curl | sh`, image `latest`, secret dans `ENV` ou `ARG` (P1). Compose avec `privileged` ou port de base de données lié à `0.0.0.0`. Terraform avec ingress `0.0.0.0/0` sur un port d'administration ou bucket public. Services d'IA locaux (Ollama 11434, LM Studio 1234, LiteLLM 4000) ou bases de données exposés sans authentification dans la config de déploiement.

## Applications et agents d'IA : OWASP LLM Top 10 2026 et Agentic Top 10 2026
LLM :
- **LLM01 Injection de prompt** (directe, et indirecte par pages web, documents, mails, résultats d'outils) : le contenu externe est délimité comme donnée et ne peut pas déclencher d'outil sensible.
- **LLM02 Divulgation d'informations** : aucun secret ni donnée personnelle dans les prompts, les logs ou les réponses.
- **LLM03 Agence excessive** : outils minimaux, droits minimaux, confirmation humaine pour les actions destructrices ou payantes.
- **LLM04 Chaîne d'approvisionnement** : modèles, SDK et serveurs MCP épinglés et vérifiés.
- **LLM05 Empoisonnement** des données d'entraînement ou d'indexation : provenance contrôlée.
- **LLM06 Consommation illimitée** : `max_tokens`, délais, limites de débit et budget par utilisateur. Une route de chat publique sans authentification ni limite : P1.
- **LLM07 Désinformation** : une sortie de modèle n'est jamais la seule source d'une décision critique.
- **LLM08 Contexte caché exposé** : le prompt système ne contient ni secret ni règle d'autorisation (elle doit être appliquée par le code).
- **LLM09 Vecteurs et embeddings** : base vectorielle cloisonnée par locataire, filtre d'accès appliqué au moment de la recherche.
- **LLM10 Sortie mal traitée** : sortie échappée ou validée avant HTML, SQL, shell ou `eval`.

Agents (ASI01 à ASI10) :
- Objectif jamais modifiable par du contenu ingéré (détournement d'objectif). Arguments d'outils validés par schéma, liste blanche d'outils.
- Jetons propres à l'agent, éphémères, à portée réduite, jamais le jeton complet de l'utilisateur.
- Aucun `eval` ni `exec` de sortie de modèle hors bac à sable.
- Mémoire persistante : écritures filtrées, traçables et purgeables. Un contenu externe ne doit pas pouvoir y écrire.
- Limites de boucles, délais, coupe-circuit. Confirmations qui affichent l'action réelle, pas un résumé produit par le modèle.

Serveurs MCP et clés :
- Serveur MCP exposé en HTTP ou SSE : authentification obligatoire. Sans authentification avec des outils qui écrivent, exécutent, envoient ou paient (`exec`, `shell`, `sql`, `write`, `deploy`, `payment`, `email`) : P0. Sans outil dangereux : P2.
- Descriptions d'outils figées et relues (empoisonnement d'outil, « rug pull »), caractères invisibles interdits.
- Clés d'API d'IA uniquement côté serveur. Clé d'IA dans le bundle client : P0. Appel direct du navigateur vers un fournisseur d'IA avec une clé : P0.
