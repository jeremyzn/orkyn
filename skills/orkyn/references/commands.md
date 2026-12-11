# Sous-commandes textuelles

Ces sous-commandes sont des arguments du skill `/orkyn`. Ce ne sont pas des commandes CLI natives de Claude Code.

## help

Affiche ceci (adapté, concis) :

```
Orkyn 2.0, orchestration multi-agents (plugin Claude Code)

Une seule commande : /orkyn suivi de ce que vous voulez, avec vos mots.

  /orkyn ajoute la connexion avec Google        Code, bug, fonctionnalité, question
  /orkyn trouve les failles de mon projet       Audit de sécurité et corrections
  /orkyn veille                                 Failles, mises à jour, CI
  /orkyn:audit  /orkyn:revue                    À fond : plusieurs agents, chaque problème vérifié
  /orkyn-panneau  /orkyn-budget 500k            Tableau de bord, limite de tokens facultative (off pour la retirer)
  /orkyn état                                   Équipe, mémoire, projet détecté
  /orkyn aide                                   Cette aide

Pilote automatique : aucune question pendant le travail. Les actions importantes
(mettre en ligne, publier, supprimer, dépenser) sont préparées et regroupées à la fin
pour votre accord.
Sécurité : passe automatique à chaque changement sensible, audit en six couches
(secrets, dépendances, code, IA et MCP, persistance et CI, configuration)
Garde-fous : ni secret lu, ni donnée envoyée dehors, ni hook ou CI modifiés par un assistant
Niveau : léger, standard ou approfondi, choisi automatiquement pour chaque mission
Sobriété : le moins d'agents et de tokens possible, compteur par mission, aucune limite sauf si vous en fixez une
Automatique : carte du projet en cache, pas de fin sans vérification, CI surveillée, notification de fin
Natif : /agents (gérer les agents) · /tasks (agents en cours) · /memory
```

## status

À partir du contexte injecté (n'invente rien de plus) :

- Agent Teams : activées ou non. Si non, indique comment les activer (voir `agent-teams.md`) sans modifier les réglages.
- Agents Orkyn installés.
- Mémoire : quels agents ont une mémoire pour ce projet ou au niveau utilisateur, et sa taille (politique : `memory-policy.md`). Si l'utilisateur le demande, résume le contenu en lisant les `MEMORY.md`.
- Contexte projet : dépôt git, branche, fichiers modifiés, stack détectée, outils présents (et scanners de sécurité manquants utiles pour cette stack).
- Agents en cours : renvoie vers `/tasks`. Tu ne connais que les agents lancés dans **cette** session.

## agents

Construis le tableau depuis le contexte injecté (agents, modèles) et `agent-selection.md` (rôle, accès en écriture). Lis les fichiers d'agent (dossier `agents/` du plugin, chemin dans le contexte injecté ou sous `~/.claude/plugins/cache/orkyn/`) seulement si l'utilisateur demande les skills ou la mémoire d'un agent : le frontmatter fait foi. Colonnes : agent, rôle (1 ligne), modèle, écriture (oui/non). Pour `orkyn-security`, rappelle : lecture seule, n'installe aucun scanner, ne lit jamais la valeur d'un secret. Pour ajouter un agent, renvoie à `agent-selection.md` (section « Ajouter un spécialiste »).
