# MicCamWatch Desktop Design System (v0.24.0 — M1)

Ce document décrit le design system **réellement implémenté** dans **MicCamWatch v0.24.0 (M1)** à la suite de la refonte intégrale alignée sur les standards desktop modernes (référence qualité étudiée en lecture seule : **Octelyo**).

> **Portée de la mission 1/4** : refonte graphique complète du frontend Flutter (et lisibilité CLI `src/output.rs`) sans modification du moteur Rust résident, des contrats IPC (protocole 10), des sept langues, des cinq plateformes distribuées ni des garanties de sécurité/confidentialité. Aucune fonctionnalité M2 (protections individuelles par application) ou M3 (corrélation réseau locale) n'est implémentée ni simulée.

---

## 1. Principes directeurs et diagnostic de la première M1

La première passe M1 avait centralisé les tokens, mais restait visuellement inférieure aux logiciels desktop natifs de référence :
1. **Barre de titre OS générique** au lieu d'une barre de titre intégrée (`40 px`) assortie au thème.
2. **Surfaces grises plates** manquant de profondeur hiérarchique entre barre de titre, barre latérale, fond de page, cartes et éléments surélevés.
3. **Typographie espacée** due au `letterSpacing` positif hérité de Material 3 et aux métriques `Segoe UI` classiques au lieu de `Segoe UI Variable Text / Display`.
4. **Boutons excessivement aplatis** (`28 px` transparents à bordure fine) ressemblant à des étiquettes plutôt qu'à de vrais boutons desktop pleins/subtiles (`34–36 px`).
5. **Vue d'ensemble sans point focal** : états critiques réduits à de petits badges au lieu de titres principaux lisibles (`20 px SemiBold`) accompagnés de l'application active et de sa durée.
6. **Historique trop vertical** : mot « Détails » occupant une seconde ligne systématique et bannière persistante « Requête native terminée ».
7. **Réglages encombrés** : absence d'onglets horizontaux, jargon moteur visible en mode simple et horodatages UTC bruts.
8. **Page À propos minimaliste** au lieu d'une fiche produit structurée.

**Direction retenue** :
- **Identité propre MicCamWatch** : accent émeraude de confidentialité (`#10B981` sombre / `#059669` clair) posé sur une hiérarchie de surfaces ardoise/bleu-nuit sobre inspirée de la finition d'Octelyo.
- **Clarté immédiate sans fausse garantie** : *absence d'observation* ≠ *garantie d'absence de capture* ; chaque état important combine **icône + libellé texte + couleur**.
- **Zéro effet gadget** : pas d'ombres lourdes, pas de dégradés décoratifs, pas d'animations permanentes, zéro dépendance externe ajoutée à `pubspec.yaml`.

---

## 2. Architecture des tokens (`desktop/flutter/lib/theme/`)

| Fichier | Rôle |
|---|---|
| `design_tokens.dart` | Constantes `McwSpace`, `McwRadius`, `McwSize`, `McwDuration`, `kBuildLabel`, `kTabularFigures`, `McwStatusTone`, `formatElapsedDuration()`, `formatLocalDateTime()`. |
| `mcw_theme.dart` | `ThemeExtension<McwColors>` (clair/sombre), construction `ThemeData` complète (`ColorScheme`, `TextTheme`, `FilledButton`, `OutlinedButton`, `TextButton`, `IconButton`, `Chip`, `Switch`, `InputDecoration`, `PopupMenu`, `Menu`, `Dialog`, `SnackBar`, `Tooltip`, `Scrollbar`). |
| `mcw_components.dart` | Composants réutilisables : `McwSurface`, `McwSectionHeader`, `McwStatusBadge`, `McwResourceIcon`, `McwNoticeBanner`, `McwCategoryTabs<T>`, `McwSettingRow`, `McwSwitchRow`, `McwKeyValueRow`, `McwEmptyState`, `McwApplicationRow`, `mcwPrimaryButtonStyle`, `mcwSecondaryButtonStyle`, `mcwTonalButtonStyle`. |

---

## 3. Palette et hiérarchie de surfaces

### 3.1 Surfaces et textes

