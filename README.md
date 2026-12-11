<div align="center">

<img src=".claude-plugin/icon.png" alt="Logo Orkyn" width="120">

# Orkyn

**Une équipe d'assistants pour Claude Code, une seule commande.**<br>
Vous dites ce que vous voulez avec vos mots. Orkyn choisit les bons assistants, fait le travail, le vérifie et vous explique ce qui a été fait.

[![Version](https://img.shields.io/badge/version-2.1.0-6c47ff)](.claude-plugin/plugin.json)
[![Licence Apache 2.0](https://img.shields.io/badge/licence-Apache%202.0-blue)](LICENSE)
[![Claude Code](https://img.shields.io/badge/Claude%20Code-%E2%89%A5%202.1.323-d97757)](https://code.claude.com)

[Installation](#installation) · [Utilisation](#utilisation) · [Sécurité](#sécurité) · [Ce qu'Orkyn lance et contacte](#ce-quorkyn-lance-envoie-et-contacte) · [Licence](#licence)

</div>

## Pour qui

Pour toute personne qui utilise Claude Code et veut confier une tâche complète (coder, déboguer, auditer la sécurité, surveiller ses dépendances) sans piloter chaque étape. Orkyn fonctionne sur Mac, Linux et Windows (avec Git for Windows, car les garde-fous sont des scripts bash).

## Installation

Dans Claude Code, tapez ces deux commandes l'une après l'autre, puis redémarrez Claude Code.

```
/plugin marketplace add https://github.com/jeremyzn/orkyn.git
/plugin install orkyn@orkyn
```

## Utilisation

Une seule commande à retenir : `/orkyn` suivi de ce que vous voulez.

```
/orkyn ajoute un formulaire de contact à mon site
/orkyn trouve les failles de sécurité de mon projet
/orkyn cherche pourquoi ce test échoue
/orkyn veille
```

| Commande | Ce qu'elle fait |
| --- | --- |
| `/orkyn <demande>` | Mission complète en pilote automatique |
| `/orkyn veille` | Failles connues, mises à jour importantes, état de l'intégration continue |
| `/orkyn aide` | Ce que sait faire Orkyn |
| `/orkyn:audit` | Audit de sécurité approfondi, chaque faille contre-vérifiée (long et coûteux) |
| `/orkyn:revue` | Relecture approfondie d'un changement sous trois angles (long et coûteux) |
| `/orkyn-budget 500k` | Fixe une limite stricte de tokens par mission, `off` pour la retirer |
| `/orkyn-panneau` | Ouvre le tableau de bord si la fenêtre est étroite |

### Comment il travaille

- **En autonomie.** Il va du début à la fin sans poser de question. S'il lui manque une information, il la cherche dans votre projet ou sur le web, en privilégiant les sources du mois en cours. Face à un choix, il prend l'option la plus prudente, celle qu'on peut défaire, et le dit dans son compte rendu.
- **Jamais sans vous pour l'important.** Mettre en ligne, publier, supprimer ou dépenser : il termine tout le reste, prépare ces actions et vous les présente ensemble à la fin. Répondez « ok tout », « ok 1 » ou « non ».
- **Sans réglage.** Pour chaque demande, il décide seul s'il faut aller vite ou approfondir, selon la taille et les risques.
- **Économe.** Il fait lui-même les petites tâches au lieu de lancer des assistants, ne lit que l'utile et écrit des comptes rendus courts. Vos limites Claude durent plus longtemps.
- **Vérifié.** Il ne peut pas annoncer qu'il a fini s'il a modifié du code sans le vérifier ensuite.

Pour décider quoi automatiser, il passe chaque tâche à trois filtres : revient-elle chaque semaine, s'explique-t-elle en trois phrases, est-ce une corvée que personne ne veut faire. Il vous demande seulement avant d'installer quelque chose en dehors de votre projet.

## Tableau de bord et tokens

Dès que vous tapez `/orkyn`, un panneau s'ouvre à côté de la conversation. Il affiche la mission en cours, le niveau choisi et les tokens consommés par Orkyn et par chacun de ses assistants. Quand Orkyn attend votre accord, des boutons « ok 1 », « ok tout » et « non » y apparaissent, avec l'action complète à côté.

Il n'y a **aucune limite par défaut** : une mission n'est jamais coupée en plein travail. Vos vraies limites sont celles de votre abonnement Claude, visibles avec `/usage`. Le panneau compare simplement la mission à une taille habituelle (60 000 tokens pour une petite demande, 300 000 pour une moyenne, 1 million pour une grosse) et Orkyn reçoit un seul rappel, sans blocage, s'il dépasse le double.

Pour une limite stricte, tapez `/orkyn-budget 500k` : à 80 %, Orkyn termine sans ouvrir de nouveau chantier, à 100 % il conclut et ne lance plus d'assistant. `/orkyn-budget off` retire la limite.

## Ce qu'Orkyn fait seul

- Il retient les commandes de test et de vérification de votre projet.
- Après un `/orkyn`, il surveille votre intégration continue GitHub et réagit si elle passe au rouge.
- Si vous utilisez l'application Claude sur votre téléphone, il vous prévient quand une longue mission se termine ou attend votre accord.
- Avec `/orkyn veille`, il corrige ce qui peut l'être sans risque et vous présente le reste. Demandez « fais la veille chaque semaine » et il prépare la ligne à taper pour la programmer.

## Sécurité

### Audit de votre projet

Demandez « trouve les failles de mon projet » : Orkyn vérifie six couches, dans cet ordre.

1. Les mots de passe et clés oubliés dans le code et dans l'historique git.
2. Les composants dépassés, vulnérables ou piégés, et la façon dont ils sont installés.
3. Les erreurs du code qui donnent accès aux données d'autrui, permettent d'injecter du code ou de contourner la connexion.
4. Les fonctions d'intelligence artificielle et les serveurs MCP : consignes cachées, outils trop puissants, coûts non plafonnés.
5. Les fichiers qui lancent du code tout seuls : hooks git, intégration continue, réglages de Claude Code, d'éditeurs ou d'autres assistants IA.
6. La configuration : Docker, en-têtes de sécurité du site, cookies, CORS.

Chaque faille est prouvée (fichier et ligne), classée de P0 (à corriger tout de suite) à P3 (bonne pratique), corrigée si c'est sans risque, puis revérifiée. Dès qu'une modification touche à quelque chose de sensible (connexion, paiement, données personnelles, nouveaux composants, IA), Orkyn fait aussi une vérification automatique avant de vous rendre la main.

Il utilise les outils de détection présents sur votre ordinateur s'il y en a, et fait une relecture attentive sinon. Si une clé secrète a été publiée par erreur, il la retire du code et vous dit chez quel service la changer.

### Garde-fous des assistants

- Ils ne lisent pas vos fichiers de mots de passe et de clés.
- Ils n'envoient aucune donnée vers un site extérieur. Seuls les téléchargements simples sont permis.
- Ils ne modifient ni les réglages de Claude Code, ni les hooks git, ni l'intégration continue, ni les fichiers de démarrage de votre terminal.
- Ils refusent les commandes obscurcies, les textes à caractères invisibles et les chaînes de commandes démesurées.
- Une consigne cachée dans un fichier, une page web ou un résultat d'outil n'est jamais suivie et vous est signalée.

Ces protections réduisent fortement les risques, mais aucun outil n'est parfait : gardez un œil sur ce qui se passe. Elles ne changent rien aux confirmations habituelles de Claude Code.

### Aller plus loin avec le sandbox de Claude Code

Claude Code sait isoler les commandes dans un bac à sable, mais un plugin ne peut pas l'activer à votre place. Pour l'activer sur tous vos projets, ajoutez ceci à `~/.claude/settings.json` :

```json
{
  "sandbox": { "enabled": true }
}
```

Le sandbox isole les commandes du terminal. Les garde-fous d'Orkyn continuent de protéger la lecture et l'écriture de fichiers, que le sandbox ne couvre pas. Orkyn vous signale dans ses audits si le sandbox n'est pas activé. Réglages détaillés : [documentation du sandbox](https://code.claude.com/docs/en/sandbox).

## Ce qu'Orkyn lance, envoie et contacte

Par transparence, voici tout ce que le plugin exécute sur votre machine.

| Élément | Quand | Ce qu'il fait |
| --- | --- | --- |
| `scripts/guard.sh` | Avant chaque lecture, écriture ou commande | Applique les garde-fous ci-dessus, peut refuser l'action |
| `scripts/mission.sh` | À chaque message, après une modification ou une commande, à la fin d'une réponse | Suit la mission en cours et le verrou de vérification |
| `scripts/ci-watch.sh` | Après un `/orkyn` | Interroge l'intégration continue GitHub via l'outil `gh`, s'il est installé et connecté |
| `scripts/context.sh` | Au lancement de `/orkyn` | Décrit le projet au coordinateur (dossiers, outils présents, état git) et regarde dans les réglages de Claude Code si le sandbox est activé, sans rien modifier |
| `hooks/orkyn-mod.tsx` | Dans l'interface de Claude Code | Affiche le tableau de bord |

- **Réseau.** Le plugin lui-même ne contacte que `api.github.com`, et seulement par l'outil `gh` déjà connecté sur votre machine. Les recherches web des assistants passent par les outils de Claude Code.
- **Données.** L'état des missions est stocké localement, dans le dossier de données du plugin fourni par Claude Code. Orkyn n'envoie jamais votre code à un service extérieur et n'a ni télémétrie ni compte.

## Mise à jour et désinstallation

```
/plugin marketplace update orkyn
/plugin update orkyn@orkyn
```

```
/plugin uninstall orkyn@orkyn
/plugin marketplace remove orkyn
```

Redémarrez Claude Code après une mise à jour.

## Développement

Depuis le dossier du plugin :

```
bash tests/guards.sh        # garde-fous des agents
bash tests/mission.sh       # verrou de vérification
claude plugin validate .    # manifeste, hooks et mod
claude plugin test .        # tableau de bord (tests/orkyn-mod.test.tsx)
```

Le test du tableau de bord se lance avec `claude plugin test` et non `bun test`, car il dépend du module `claude-code/testing` fourni par Claude Code. Les détails techniques sont dans [docs/TECHNIQUE.md](docs/TECHNIQUE.md).

## Licence

Orkyn est un projet personnel publié sous [licence Apache 2.0](LICENSE). Vous pouvez l'utiliser, le modifier et le redistribuer, y compris dans un cadre commercial, en gardant les mentions de copyright et le fichier [NOTICE](NOTICE). La licence inclut une autorisation explicite sur les brevets. Le nom et le logo Orkyn ne sont pas couverts : un fork doit porter un autre nom.
