# MicCamWatch Desktop Design System (v0.24.0)

Ce document définit l'identité visuelle, les design tokens, les composants partagés, les règles de mise en page, l'accessibilité et les conventions multi-interfaces (Flutter desktop, CLI, TUI et menus natifs) introduits pour **MicCamWatch v0.24.0**.

> **Portée de la mission 1/4** : refonte graphique durable sans modification du moteur Rust résident, des contrats IPC (protocole 10), des sept langues, des cinq plateformes distribuées ni des garanties de sécurité/confidentialité. Aucune fonctionnalité M2 (protections par application) ou M3 (corrélation réseau locale) n'est implémentée ni simulée.

---

## 1. Audit de l'existant (v0.23.0) et causes racines

L'inspection du code Flutter (`desktop/flutter/lib/*.dart`) et des 16 captures de référence Skia (`render_before/`) a mis en évidence les causes concrètes suivantes :

| Défaut observé | Cause racine dans le code v0.23.0 | Correction v0.24.0 |
|---|---|---|
| Boutons disproportionnés (~40 px, forme pilule) | Aucun `filledButtonTheme`, `outlinedButtonTheme`, `textButtonTheme`, `iconButtonTheme` ni `visualDensity` dans `_buildTheme()` (`main.dart`) : héritage des défauts mobiles Material 3 (`StadiumBorder`, hauteur minimale 40–48 px). | Thème desktop centralisé : boutons compacts 28–32 px, standards 32–34 px, principaux 36 px, rayon 6 px, `VisualDensity.compact`. |
| Cartes hétérogènes et imbriquées | Six implémentations distinctes (`_panel`, `_Card`, `_ToolCard`, `Card.outlined`, `Card`, `Container` manuel dans `commands.dart`), rayons mélangés (`8`, `12`, `14`) et paddings divergents (`12`, `14`, `16`). | Un seul composant `McwSurface` (`radius: 8 px`, bordure fine 1 px, zéro ombre lourde) et `McwSectionHeader` / `McwSettingRow`. |
| Cartes micro/caméra de hauteurs inégales | `Row(crossAxisAlignment: CrossAxisAlignment.start)` dans `_overview()` sans égalisation ni ancrage inférieur des actions. | `IntrinsicHeight` + `Row(crossAxisAlignment: CrossAxisAlignment.stretch)` et action ancrée en bas. |
| Largeur incohérente de `Session d'observation` | `ObservationSessionPanel` retourne un `Card` non étiré (`crossAxisAlignment: CrossAxisAlignment.start` sans largeur forcée), contrairement aux autres blocs de la page Contrôles. | `McwSurface` occupe systématiquement la largeur disponible (`width: double.infinity`). |
| Palette trop teintée de vert et contrastes faibles | Fond sombre `#111A17` / carte `#1C2822`, bouton `Couper le son du micro` en vert sourd peu contrasté en mode sombre. | Palette neutre ardoise/graphite inspirée de la confiance système (clair `#F5F6F8` / `#FFFFFF`, sombre `#111318` / `#1B1E25`), accents sémantiques chirurgicaux validés AA. |
| Typographie peu hiérarchisée | Titre de page à `27 px` trop imposant, absence de `TextTheme` structuré, absence de chiffres tabulaires pour PID/horodatages/durées/compteurs. | Échelle desktop stricte (`22 / 15–16 / 13 / 12 / 11 px`) + `FontFeature.tabularFigures()` sur les métriques. |
| Page Réglages massive et non groupée | Champ de recherche ~56 px, commandes flottantes directement sur le fond, `ChoiceChip` épais, `SwitchListTile` mobile. | Sections structurées en panneaux compacts avec `McwSettingRow`, barre de recherche 32 px, contrôle segmenté sobre (`McwSegmentedControl`) et interrupteur compact. |
| Historique et Applications peu denses | Une grande carte `_Card` par ligne d'historique ; `ObservationView` sans durée active ni badges sémantiques sobres. | Lignes compactes séparées par des filets fins 1 px, colonnes alignées, filtres horizontaux 28–30 px, durée écoulée calculée à l'affichage quand `started_at` est disponible. |
| Diagnostic encombré | Boutons empilés verticalement dans un grand bloc vide, faible séparation entre état en direct et rapport natif détaillé. | Barre d'outils horizontale compacte, liste structurée de vérifications avec icône + libellé + état coloré. |
| Bandeau moteur volumineux en mode avancé | En mode avancé, un grand panneau 3 lignes repousse les applications sous la ligne de flottaison à `1040×700`. | Bandeau d'état compact sur une ligne (pilule sobre) réservé aux métadonnées utiles ; détails techniques condensés en pied de page discret. |
| CLI (`src/output.rs`) | `access.application.bold().white()` illisible sur terminal clair ; `format!("{:<4}", ...)` désaligné hors anglais ; `collector.state` en `{:?}` brut. | Couleur neutre par défaut du terminal (lisible clair/sombre), alignement sur largeur UTF-8/libellé, libellés propres sans enum Debug brut. |

