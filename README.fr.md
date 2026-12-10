<p align="center">
  <img src="https://sleepsteward.mach73.eu/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

<!-- Translation of README.md: keep it in step with it. Lead and summary: docs/brand.md (sections 3 and 5b). -->
<p align="center">
  <a href="README.md">English</a> |
  <a href="README.de.md">Deutsch</a> |
  <a href="README.es.md">Español</a> |
  <a href="README.fr.md">Français</a> |
  <a href="README.ja.md">日本語</a> |
  <a href="README.zh-Hans.md">简体中文</a>
</p>

Réglez finement la mise en veille de votre MacBook quand vous fermez le capot, branchez un écran
externe ou laissez tourner de longues tâches.

Votre Mac reste allumé pendant que des agents IA, des apps ou des commandes travaillent, ou aussi
longtemps que vous le choisissez, puis peut se mettre en veille quand tout est terminé. Fermer le
capot peut le mettre en veille, même avec un écran externe, et un Mac en veille peut passer en
hibernation pour préserver la batterie. Des règles et des protections (chaleur, secteur,
batterie) s'occupent du reste.

Une seule app pour ce qui en demande d'habitude plusieurs. Gratuite, avec toutes ses fonctions, et
elle le restera.

Nécessite macOS 14 Sonoma ou version ultérieure (puce Apple ou Intel).

Site web : <https://sleepsteward.mach73.eu/fr/>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://sleepsteward.mach73.eu/img/menu-settings-fr-dark.png">
  <img src="https://sleepsteward.mach73.eu/img/menu-settings-fr-light.png" width="440"
       alt="Le menu de Sleep Steward sous la barre des menus, puis sa fenêtre des réglages. Le menu indique ce qui garde le Mac allumé, par exemple Claude Code, puis Maintenir en éveil, Suspendre l'activité et Mettre en hibernation. Les réglages, onglet Général : le Mac se met en veille à la fermeture du capot, même avec un écran branché, puis passe en hibernation après 1 heure.">
</picture>
</p>

<p align="center">
  <a href="#installation">Installation</a> · <a href="docs/user-guide.md">Guide d'utilisation (en anglais)</a> ·
  <a href="#questions-et-réponses">Questions et réponses</a> ·
  <a href="#voter-pour-des-fonctions">Voter pour des fonctions</a> ·
  <a href="#licence">Licence</a>
</p>

## Installation

