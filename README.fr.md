<div align="center">

<img src="assets/logo.svg" width="128" height="128" alt="Logo Firefox-Zia">

# Firefox-Zia

**Firefox sous Windows 11 avec verre dépoli et onglets verticaux, livré comme un pack de personnalisation propre et auditable.**

[![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?style=flat-square)](#prérequis)
[![Firefox 161+](https://img.shields.io/badge/Firefox-161%2B%20Release-9caeff?style=flat-square&labelColor=121118)](#prérequis)
[![Sans droits admin](https://img.shields.io/badge/Droits%20admin-non%20requis-61b697?style=flat-square&labelColor=121118)](#installation)
[![Statut](https://img.shields.io/badge/Statut-alpha%20privée-a88afa?style=flat-square&labelColor=121118)](#limitations-connues)

[English](README.md) · **Français**

[Fonctionnalités](#fonctionnalités) · [Installation](#installation) · [Raccourcis](#raccourcis-clavier) · [Mises à jour](#mises-à-jour-sauvegarde-et-restauration) · [Confidentialité](#confidentialité-et-sécurité) · [Fonctionnement](#fonctionnement) · [Limitations](#limitations-connues)

</div>

---

## Présentation

Firefox-Zia donne à votre Firefox l'aspect d'un navigateur de type Zen : barre latérale en verre, onglets verticaux,
**Essentiels** affichés en cartes lumineuses, bulle de recherche centrale, lecteur flottant pour YouTube et couleurs
adaptées à chaque site. Il s'agit de simples fichiers texte appliqués à **une copie de votre Firefox officiel**.

- **Votre Firefox reste le vôtre.** L'installateur copie le Firefox officiel, signé par Mozilla, déjà présent sur votre PC,
  dans `%LOCALAPPDATA%\Firefox-Zia`, avec son propre profil. Votre Firefox habituel, ses profils, favoris, mots de passe,
  historique, autres navigateurs et réglage de navigateur par défaut ne sont jamais modifiés.
- **Aucun binaire Firefox dans ce dépôt.** On y trouve seulement de la configuration, du CSS, un petit script AutoConfig
  et des scripts PowerShell.
- **Aucun droit administrateur, aucune modification système**, et aucune protection de Windows ou de Firefox désactivée.
- **Réversible.** Chaque installation, mise à jour, restauration ou désinstallation sauvegarde d'abord, et refuse de toucher
  aux dossiers qu'elle n'a pas créés.

## Fonctionnalités

| Domaine | Ce que vous obtenez |
|---|---|
| **Apparence** | Barre latérale et barre d'outils en verre dépoli, fond Mica de Windows 11, palette froide, angles arrondis, halos doux, transitions fluides. Respecte la réduction des animations et les couleurs forcées. |
| **Onglets verticaux** | Onglets verticaux natifs de Firefox dans une carte de page arrondie ; un rail d'une colonne quand la barre est réduite. |
| **Essentiels** | Les onglets épinglés deviennent des cartes de verre en grille 2×2. Les Essentiels en veille restent transparents et se réveillent au clic, avec un indicateur de chargement. |
| **Bulle de recherche** | `Ctrl+T` ou `Ctrl+K` ouvre une bulle centrale listant vos onglets ouverts, avec leur icône et leur adresse. Choisir un onglet ouvert le sélectionne sans le dupliquer. Prend en charge les raccourcis `@ytb` et `@wiki` et votre moteur de recherche par défaut. |
| **Carte au survol** | Survolez un onglet vertical pour voir son titre, son adresse, une miniature en direct, et des boutons rapides : épingler, vue partagée, copier le lien. |
| **Nettoyage** | `↓ Nettoyer` ferme tous les autres onglets, en gardant l'onglet courant, les onglets épinglés et les Essentiels. Rouvrir un onglet fermé fonctionne toujours. |
| **Lecteur média** | Quand vous quittez une vidéo YouTube en cours de lecture, un lecteur persistant reste dans la barre latérale : lecture/pause, son, ±10 s, barre de progression, retour à l'onglet d'origine, halo aux couleurs de la pochette et anneau de progression. |
| **Couleurs par site** | Les bords d'onglets et la barre d'outils prennent la couleur du site (YouTube, Gmail, Instagram, Netflix, GitHub…) ou une couleur extraite de la page. Une ligne colorée indique la progression du chargement. |
| **Adresse compacte** | La barre d'outils affiche le domaine et le titre de la page dans une étiquette compacte ; l'adresse complète est à un clic. |

## Captures d'écran

> Les captures sont réalisées avec un **profil de test ne contenant que des sites fictifs**. Elles seront ajoutées dans
> `screenshots/` une fois prises avec ce profil.

| Fenêtre principale | Bulle de recherche | Rail réduit |
|---|---|---|
| *à venir* | *à venir* | *à venir* |

## Prérequis

- **Windows 11** (64 bits). Windows 10 n'a pas été testé ; le fond Mica nécessite Windows 11.
- **Firefox 161 ou plus récent, canal Release**, installé depuis [mozilla.org](https://www.mozilla.org/fr/firefox/).
  Testé avec **161.0.1** et **162.0** (voir [docs/TESTING.md](docs/TESTING.md)).
- **Windows PowerShell 5.1** (inclus dans Windows 11).
- Environ 1 Go d'espace disque libre.

## Installation

1. Téléchargez la dernière version, ou clonez ce dépôt, et extrayez-le dans un dossier de votre choix.
2. Double-cliquez sur **`Install.cmd`**.
   - L'installateur vérifie les prérequis, contrôle la signature Mozilla de Firefox, copie celui-ci, installe la
     personnalisation, crée un raccourci **Firefox Zia** dans le menu Démarrer et lance une auto-vérification.
3. Lancez **Firefox Zia** depuis le menu Démarrer, ou double-cliquez sur **`Launch.cmd`**.

Vous voulez aussi un raccourci sur le Bureau ? Lancez `scripts\install.ps1 -DesktopShortcut` depuis PowerShell.

Votre Firefox habituel n'est pas modifié. Firefox-Zia a son propre profil : vos favoris et mots de passe restent séparés.
Connectez-vous aux sites que vous voulez dans Firefox-Zia séparément, si vous le souhaitez.

## Raccourcis clavier

| Raccourci | Action |
|---|---|
| `Ctrl+T` | Ouvrir la bulle de recherche pour un **nouvel onglet** |
| `Ctrl+K` | Ouvrir la bulle de recherche pour l'**onglet courant** |
| `↑` / `↓`, `Entrée`, `Échap` | Naviguer dans les suggestions, ouvrir, fermer la bulle |
| `Ctrl+N` | Dupliquer l'onglet courant |
| `Ctrl+W` sur un onglet épinglé | Mettre l'Essentiel en veille (il reste en place) au lieu de le fermer |

Raccourcis de recherche dans la bulle : `@ytb <termes>` (YouTube), `@wiki <termes>` (Wikipédia). Les mots-clés des
moteurs de recherche de Firefox fonctionnent aussi. Les raccourcis se modifient dans *Paramètres ▸ Raccourcis clavier* de Firefox.

## Mises à jour, sauvegarde et restauration

| Tâche | Commande |
|---|---|
| Mettre à jour la personnalisation (après avoir récupéré une nouvelle version) | `Update.cmd` (ou `Update.cmd -Pull` pour récupérer avec Git d'abord) |
| Mettre à jour Firefox lui-même | Le programme de mise à jour de Firefox : *Menu ▸ Aide ▸ À propos de Firefox*. Firefox-Zia ne le désactive jamais. |
| Sauvegarder la personnalisation | `Backup.cmd` (ajoutez `-IncludeProfileData` pour inclure tout le profil Firefox-Zia) |
| Lister et restaurer les sauvegardes | `Restore.cmd -List`, puis `Restore.cmd -Backup <nom>` |
| Démarrer le navigateur | `Launch.cmd` |
| Retirer Firefox-Zia | `Uninstall.cmd` (conserve votre profil et vos sauvegardes) ou `Uninstall.cmd -RemoveProfile` |
| Vérifier une installation | `scripts\verify.ps1` |

Les sauvegardes sont stockées dans `%LOCALAPPDATA%\Firefox-Zia\backups` et ne quittent jamais votre ordinateur.

## Confidentialité et sécurité

- **Aucune donnée personnelle n'est livrée.** Ni profil, ni favoris, ni historique, ni cookies, ni mots de passe, ni sessions,
  ni données d'extensions, ni réglages personnels ne figurent dans ce dépôt ou dans ses versions. Un analyseur de confidentialité
  s'exécute à chaque modification.
- **Usage réseau limité et documenté.** La personnalisation charge seulement les pochettes YouTube pour le lecteur et utilise
  les suggestions de recherche de Firefox. Voir [docs/NETWORK.md](docs/NETWORK.md).
- **Fonctions locales.** L'extraction des couleurs et les miniatures d'onglets sont calculées en mémoire, jamais enregistrées ni envoyées.
- **Audit disponible.** [docs/SECURITY-AUDIT.md](docs/SECURITY-AUDIT.md) liste chaque constat, les correctifs appliqués et les risques restants.
- **Signalement privé.** Voir [SECURITY.md](SECURITY.md).

## Fonctionnement

```
%LOCALAPPDATA%\Firefox-Zia\
├── app\      copie de votre Firefox officiel + script AutoConfig et aide YouTube
├── profile\  profil propre : user.js, chrome\userChrome.css, userContent.css
└── backups\  sauvegardes locales
```

Firefox-Zia charge un petit script privilégié (AutoConfig) dans cette copie uniquement. Le script n'est actif que dans les profils
où `local.zia.enabled` vaut `true`, ce que l'installateur ne règle que dans le profil Firefox-Zia.
Détails : [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Vos réglages personnels : [docs/CUSTOMIZATION.md](docs/CUSTOMIZATION.md)
(`config/user-overrides.js`, ignoré par Git).

## Tests

Des vérifications automatiques tournent à chaque envoi : analyse statique PowerShell (PSScriptAnalyzer), tests unitaires (Pester),
syntaxe JavaScript et CSS, analyse de confidentialité, détection de secrets (gitleaks), analyse des workflows (actionlint) et
test d'intégration de l'installateur. La campagne de tests fonctionnels (interface, cycle de vie, comparaison visuelle) et ses
résultats bruts sont décrits dans [docs/TESTING.md](docs/TESTING.md).

## Limitations connues

- **Script privilégié non signé.** Le script AutoConfig s'exécute avec les privilèges du navigateur, et le bac à sable d'AutoConfig
  est désactivé pour cette copie (`general.config.sandbox_enabled=false`), car l'interface en a besoin. Lisez le code avant d'installer.
- **Windows uniquement**, avec PowerShell 5.1 pour l'installateur.
- **Le fond Mica nécessite Windows 11.**
- **Mises à jour de Firefox** : le programme de mise à jour de Mozilla remplace les binaires de la copie. Si une mise à jour majeure
  de Firefox casse l'apparence, lancez `Update.cmd` et signalez la version dans un ticket.
- **Les raccourcis fixes de l'Essentiel** (sites définis dans `profile\chrome\zia-essentiels.json`) sont désactivés par défaut ;
  la fonction Essentiels elle-même repose sur les cartes d'onglets épinglés.
- **Ce n'est pas une version de Zen Browser ni de Zia.** C'est une adaptation indépendante et non officielle, inspirée de ces projets.
- **Pré-version.** Seuls les scénarios décrits dans [docs/TESTING.md](docs/TESTING.md) sont vérifiés.

## Crédits, marques et licence

Firefox-Zia est une personnalisation **non officielle**. Elle n'est pas affiliée à Mozilla, à Zen Browser ni aux auteurs de Zia,
et n'est ni maintenue ni approuvée par eux. *Firefox* est une marque de la Mozilla Foundation ; son nom sert uniquement à
décrire la compatibilité. Voir [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) pour les projets en amont et les extensions optionnelles.

**Licence :** aucune licence n'a encore été choisie pour le code original ; tous les droits sont donc réservés. Voir
[docs/LICENSING.md](docs/LICENSING.md). Le dépôt est privé ; un dépôt privé n'accorde à personne le droit de redistribuer le code.

## Contribuer

Lisez [CONTRIBUTING.md](CONTRIBUTING.md). N'incluez jamais de données personnelles, de captures de navigation privée ni
d'informations de compte dans un ticket ou une demande de fusion.