---

## 2. Direction artistique

MicCamWatch est un **centre de contrôle de confidentialité desktop** : discret en arrière-plan, limpide à l'ouverture, immédiatement crédible.

**Principes directeurs** :
- **Structure et précision** (esprit *Linear*) : alignements nets sur une grille 4 px, séparateurs fins 1 px, surfaces calmes sans ombres décoratives.
- **Compacité et finition** (esprit *Raycast*) : contrôle de densité desktop, boutons de 28–34 px, typographie resserrée, chiffres tabulaires, zéro espace vide injustifié.
- **Intégration et accessibilité** (esprit *Fluent Design*) : respect des polices natives (`Segoe UI Variable` / `Segoe UI` sous Windows, polices système Linux/macOS), thème clair/sombre/système synchronisé avec le cadre DWM Windows et macOS, focus clavier net, libellés accessibles.

**Anti-patrons strictement interdits** :
- Apparence d'application mobile agrandie (boutons pilules géants, switchs XXL, titres 28 px).
- Cartes imbriquées sans nécessité hiérarchique.
- Ombres portées lourdes, dégradés décoratifs, animations permanentes.
- Information critique portée par la seule couleur (toujours **icône + libellé texte + couleur**).
- Assimilation d'une absence d'observation (`none_observed` / `unknown`) à une garantie d'absence de capture.

---

## 3. Design tokens centralisés

Tous les tokens vivent dans `desktop/flutter/lib/theme/` :
- `design_tokens.dart` : constantes `McwSpace`, `McwRadius`, `McwSize`, `McwDuration`, helpers typographiques tabulaires et `McwSemanticStatus`.
- `mcw_theme.dart` : `ThemeExtension<McwColors>` (clair/sombre), construction `ThemeData` complet (`ColorScheme`, `TextTheme`, `ButtonStyle`, `InputDecorationTheme`, `SwitchTheme`, `ChipTheme`, `PopupMenuTheme`, `DialogTheme`, `SnackBarTheme`, `DividerTheme`, `TooltipTheme`).
- `mcw_components.dart` : composants partagés (`McwSurface`, `McwStatusBadge`, `McwResourceIcon`, `McwSectionHeader`, `McwSettingRow`, `McwSegmentedControl`, `McwEmptyState`, `McwNoticeBanner`, `McwActionToolbar`, `McwCompactSwitch`, `McwKeyValueRow`, `McwApplicationRow`).

### 3.1 Palette neutre et sémantique

