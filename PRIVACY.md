# Privacy

*[Français plus bas](#confidentialité)*

## English

### What Firefox-Zia does with your data

Firefox-Zia is a set of local files: a privileged script, two style sheets,
preferences and keyboard shortcuts. They change how Firefox looks and behaves.
They **store nothing and send nothing** beyond the requests listed below.

| Feature | Data used | Stored? | Sent? |
|---|---|---|---|
| Site colours, hover previews | A tiny, low-resolution rendering of the visible page and tab thumbnails | No, kept in memory only | No |
| Compact address display, tab cards | Current URL host and page title | No | No |
| Search bubble (Ctrl+T / Ctrl+K) | What you type | The last 20 searches are kept **in memory only** for the open window, never in private windows, and forgotten when the window closes | Search suggestions go to **your** search engine, exactly as with the Firefox address bar, and only if suggestions are enabled. URLs, IP addresses and paths are never sent for suggestions |
| YouTube mini-player | The YouTube tab's playback state and artwork | No | The artwork image is downloaded from YouTube's image servers without cookies or referrer |
| "Copy link" button | The tab's address | Your clipboard, only when you click | No |
| Essentials tiles (optional) | Your own `zia-essentiels.json`, if you create one | In your Firefox-Zia profile only | Only when you click a tile |

There is no telemetry, analytics, crash reporting, account or remote
configuration in Firefox-Zia. Firefox's own data collection (Mozilla telemetry,
updates, Safe Browsing and so on) is unchanged and controlled in Firefox
**Settings → Privacy & Security**.

Your browsing data (history, bookmarks, passwords, cookies) lives in the
Firefox-Zia profile on your computer. Firefox-Zia's scripts never read or copy
it. The exception is `Backup.cmd -IncludeProfileData`, which you run yourself
and which writes a zip **on your computer only**.

Your usual Firefox profile is never opened, read or modified.

### What is never in this repository

- Firefox profile data: history, bookmarks, cookies, logins, keys,
  certificates, sessions, `prefs.js`, form history, extension data.
- Window layout, personal favourite sites (Essentials list), backups,
  personal overrides (`config/user-overrides.js`).
- Usernames, local folder paths, e-mail addresses, API keys or other secrets.
- Screenshots of real browsing sessions.

`.gitignore` blocks these file types as a safety net.

### Tests and screenshots

Automated tests and documentation screenshots use **throw-away test profiles**
with **fictitious or public data only**: public websites, made-up titles and
local test pages. They never use your real profile. The window-capture helper
(`tests/tools/Capture-Window.ps1`) captures only the window of the test browser
process it is given, and writes the image locally.

### When you open an issue

Please do **not** paste:

- screenshots showing your tabs, history, accounts or notifications;
- files from your profile (`prefs.js`, `sessionstore*`, `*.sqlite`, `logins.json`…);
- full local paths that contain your Windows username, or e-mail addresses.

Use a fresh test profile or crop and blur screenshots. Paste only the lines of
an error message that matter. For security problems, see
[SECURITY.md](SECURITY.md).

---

## Confidentialité

### Ce que Firefox-Zia fait de vos données

Firefox-Zia est un ensemble de fichiers locaux : un script privilégié, deux
feuilles de style, des préférences et des raccourcis clavier. Ils modifient
l'apparence et le comportement de Firefox. Ils **n'enregistrent rien et
n'envoient rien**, à l'exception des requêtes listées ci-dessous.

| Fonction | Données utilisées | Enregistrées ? | Envoyées ? |
|---|---|---|---|
| Couleurs du site, aperçus au survol | Un minuscule rendu basse résolution de la page visible et des miniatures d'onglets | Non, uniquement en mémoire | Non |
| Adresse compacte, cartes d'onglet | Domaine et titre de la page | Non | Non |
| Bulle de recherche (Ctrl+T / Ctrl+K) | Ce que vous tapez | Les 20 dernières recherches restent **en mémoire uniquement**, pour la fenêtre ouverte. Jamais en navigation privée, oubliées à la fermeture | Les suggestions sont demandées à **votre** moteur de recherche, exactement comme dans la barre d'adresse de Firefox, et seulement si les suggestions sont activées. Les adresses, IP et chemins ne sont jamais envoyés |
| Mini-lecteur YouTube | État de lecture et vignette de l'onglet YouTube | Non | La vignette est téléchargée depuis les serveurs d'images de YouTube, sans cookies ni référent |
| Bouton « Copier le lien » | Adresse de l'onglet | Presse-papiers, seulement au clic | Non |
| Tuiles Essentiels (facultatif) | Votre propre `zia-essentiels.json`, si vous en créez un | Dans votre profil Firefox-Zia uniquement | Seulement quand vous cliquez sur une tuile |

Firefox-Zia ne contient ni télémétrie, ni statistiques, ni rapport de plantage,
ni compte, ni configuration à distance. La collecte de données propre à Firefox
(télémétrie Mozilla, mises à jour, Safe Browsing…) est inchangée et se règle
dans **Paramètres → Vie privée et sécurité**.

Vos données de navigation (historique, marque-pages, mots de passe, cookies)
restent dans le profil Firefox-Zia, sur votre ordinateur. Les scripts de
Firefox-Zia ne les lisent ni ne les copient. Seule exception :
`Backup.cmd -IncludeProfileData`, que vous lancez vous-même, crée une archive
zip **sur votre ordinateur uniquement**.

Votre profil Firefox habituel n'est jamais ouvert, lu ni modifié.

### Ce qui n'est jamais dans ce dépôt

- Les données de profil Firefox : historique, marque-pages, cookies,
  identifiants, clés, certificats, sessions, `prefs.js`, historique de
  formulaires, données d'extensions.
- La disposition des fenêtres, la liste personnelle des Essentiels, les
  sauvegardes, les réglages personnels (`config/user-overrides.js`).
- Noms d'utilisateur, chemins locaux, adresses e-mail, clés d'API ou autres
  secrets.
- Des captures d'écran de vraies sessions de navigation.

Le fichier `.gitignore` bloque aussi ces types de fichiers, par précaution.

### Tests et captures d'écran

Les tests automatisés et les captures de la documentation utilisent des
**profils de test jetables**, avec **uniquement des données fictives ou
publiques** : sites publics, titres inventés, pages de test locales. Ils
n'utilisent jamais votre vrai profil. L'outil de capture
(`tests/tools/Capture-Window.ps1`) ne capture que la fenêtre du processus de
test indiqué et enregistre l'image localement.

### Si vous ouvrez un ticket (issue)

Merci de ne **pas** joindre :

- de captures montrant vos onglets, votre historique, vos comptes ou vos
  notifications ;
- de fichiers de votre profil (`prefs.js`, `sessionstore*`, `*.sqlite`,
  `logins.json`…) ;
- de chemins complets contenant votre nom d'utilisateur Windows, ni d'adresses
  e-mail.

Utilisez un profil de test neuf, ou recadrez et floutez vos captures. Ne
copiez que les lignes utiles d'un message d'erreur. Pour un problème de
sécurité, voir [SECURITY.md](SECURITY.md).