| Token | Thème clair | Thème sombre | Rôle |
|---|---|---|---|
| `titleBar` | `#FFFFFF` | `#0B1221` | Barre de titre intégrée (`40 px`) |
| `sidebar` | `#FFFFFF` | `#0B1221` | Navigation latérale |
| `background` | `#F5F7FA` | `#0F172A` | Toile de fond de page |
| `surface` | `#FFFFFF` | `#151F33` | Cartes et panneaux principaux |
| `surfaceElevated` | `#F8FAFC` | `#1C2942` | Menus, dialogues, badges de titre |
| `surfaceSubtle` | `#F1F5F9` | `#111A2C` | En-têtes de tableau, tiroirs, champs |
| `controlBg` | `#F1F5F9` | `#1A263D` | Fond des boutons secondaires et chips |
| `controlHover` | `#E2E8F0` | `#233351` | Survol des contrôles secondaires |
| `navHover` | `#EEF2F7` | `#1B2740` | Survol de navigation et lignes |
| `border` | `#D8E0EB` | `#26344E` | Bordures 1 px des cartes et cadres |
| `borderSubtle` | `#E8EDF4` | `#1E2B42` | Séparateurs internes |
| `textPrimary` | `#0F172A` | `#F8FAFC` | Titres et textes principaux |
| `textSecondary` | `#334155` | `#AEBFD4` | Descriptions et sous-titres |
| `textMuted` | `#526277` | `#8FA3BD` | Métadonnées, légendes |
| `accent` | `#059669` | `#10B981` | Accent identitaire émeraude MicCamWatch |
| `accentHover` | `#047857` | `#34D399` | Survol accent |
| `accentText` | `#047857` | `#6EE7B7` | Texte/icône sur fond teinté émeraude |
| `secondaryAccent` | `#0F766E` | `#14B8A6` | Accent complémentaire |
| `closeHover` | `#E11D48` | `#E11D48` | Survol bouton fermeture fenêtre |

### 3.2 Couleurs sémantiques (toujours couplées à une icône + libellé)

| État | Clair (fg / icon) | Sombre (fg / icon) | Usage |
|---|---|---|---|
| `active` | `#DC2626` | `#F87171` | Capture confirmée, erreur critique |
| `protected` | `#15803D` / `#16A34A` | `#34D399` | Protection effectivement appliquée, collecteur sain |
| `warning` | `#B45309` / `#D97706` | `#FBBF24` | Périphérique disponible non confirmé, partiel, attention |
| `unknown` | `#475569` / `#64748B` | `#AEBFD4` / `#8FA3BD` | Inconnu, indisponible, neutre |
| `info` | `#0369A1` | `#38BDF8` | Information neutre, build de développement |

---

## 4. Typographie

- **Windows** : `Segoe UI Variable Text` (corps, contrôles, navigation) et `Segoe UI Variable Display` (titres et états héro), avec fallbacks latin/cyrillique prioritaires avant CJK : `Segoe UI`, `Noto Sans`, `DejaVu Sans`, `Microsoft YaHei UI`, `Yu Gothic UI`, `sans-serif`.
- **macOS** : police système native (`fontFamily: null`), avec fallbacks latin/cyrillique prioritaires avant CJK : `.AppleSystemUIFont`, `Helvetica Neue`, `Arial`, `Noto Sans`, `DejaVu Sans`, `PingFang SC`, `Hiragino Sans`, `Apple Symbols`, `sans-serif` (évite que le cyrillique « Русский » ne bascule sur des glyphes CJK pleine chasse).
- **Linux** : police système native (`fontFamily: null`), avec fallbacks : `Noto Sans`, `DejaVu Sans`, `Liberation Sans`, `Ubuntu`, `Noto Sans CJK SC`, `Noto Sans CJK JP`, `sans-serif`.
- **Correction critique** : `letterSpacing: 0` explicite sur les boutons, chips, badges, labels de navigation et textes courants afin d'éliminer l'espacement artificiel hérité de Material 3.
- **Hiérarchie (px logiques)** :
  - `pageTitle` : `24 px w600` (`letterSpacing: -0.35`, Display)
  - `heroValue` : `20 px w600` (`letterSpacing: -0.25`, Display)
  - `sectionTitle` : `15 px w600`
  - `cardTitle` : `14 px w600`
  - `body` : `13 px w400` / `bodyStrong` : `13 px w600`
  - `secondary` : `12.5 px w400`
  - `muted` / `caption` : `11.5 px`
  - `numeric` : `kTabularFigures` uniquement pour durées, horodatages, PIDs, compteurs et cadences.

---

## 5. Géométrie, contrôles et barre de titre

- **Grille d'espacement** : `2 / 4 / 8 / 12 / 16 / 20 / 24 / 32 px`. Marge page : `24 px` (`14 px` en fenêtre étroite `< 860 px`).
- **Rayons** : cartes `12 px`, panneaux compacts `10 px`, contrôles/boutons/champs `8 px`, chips `7 px`, badges pilules `999 px`.
- **Dimensions desktop confortables** :
  - Fenêtre initiale : `1180×760` (`min` compatible `640×440`).
  - Barre de titre intégrée Windows : `40 px` (boutons de fenêtre `42×40 px`).
  - Bouton principal (`mcwPrimaryButtonStyle`) : `36 px` plein émeraude.
  - Bouton secondaire (`mcwSecondaryButtonStyle`) : `34 px` fond subtil `#1A263D` / `#F1F5F9` + bordure nette.
  - Bouton tonal protection (`mcwTonalButtonStyle`) : `34 px` fond teinté émeraude + bordure émeraude.
  - Champ de saisie / recherche : `36 px`.
  - Ligne de navigation : `40 px` (barre latérale `240 px` repliable en `68 px`).
  - Ligne d'historique : min `42 px` (détails repliés à la demande).