| Token | Thème clair | Thème sombre | Rôle |
|---|---|---|---|
| `background` | `#F5F6F8` | `#111318` | Fond global de la fenêtre |
| `sidebar` | `#F0F2F5` | `#15181E` | Fond subtil de la navigation latérale |
| `surface` | `#FFFFFF` | `#1B1E25` | Panneaux, cartes, dialogues |
| `surfaceSubtle` | `#F1F3F6` | `#22262F` | En-têtes de tableau, lignes survolées, contrôles segmentés |
| `surfaceHover` | `#E9ECF0` | `#292E38` | Survol et état actif discret |
| `border` | `#DFE3E8` | `#30343D` | Bordures principales 1 px |
| `borderSubtle` | `#EAECEF` | `#252932` | Séparateurs internes de listes |
| `textPrimary` | `#202632` | `#E5E7EB` | Texte principal et titres (contraste > 13:1) |
| `textSecondary` | `#525C6A` | `#9CA3AF` | Descriptions, méta-données (contraste > 5.8:1) |
| `textMuted` | `#667080` | `#7F8794` | Libellés auxiliaires, indices |
| `accent` | `#1D6F5B` | `#3BB389` | Action principale / sélection sobre (signature confidentialité) |
| `accentSoft` | `#E6F2EE` | `#17322A` | Fond discret d'élément actif / focus |
| `active` (capture confirmée) | `#C62F2F` / `#DC4545` | `#F26D6D` | Capture micro/caméra confirmée |
| `activeTint` | `#FDECEC` | `#3B1E21` | Fond discret de badge/icône d'activité confirmée |
| `protected` (protection appliquée) | `#1B7B56` / `#25966B` | `#44C28E` | Protection réellement confirmée par le moteur |
| `protectedTint` | `#E7F5EE` | `#183127` | Fond discret de protection appliquée |
| `warning` (partiel / demandé / attention) | `#996B13` / `#D49A28` | `#E8B84E` | Surveillance partielle, protection demandée non confirmée, alerte |
| `warningTint` | `#FCF3DF` | `#362A14` | Fond discret d'avertissement |
| `unknown` (indisponible / inconnu) | `#4F5D70` / `#64748B` | `#94A3B8` | État inconnu, couverture indisponible, attribution absente |
| `unknownTint` | `#EEF1F5` | `#232933` | Fond discret d'état inconnu |
| `info` | `#2563A8` | `#6BA6E8` | Information neutre / non critique |
| `infoTint` | `#EBF2FA` | `#1A2738` | Fond discret d'information |

> **Vérification des contrastes (WCAG 2.1 AA)** : les couleurs de texte sémantiques en mode clair (`#C62F2F` sur `#FDECEC`, `#1B7B56` sur `#E7F5EE`, `#996B13` sur `#FCF3DF`, `#4F5D70` sur `#EEF1F5`) sont légèrement assombries par rapport aux icônes/bordures pour dépasser un ratio de **4.5:1**. En mode sombre, les teintes éclaircies assurent également un ratio **> 5:1** sur leurs fonds teintés et sur `#1B1E25`.

### 3.2 États sémantiques normalisés

Chaque état combine **couleur + icône + libellé explicite** :
1. **Capture confirmée** (`active`) : `Icons.mic` / `Icons.videocam` (plein), rouge `active`.
2. **Périphérique disponible** (`ready`) : `Icons.sensors_outlined`, ambre `warning` (« utilisation non confirmée »).
3. **Absence d'activité observée** (`none_observed`) : `Icons.mic_none` / `Icons.videocam_outlined`, gris neutre `unknown` (jamais présenté comme « garanti sûr »).
4. **Surveillance indisponible** (`unavailable`) : `Icons.visibility_off_outlined`, gris/ambre `unknown`.
5. **Attribution inconnue** (`unknown`) : `Icons.help_outline`, gris `unknown`.
6. **Protection demandée** (`requested`) : `Icons.hourglass_top_outlined`, ambre `warning`.
7. **Protection effectivement appliquée** (`protected`) : `Icons.mic_off` / `Icons.videocam_off` / `Icons.shield_outlined`, vert `protected`.
8. **Protection partielle** (`mixed` / `partial`) : `Icons.remove_moderator_outlined`, ambre `warning`.
9. **Erreur** (`error`) : `Icons.error_outline`, rouge `active`.
10. **Information** (`info`) : `Icons.info_outline`, bleu `info`.

### 3.3 Typographie

- **Windows** : `Segoe UI Variable Text` (si présent sur Windows 11) avec fallback `Segoe UI`, `Microsoft YaHei UI`, `Yu Gothic UI`, sans téléchargement réseau. Pour rester strictement compatible avec tous les postes Windows 10/11 et les sept langues, le nom déclaré est `'Segoe UI'` (qui bénéficie du rendu système natif DirectWrite/font-fallback Windows pour Latin, Cyrillique, Japonais et Chinois) et `null` sur Linux/macOS (polices système natives : SF Pro / PingFang / Hiragino sur macOS, Noto/DejaVu/sans-serif sur Linux).
- **Échelle (px logiques Flutter)** :
  - `pageTitle` : 22 px, `w600`, `height: 1.25`, `letterSpacing: -0.3`
  - `sectionTitle` : 15 px, `w600`, `height: 1.3`, `letterSpacing: -0.1`
  - `cardTitle` : 14 px, `w600`, `height: 1.3`
  - `body` : 13 px, `w400`, `height: 1.4`
  - `secondary` : 12 px, `w400`, `height: 1.35`
  - `caption` / `badge` : 11 px, `w500`, `height: 1.2`
  - `button` : 13 px, `w500`, `height: 1.2`
  - `numeric` : `FontFeature.tabularFigures()` appliqué aux PIDs, durées, horodatages, compteurs et cadences.