> **Téléchargements officiels** : uniquement les [versions publiées de ce dépôt](https://github.com/ChanOJ/SleepSteward/releases)
> et le [tap Sleep Steward](https://github.com/ChanOJ/homebrew-tap) pour Homebrew. Les deux sont
> signés et notarisés.

### Homebrew

Homebrew ne charge un cask venant d'un autre tap que le sien qu'une fois que vous lui faites
confiance :

```bash
brew trust --cask chanoj/tap/sleep-steward
```

```bash
brew install --cask chanoj/tap/sleep-steward
```

### Téléchargement

1. Téléchargez `SleepSteward-<version>.dmg` depuis la
   [dernière version publiée](https://github.com/ChanOJ/SleepSteward/releases/latest).
2. Facultatif : téléchargez le fichier `.sha256` qui l'accompagne et vérifiez le téléchargement :

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. Ouvrez le DMG et faites glisser **Sleep Steward** sur **Applications**. Éjectez le DMG.

Pour le compiler vous-même, voir [Build from source](docs/building.md) (en anglais).

### Premier lancement

1. Ouvrez Sleep Steward depuis le dossier Applications. Les versions publiées sont signées et
   notarisées, donc macOS les ouvre normalement ; pour une version compilée par vos soins, voir
   [Opening an unsigned build](docs/building.md#opening-an-unsigned-build) (en anglais).
2. [Autorisez le service en arrière-plan](#autoriser-le-service-en-arrière-plan).
3. Activez **Ouvrir avec la session** (onglet **Application**) : Sleep Steward n'agit que tant que
   l'app est ouverte.

### Autoriser le service en arrière-plan

Mettre le Mac en hibernation demande des droits d'administration : Sleep Steward installe donc un
petit service en arrière-plan, que macOS vous demande d'approuver.

1. Au premier lancement, Sleep Steward enregistre le service. La fenêtre des réglages affiche
   "En attente d'autorisation dans Réglages Système".
2. Cliquez sur **Ouvrir les Réglages Système…**, ou ouvrez **Réglages Système > Général >
   Ouverture et extensions** (**Ouverture** sous macOS 14).
3. Sous **Activité des apps en arrière-plan** (**Autoriser en arrière-plan** sur les versions
   plus anciennes de macOS), activez le bouton **Sleep Steward**, pour qu'il devienne bleu, et
   authentifiez-vous avec un compte d'administration :

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="docs/images/allow-background-service-dark.png">
     <img src="docs/images/allow-background-service-light.png" width="444"
          alt="Le bouton Sleep Steward à activer dans Réglages Système">
   </picture>

4. macOS peut alors quitter Sleep Steward : rouvrez-le depuis le dossier Applications. L'état se
   met à jour en quelques secondes.

## Fonctions

- **Capot et hibernation** : mise en veille à la fermeture du capot, même avec un écran externe,
  puis hibernation après un délai, avec d'autres réglages sur batterie.
- **Maintenir en éveil** : depuis la barre des menus, pour une durée choisie, jusqu'à une heure
  précise ou jusqu'à ce que vous l'arrêtiez.
- **Agents IA** : rester allumé pendant que Claude Code, Codex, Gemini CLI, Cursor et d'autres
  agents travaillent, grâce à leurs hooks.
- **Apps en activité** : rester allumé pendant que des apps ou des commandes choisies travaillent.
- **Règles** : décider selon l'adaptateur secteur, l'écran et l'heure.
- **Protections** : chaleur, secteur, durée et batterie surveillés tant que le capot est fermé.
- **Diagnostic** : un journal de veille, un rapport de veille, ce qui garde le Mac allumé, un bilan
  de santé.

Chaque réglage est décrit dans le [guide d'utilisation](docs/user-guide.md) (en anglais), avec la
[ligne de commande](docs/user-guide.md#command-line) et la
[désinstallation](docs/user-guide.md#uninstall). Organisation du code :
[docs/architecture.md](docs/architecture.md) ; pour contribuer, voir
[CONTRIBUTING.md](CONTRIBUTING.md) (en anglais).

## Questions et réponses

### Pourquoi mon MacBook ne se met-il pas en veille capot fermé avec un écran externe ?

Quand un MacBook est branché sur secteur et relié à un écran externe, macOS le maintient allumé
après la fermeture du capot (mode clamshell). Réglages Système ne propose aucune option pour
désactiver ce comportement. Sleep Steward peut mettre le Mac en veille dès que vous fermez le
capot.

### Comment garder mon Mac allumé capot fermé ?

Choisissez **Maintenir en éveil** dans le menu de Sleep Steward pour la durée voulue, ajoutez une
règle pour votre poste de travail, ou réglez **À la fermeture du capot** sur **Comme macOS**. Des
protections y mettent fin si le Mac chauffe beaucoup ou si la batterie est faible.

### Pourquoi la batterie de mon MacBook se vide-t-elle en veille ?

Un Mac en veille garde sa mémoire alimentée et se réveille de temps en temps pour le réseau et la
maintenance : la batterie se vide en quelques jours. En hibernation, la mémoire est enregistrée
sur le disque et le Mac ne consomme plus rien. Sur un Mac avec puce Apple, les délais de mise en
veille prolongée de `pmset` sont sans effet : Sleep Steward fait donc lui-même passer le Mac en
hibernation, après le délai de votre choix, de 5 minutes à 4 heures de veille, ou tout de suite
quand la batterie est faible.

### Comment garder mon Mac allumé pendant que Claude Code, Codex ou Cursor travaille ?

Activez **Rester en éveil pendant que les agents IA travaillent** dans les réglages. Sleep Steward
ajoute des hooks aux agents et garde le Mac allumé tant que l'un d'eux travaille, même capot
fermé, puis le laisse se mettre en veille quand tout est terminé. Des hooks existent pour Claude
Code, Codex, Gemini CLI, Antigravity, Cursor, GitHub Copilot CLI, Mistral Vibe et Kiro CLI.

### Puis-je utiliser `caffeinate` ou `pmset` à la place ?

Oui, ces deux commandes sont fournies avec macOS : `caffeinate` garde le Mac allumé pendant
qu'une commande s'exécute, et `pmset` modifie les réglages de veille de tout le système. Sleep
Steward le fait depuis la barre des menus, s'arrête de lui-même quand le travail est terminé, gère
le capot et l'hibernation, et rétablit les réglages qu'il a modifiés quand vous le désinstallez.

### Fonctionne-t-il sur MacBook Air, MacBook Pro et Mac de bureau ?

Oui, sur tout Mac avec puce Apple ou processeur Intel et macOS 14 Sonoma ou version ultérieure.
Un Mac mini, un iMac, un Mac Studio ou un Mac Pro n'a pas de capot : le maintien en éveil
fonctionne de la même façon, et un Mac en veille passe en hibernation après le délai de votre
choix.

D'autres réponses dans la [FAQ du site](https://sleepsteward.mach73.eu/fr/#faq).

## Voter pour des fonctions

Aidez à choisir la suite : votez pour les fonctions que vous utiliseriez dans
[Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop)
avec la flèche à côté de chacune (un compte GitHub est nécessaire). Il manque quelque chose ?
Proposez une nouvelle idée au même endroit, en anglais. Les problèmes et les bugs vont dans les
[Issues](https://github.com/ChanOJ/SleepSteward/issues) (en anglais) ; les problèmes de sécurité
dans un signalement privé ([SECURITY.md](SECURITY.md)). L'app renvoie vers la même page :
**À propos > Voter pour des fonctions**.

## Licence

MIT, voir [LICENSE](LICENSE).

La fonction de maintien en éveil pour les agents IA reprend des idées et des règles de
[clamshut](https://github.com/IshaanChamoli/clamshut) d'Ishaan Chamoli (MIT), et les mises à jour
utilisent [Sparkle](https://sparkle-project.org) (MIT) : voir
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
