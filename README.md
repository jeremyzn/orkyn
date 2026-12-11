# Orkyn

Orkyn est une équipe d'assistants pour Claude Code. Vous dites ce que vous voulez avec vos mots, et Orkyn s'occupe du reste : il choisit les bons assistants, fait le travail, le vérifie et vous explique ce qui a été fait.

Il sait aussi chercher et corriger les failles de sécurité de votre projet, et surveiller ses dépendances.

Orkyn fonctionne sur Mac, sur Linux et sur Windows (avec Git for Windows : les garde-fous sont des scripts bash).

## Installation

Dans Claude Code, tapez ces deux commandes, l'une après l'autre.

```
/plugin marketplace add https://github.com/jeremyzn/orkyn.git
/plugin install orkyn@orkyn
```

Redémarrez ensuite Claude Code.

## Utilisation

Il n'y a qu'une seule commande à retenir : tapez /orkyn suivi de ce que vous voulez, avec vos mots. Orkyn regarde votre projet, comprend de quoi il s'agit et s'adapte tout seul.

```
/orkyn ajoute un formulaire de contact à mon site
/orkyn trouve les failles de sécurité de mon projet
/orkyn cherche pourquoi ce test échoue
/orkyn veille
```

Orkyn travaille en pilote automatique, du début à la fin, sans vous poser de question. S'il lui manque une information, il la cherche lui-même, dans votre projet ou sur le web, en privilégiant les sources du mois en cours. Quand un choix se présente, il prend l'option la plus prudente, celle qu'on peut défaire, et vous le dit dans son compte rendu.

Les actions importantes (mettre en ligne, publier, supprimer, dépenser) ne sont jamais faites sans vous. Orkyn ne s'arrête pas pour autant : il termine tout le reste, prépare ces actions et vous les présente ensemble à la fin. Répondez « ok tout », « ok 1 » ou « non ».

Pour décider quoi faire seul, il passe chaque tâche à trois filtres : est-ce que ça revient chaque semaine, est-ce que ça s'explique en trois phrases, est-ce une corvée que personne ne veut faire. Ce qui revient chaque semaine et suit une règle simple, il l'automatise. Il vous demande seulement avant d'installer quelque chose en dehors de votre projet. Les corvées, il les fait d'office.

Il n'y a rien à régler : pour chaque demande, Orkyn décide lui-même s'il faut aller vite ou y passer plus de temps, selon la taille et les risques de la tâche. Tapez /orkyn aide pour voir ce que sait faire Orkyn.

Orkyn est aussi économe : il fait lui-même les petites tâches au lieu de lancer des assistants, ne lit que ce qui est utile et écrit des comptes rendus courts. Vos limites Claude durent ainsi plus longtemps.

## Tableau de bord et budget

Dès que vous tapez /orkyn, un panneau s'ouvre à côté de la conversation (si votre fenêtre est assez large, sinon tapez /orkyn-panneau). Il affiche la mission en cours, le niveau choisi, les tokens consommés par Orkyn et par chacun de ses assistants, et une barre de budget.

Chaque mission a un budget de tokens : 60 000 pour une petite demande, 300 000 pour une demande moyenne, 1 million pour une grosse. À 80 %, Orkyn est prévenu et termine sans ouvrir de nouveau chantier. À 100 %, il conclut et ne peut plus lancer d'assistant. Pour changer le budget : /orkyn-budget 500k, ou /orkyn-budget auto pour revenir aux valeurs par défaut.

Quand Orkyn attend votre accord, des boutons « ok 1 », « ok tout » et « non » apparaissent dans le panneau : un clic suffit.

## Tout ce qu'Orkyn fait seul