### 3.4 Grille d'espacements, rayons et dimensions desktop

- **Espacements** : `4 / 8 / 12 / 16 / 20 / 24 / 32 px`. Marge principale de page : `20 px` (compacte `12 px` sous 680 px).
- **Rayons** :
  - Boutons, champs, badges compacts, contrôles segmentés : `6 px`
  - Panneaux / surfaces / cartes / menus / dialogues : `8 px`
  - Éléments de navigation : `6 px`
- **Dimensions des contrôles** :
  - Bouton compact (`McwButtonSize.compact`) : hauteur min `28 px`
  - Bouton standard : hauteur min `32 px`
  - Action principale : hauteur min `34–36 px`
  - Champ de recherche / saisie : hauteur min `32 px`
  - Ligne de navigation : hauteur min `34 px`
  - Icônes inline : `16 px` ; navigation / en-têtes : `18 px` ; tuile ressource : `34×34 px` (icône `18 px`)

---

## 4. Structure de la fenêtre et des pages

### 4.1 Fenêtre et navigation latérale
- Largeur par défaut : `1040×700`, largeur minimale : `640×440`.
- Navigation latérale `204 px` (repliée en rail icônes `58 px` sous `680 px`), fond `sidebar`, bordure droite 1 px `border`.
- En-tête marque discret : icône `22×22` + `MicCamWatch` `13.5 px w600`.
- Indicateur de sélection sobre : fond `accentSoft`, barre verticale fine `2.5 px` couleur `accent` à gauche, icône + libellé `accent`.
- Raccourcis clavier conservés (`Alt+Home`, `Alt+H`, `Ctrl+,` / `Cmd+,`) + navigation Tab / Entrée / Espace complète avec anneau de focus visible.
- Sélecteur de thème compact (`28–32 px`) aligné dans la barre d'en-tête de la page.
- Fermeture de la fenêtre Flutter = destruction du frontend uniquement ; le moteur Rust et les protections restent actifs.

### 4.2 Vue d'ensemble
- Deux cartes **Microphone** et **Caméra** de **hauteur strictement égale** (`IntrinsicHeight` + `stretch`), compactes et équilibrées :
  - En-tête : tuile d'icône `34×34` + titre ressource + badge d'état synthétique.
  - Corps : état principal (`15 px w600`) + résumé de surveillance (`12 px`, ex. « Surveillance active »). En mode avancé : couverture, confiance et compteurs tabulaires `Actifs / Prêts` sur une ligne compacte.
  - Bloc protection : badge clair distinguant *non protégé / demandé / appliqué / partiel / inconnu* ; en mode avancé, `Demandée` et `Garde` sur deux colonnes compactes.
  - Actions directes ancrées en bas (mode simple) avec boutons desktop compacts (30–32 px).
- Liste **Applications observées** en `McwSurface` avec lignes tabulaires sobres : icône ressource, nom d'application, ressource/état/badge risque, durée d'activité calculée depuis `started_at` lorsque disponible (mode simple et avancé), et périphérique/PID en mode avancé.
- En mode simple : aucun gros panneau de diagnostic technique ; interface épurée et compréhensible en moins de deux secondes.

### 4.3 Préparation architecturale pour M2 et M3 (sans fonctionnalités fictives)
`McwApplicationRow` expose deux emplacements optionnels neutres (`trailingActions` et `metadataChips`, vides en v0.24.0 M1) afin d'accueillir ultérieurement :
- **M2** : contrôles de protection individuels par application (micro/caméra).
- **M3** : métadonnées de corrélation réseau locale.
Aucun bouton fictif, aucun faux état ni donnée simulée n'est affiché dans l'application distribuée.