- **Barre de titre Windows intégrée (`win32_window.cpp` & `flutter_window.cpp`)** :
  - `DWMWA_WINDOW_CORNER_PREFERENCE = DWMWCP_ROUND`, `DWMWA_CAPTION_COLOR` et `DWMWA_BORDER_COLOR` synchronisés avec le thème clair/sombre.
  - `WM_NCCALCSIZE` intègre la barre de titre `40 px` Flutter tout en préservant le redimensionnement natif, `WM_NCHITTEST` (bord supérieur 5 px DPI-aware), Windows Snap, multi-moniteurs et `SW_MAXIMIZE` sur la zone de travail.
  - Linux et macOS conservent leurs conventions natives (`theme.toggle` dans l'en-tête de page).

---

## 6. Organisation des pages

- **Navigation latérale** : repliable sur fenêtre large, étiquette de section `NAVIGATION PRINCIPALE`, indicateur émeraude gauche `3 px`, encart de raccourcis (`Alt+Home · Alt+H · Ctrl+,`) ou d'état moteur en bas.
- **Vue d'ensemble** : deux cartes héro **Microphone** et **Caméra** de hauteur égale, titre d'état principal `20 px` immediately lisible, application active + durée écoulée intégrées dans la carte, protection clairement distinguée et action principale confortable en bas. Liste **Applications observées** dotée d'emplacements neutres (`metadataChips` / `trailingActions`, vides en M1) pour les futures missions M2 et M3, et d'un état vide humain (*« Aucune application observée pour le moment. »*).
- **Historique** : barre d'outils compacte sans bannière parasite *« Requête native terminée »*, recherche + filtres + compteur en pilule, tableau dense à colonnes (`Ressource`, `Événement`, `Application`, `Date et heure`) et tiroir de détails techniques dépliable au clic sur la ligne.
- **Réglages** : onglets horizontaux soulignés (`McwCategoryTabs` : `Tout` par défaut, `Apparence`, `Alertes`, `Démarrage`, `Mises à jour`, `Avancé`), recherche transversale couvrant tous les onglets, libellés simplifiés en mode simple (*« Démarrage automatique : désactivé »*), dates locales formatées (`formatLocalDateTime`) et interrupteurs desktop propres (`McwSwitchRow`).
- **À propos** : fiche identité produit avec logo `56×56`, version exacte (`MicCamWatch · <version>`), badge discret de build de développement (`MCW_BUILD_LABEL`), lignes de garantie (`100 % local · aucune télémétrie`, arrière-plan, licence `MIT`, protocole IPC), nouveautés dépliables et lien officiel GitHub.
- **Contrôles / Diagnostics / Dialogues** : surfaces homogènes `McwSurface`, boutons `34–36 px`, suppression des bandeaux de succès répétitifs et conservation intégrale des états d'erreur/avertissement/obsolescence.

---

## 7. Finitions et extensions intégrées en M2

- **Interrupteurs Fluent (`McwSwitchRow`)** : piste exacte `40×20 px` (`12 px` curseur éteint / `14 px` activé), accent émeraude, anneau de focus net, tout en conservant `SwitchListTile` pour l'accessibilité clavier/lecteur d'écran.
- **Historique affiné** : répartition des colonnes élargie (`2/3/5` avancé, `6/5` simple, `136 px` date/heure), infobulle `Tooltip` sur chaque cellule, traduction de `Unattributed camera stream` dans les 7 langues (`Flux caméra non attribué` en français), noms conviviaux sans extension technique en mode simple.
- **Bandeaux techniques allégés** : `_EngineStrip` réservé à `Diagnostics` (ou aux erreurs actives) ; pastille `Observation en direct` affichée uniquement sur `Vue d'ensemble` et `Diagnostics` (les avertissements hors ligne/erreur restent toujours visibles).
- **Panneau de règles individuelles (`PerAppRulesPanel`)** : composant M2 respectant intégralement le design system M1 (`McwSurface`, `McwStatusBadge`, `mcwPrimaryButtonStyle`, `mcwSecondaryButtonStyle`, dialogues bornés `460 px`, zéro badge inutile). Voir [`docs/PER_APP_RULES.md`](PER_APP_RULES.md).

---

## 7. CLI, TUI et interfaces natives

- Aucune modification des sous-commandes CLI, codes de retour, schémas JSON/JSONL, contrats IPC (v10) ni menus natifs Win32 / StatusNotifier / AppKit.
- `src/output.rs` : suppression du `.white()` forcé (lisible sur terminal clair et sombre) et remplacement des enums Debug `{:?}` par des libellés propres.