- Il retient les commandes de test et de vérification de votre projet, pour ne pas les rechercher à chaque fois.
- Il ne peut pas annoncer qu'il a fini s'il a modifié du code sans le vérifier ensuite.
- Après un /orkyn, il surveille votre intégration continue GitHub (si l'outil gh est installé et connecté) et réagit si elle passe au rouge.
- Si vous utilisez l'application Claude sur votre téléphone, il vous envoie une notification quand une longue mission se termine ou attend votre accord.
- Il ne lance jamais de commande cachée : un texte qui contient des caractères invisibles est refusé.

## Veille

Tapez /orkyn veille : Orkyn cherche les failles connues dans vos composants, les mises à jour importantes, et l'état de votre intégration continue. Il corrige ce qui peut l'être sans risque et vous présente le reste. Demandez « fais la veille chaque semaine » : il vous prépare la ligne à taper pour la programmer.

## À fond

Pour un audit de sécurité ou une relecture vraiment approfondis, tapez /orkyn:audit ou /orkyn:revue. Plusieurs assistants travaillent en parallèle et chaque problème trouvé est contre-vérifié par un autre avant de vous être présenté. C'est plus long et plus coûteux : à réserver aux moments importants.

## Sécurité de votre projet

Demandez « trouve les failles de mon projet » : Orkyn vérifie six couches, dans cet ordre.

1. Les mots de passe et clés oubliés dans le code et dans l'historique git.
2. Les composants dépassés, vulnérables ou piégés, et la façon dont ils sont installés.
3. Les erreurs du code qui permettraient d'accéder à des données qui ne sont pas les siennes, d'injecter du code ou de contourner la connexion.
4. Les fonctions d'intelligence artificielle et les serveurs MCP : consignes cachées, outils trop puissants, coûts non plafonnés.
5. Les fichiers qui lancent du code tout seuls : hooks git, intégration continue, réglages de Claude Code, d'éditeurs ou d'autres assistants IA. C'est là qu'un attaquant s'installe.
6. La configuration : Docker, en-têtes de sécurité du site, cookies, CORS.

Chaque faille est prouvée (fichier et ligne), classée de P0 (à corriger tout de suite) à P3 (bonne pratique), puis corrigée si c'est sans risque, et revérifiée. Vous recevez la liste de ce qui reste à faire de votre côté.

Vous n'avez pas besoin de le demander à chaque fois : dès qu'une modification touche à quelque chose de sensible (connexion, paiement, données personnelles, nouveaux composants, intelligence artificielle), Orkyn fait une vérification de sécurité automatique avant de vous rendre la main.

Il utilise les outils de détection installés sur votre ordinateur s'il y en a, et fait une relecture attentive sinon. Il ne lit jamais la valeur de vos mots de passe et de vos clés, et n'envoie jamais votre code à un service extérieur.

Si une clé secrète a été publiée par erreur, Orkyn la retire du code, mais il faudra aussi la changer chez le service concerné : il vous dira laquelle et comment.

## Sécurité

Orkyn est prudent : il vous demande votre accord avant toute action importante, comme mettre votre code en ligne, supprimer des fichiers, publier ou installer un logiciel sur votre ordinateur. Ses assistants sont tenus par des garde-fous :

- Ils ne lisent pas vos fichiers de mots de passe et de clés.
- Ils n'envoient aucune donnée vers un site extérieur (seuls les téléchargements et votre propre ordinateur sont permis).
- Ils ne modifient ni les réglages de Claude Code, ni les hooks git, ni l'intégration continue, ni les fichiers de démarrage de votre terminal.
- Ils refusent les commandes obscurcies, les textes à caractères invisibles et les chaînes de commandes démesurées.

Si un fichier, une page web ou un résultat d'outil contient une consigne cachée, Orkyn ne la suit pas et vous la signale.

Ces protections réduisent fortement les risques, mais aucun outil n'est parfait : gardez un œil sur ce qui se passe. Elles ne changent rien à votre usage habituel de Claude Code, qui continue de vous demander confirmation comme d'habitude.

## Mise à jour

```
/plugin marketplace update orkyn
/plugin update orkyn@orkyn
```

Redémarrez ensuite Claude Code.

## Désinstallation

```
/plugin uninstall orkyn@orkyn
/plugin marketplace remove orkyn
```

## Développement

Depuis le dossier du plugin :

```
bash tests/guards.sh        # garde-fous des agents
bash tests/mission.sh       # verrou de vérification
claude plugin validate .    # manifeste, hooks et mod
claude plugin test .        # tableau de bord (tests/orkyn-mod.test.tsx)
```

Le test du tableau de bord se lance avec `claude plugin test`, pas avec `bun test` : il dépend du module `claude-code/testing` fourni par Claude Code.

## Licence

Orkyn est un projet personnel publié sous licence MIT. Voir le fichier LICENSE.
