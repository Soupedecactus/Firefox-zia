# Customizing Firefox-Zia

*[Français plus bas](#personnaliser-firefox-zia)*

Firefox-Zia keeps your personal settings separate from the repository files so updates (`Update.cmd`) never overwrite your preferences.

## 1. Personal Firefox preferences (`config/user-overrides.js`)

`profile/user.js` is managed by the installer and overwritten on every install or update. To persist your own preferences:

1. Copy `config/user-overrides.example.js` to `config/user-overrides.js` (this path is listed in `.gitignore` and never committed).
2. Add standard `user_pref(...)` lines to `config/user-overrides.js`.
3. Run `Update.cmd` (or `scripts\install.ps1`). The installer appends your overrides after the managed block in `%LOCALAPPDATA%\Firefox-Zia\profile\user.js`, so your preferences take precedence.

Common examples:

```javascript
// Move the vertical sidebar to the right
user_pref("sidebar.position_start", false);

// Re-enable Firefox's built-in New Tab page
user_pref("browser.newtabpage.enabled", true);

// Turn off Mozilla telemetry / technical data upload
user_pref("datareporting.healthreport.uploadEnabled", false);
```

## 2. Search suggestions in the Ctrl+T / Ctrl+K bubble

For privacy, the search bubble only queries your default search engine for suggestions when **both** of Firefox's suggestion preferences are enabled:

- `browser.search.suggest.enabled`
- `browser.urlbar.suggest.searches` (defaults to `false` in Firefox 161/162)

You can turn them on in **Settings → Search** (*Show search suggestions* and *Show search suggestions in address bar results*), or via `config/user-overrides.js`:

```javascript
user_pref("browser.search.suggest.enabled", true);
user_pref("browser.urlbar.suggest.searches", true);
```

In private windows, suggestions also require `browser.search.suggest.enabled.private = true`. URLs, IP addresses, paths, `@`, `:`, `/`, `\`, and terms shorter than 2 or longer than 150 characters are never sent for suggestions.

## 3. Keyboard shortcuts (`profile/customKeys.json`)

On the first install, `profile/customKeys.json` is copied to your Firefox-Zia profile (`%LOCALAPPDATA%\Firefox-Zia\profile\customKeys.json`). Subsequent updates keep your existing profile copy so your changes are preserved.

By default, `customKeys.json` maps `Ctrl+N` to duplicate the active tab (`key_duplicateTab`) and clears `key_newNavigator`:

```json
{"key_newNavigator":{},"key_duplicateTab":{"modifiers":"accel","key":"N"}}
```

You can edit `%LOCALAPPDATA%\Firefox-Zia\profile\customKeys.json` directly (while Firefox-Zia is closed) and restart Firefox-Zia.

## 4. Optional pinned Essentials launcher tiles (`zia-essentiels.json`)

By default, Essentials are simply your **pinned vertical tabs** (styled as glowing glass cards in a 2-column grid).

`firefox/firefox-zia.cfg` also supports an optional 5-tile launcher bar stored locally in your profile at `%LOCALAPPDATA%\Firefox-Zia\profile\chrome\zia-essentiels.json`. This file is **never** shipped in the repository and the feature stays disabled unless you create it yourself.

If present, the file must satisfy strict validation rules enforced by `firefox/firefox-zia.cfg`:

- Maximum file size: **500 KB** (`500000` bytes).
- Must be a JSON array of **exactly 5 entries**.
- Allowed `id` values (each used once): `"youtube"`, `"gmail"`, `"instagram"`, `"jellyfin"`, `"maison"`.
- Each `url` must be a valid `http://` or `https://` URL **without embedded credentials** (`username`/`password`), and all 5 entries must have **distinct origins**.
- Optional `icon`: must match `^data:image/png;base64,[A-Za-z0-9+/]+=*$` (otherwise the tile shows the first letter of the site name).

Example structure (using placeholder local/public URLs):

```json
[
  { "id": "youtube",   "name": "YouTube",   "url": "https://www.youtube.com/" },
  { "id": "gmail",     "name": "Gmail",     "url": "https://mail.google.com/" },
  { "id": "instagram", "name": "Instagram", "url": "https://www.instagram.com/" },
  { "id": "jellyfin",  "name": "Jellyfin",  "url": "http://127.0.0.1:8096/" },
  { "id": "maison",    "name": "Home",      "url": "http://127.0.0.1:8123/" }
]
```

## 5. Optional browser add-ons

No browser add-ons are bundled in Firefox-Zia. If you want transparent web pages or a custom New Tab start page that pairs with the frosted-glass shell, you can install optional add-ons directly from Mozilla Add-ons (AMO); links and declared licenses are listed in [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md#3-optional-browser-add-ons-used-by-the-owner-not-shipped).

---

## Personnaliser Firefox-Zia

Firefox-Zia sépare vos réglages personnels des fichiers du dépôt afin que `Update.cmd` ne les écrase jamais :

1. **Préférences (`config/user-overrides.js`)** : copiez `config/user-overrides.example.js` vers `config/user-overrides.js` (ignoré par Git), ajoutez vos `user_pref(...)`, puis lancez `Update.cmd`.
2. **Suggestions dans la bulle `Ctrl+T` / `Ctrl+K`** : par confidentialité, les suggestions du moteur de recherche ne sont envoyées que si `browser.search.suggest.enabled` **et** `browser.urlbar.suggest.searches` sont activées dans **Paramètres → Recherche** (ou dans `config/user-overrides.js`).
3. **Raccourcis clavier (`customKeys.json`)** : installé uniquement s'il est absent de `%LOCALAPPDATA%\Firefox-Zia\profile\customKeys.json`. Par défaut, `Ctrl+N` duplique l'onglet actif.
4. **Tuiles Essentiels dédiées (facultatif)** : par défaut, les Essentiels utilisent vos onglets épinglés. Un fichier local `%LOCALAPPDATA%\Firefox-Zia\profile\chrome\zia-essentiels.json` (jamais fourni dans le dépôt, ≤ 500 Ko, exactement 5 entrées aux identifiants `youtube`, `gmail`, `instagram`, `jellyfin`, `maison`, URL `http`/`https` d'origines distinctes sans identifiants) permet d'activer la grille de tuiles dédiée.
5. **Extensions facultatives** : aucune extension n'est embarquée ; voir [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md) pour les liens AMO.