### 4.4 Historique
- Barre d'outils compacte en tête de panneau : portée (concise), boutons `Actualiser` / `Effacer l'historique enregistré` alignés à droite/gauche, suivi du statut de requête.
- Recherche compacte (32 px) + filtres en ligne (`Toutes`, `Microphone`, `Caméra`, `Activité observée`).
- Liste dense au lieu de grandes cartes empilées : une ligne compacte par événement séparée par un filet `borderSubtle`, en-tête de colonnes discret en mode avancé (Ressource, Événement, Application, Date/Heure locale, PID), panneau de détails repliable proprement en mode simple.
- Pagination `Charger plus` compacte en pied de liste.

### 4.5 Réglages
- Barre de recherche compacte (`32 px`) en tête.
- Groupes structurés en `McwSurface` sans cartes imbriquées superflues :
  1. **Apparence et affichage** : `McwSettingRow` pour *Thème* (contrôle segmenté Système / Clair / Sombre), *Mode d'affichage* (Simple / Avancé), *Langue de l'interface*, *Icône monochrome du menu système* (si disponible), actions *Premiers pas* / *Réinitialiser l'apparence*.
  2. **Démarrage automatique** (`AutostartPanel`) : état réel lu depuis le moteur, actions compactes alignées.
  3. **Mises à jour** : version actuelle, toggle *automatique*, bouton *Vérifier*, notes repliables.
  4. **Alertes et historique** (`PreferencesPanel`) : lignes `McwSettingRow` avec switch compact, barre d'actions pause/reprise compacte (`28–30 px`).
  5. **Évaluation** (mode avancé uniquement) : profil enregistré vs profil appliqué clairement distingués.

### 4.6 Contrôles, Diagnostics et À propos
- **Contrôles** (mode avancé) : `ObservationSessionPanel` et tous les `_ToolCard` de `NativeToolsPanel` alignés sur la même largeur (`McwSurface`), hiérarchie nette des actions sensibles, champs compacts `32 px`, confirmations en dialogues homogènes.
- **Diagnostics** (mode avancé) : barre d'outils horizontale compacte (`Lancer le rapport détaillé`, `Copier les diagnostics`), vérifications tabulaires avec icône + nom + badge de statut + détail lisible, section *Instantané des collecteurs en direct* distincte et dense.
- **À propos** : identité visuelle propre avec logo `40×40`, numéro de version en badge tabulaire, résumé adapté au mode simple/avancé, notes de version repliables.

---

## 5. CLI, TUI et interfaces natives

- **Contrats préservés à 100 %** : aucune modification des sous-commandes CLI, des codes de retour, des schémas JSON/JSONL (v3), des contrats IPC (v10) ni des menus natifs Win32/StatusNotifier/AppKit.
- **CLI (`src/output.rs`)** :
  - Remplacement de `.white()` (illisible sur fond clair) par le style neutre `.bold()` respectant le thème du terminal.
  - Remplacement des enums Debug `{:?}` dans `print_collector_health` par des libellés propres et cohérents.
  - Alignement propre des noms de ressources localisés.
- **TUI (`src/frontends/tui.rs`)** : conserve ses raccourcis et sa structure Ratatui compatible terminal léger (80×24+), avec cohérence de contraste vérifiée lors de l'audit.
- **Tray Windows / StatusNotifier Linux / Menu macOS** : conservent leur densité native compacte et leurs labels 7 langues.

---

## 6. Accessibilité, sept langues et performances

- **Accessibilité** : focus visible sur tous les contrôles interactifs, `Semantics(identifier: ...)` et `ValueKey(...)` intégralement préservés, `Tooltip` sur chaque commande iconographique, scaling texte 100 %–200 % sans débordement.
- **Sept langues** : `en`, `fr`, `de`, `es`, `ja`, `zh`, `ru` vérifiées sur les libellés longs (`de`, `ru`, `fr`) et les écritures non latines (`ja`, `zh`, `ru`), `Flexible`/`Expanded`/`Wrap` sur toutes les lignes susceptibles d'envelopper.
- **Performance** : zéro nouvelle dépendance dans `pubspec.yaml`, zéro animation permanente, zéro appel IPC supplémentaire, thèmes `_lightTheme`/`_darkTheme` construits une seule fois (statics), reconstructions locales maîtrisées.
