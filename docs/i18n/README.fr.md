<div align="center">

<br />

<img src="../assets/readme/logo.svg" width="84" height="84" alt="Logo officiel MicCamWatch" />

# MicCamWatch

**Sachez quand votre microphone et votre caméra sont utilisés.**

Un moniteur de confidentialité pour Windows, Linux et macOS.

<br />

[![Dernière version](https://img.shields.io/badge/version-v0.24.0-10B981?style=flat-square&labelColor=0F172A)](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.24.0)
[![CI](https://img.shields.io/github/actions/workflow/status/Roman-Cuisset/miccamwatch/ci.yml?branch=main&style=flat-square&label=CI&labelColor=0F172A)](https://github.com/Roman-Cuisset/miccamwatch/actions/workflows/ci.yml)
[![Téléchargements](https://img.shields.io/github/downloads/Roman-Cuisset/miccamwatch/total?style=flat-square&label=t%C3%A9l%C3%A9chargements&color=0D9488&labelColor=0F172A)](https://github.com/Roman-Cuisset/miccamwatch/releases)
[![Licence MIT](https://img.shields.io/badge/licence-MIT-38BDF8?style=flat-square&labelColor=0F172A)](../../LICENSE)
[![Plateformes](https://img.shields.io/badge/plateformes-Windows%20%7C%20Linux%20%7C%20macOS-14B8A6?style=flat-square&labelColor=0F172A)](#téléchargements)

<br />

[Site officiel](https://miccamwatch.pages.dev/fr/) &nbsp;·&nbsp;
[Téléchargements](#téléchargements) &nbsp;·&nbsp;
[Documentation](../README.md) &nbsp;·&nbsp;
[GitHub](https://github.com/Roman-Cuisset/miccamwatch)

<sub>
<a href="../../README.md">English</a> · <b>Français</b>
</sub>

<br /><br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/hero-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/hero-light.svg" />
  <img src="../assets/readme/hero-dark.svg" width="900" alt="Vue d'ensemble MicCamWatch v0.24.0 affichant les cartes Microphone et Caméra, l'application active et la durée observée" />
</picture>

</div>

<br />

> La plupart des systèmes cachent l'accès au microphone et à la caméra derrière un simple point lumineux. **MicCamWatch** offre une vue claire sur votre bureau, un historique local, des alertes natives et des protections adaptées à votre système — en lisant uniquement les métadonnées locales, **sans enregistrer l'audio, sans capturer la vidéo et sans envoyer de télémétrie.**

<br />

## Pourquoi MicCamWatch ?

- **Visibilité en temps réel** — Voyez immédiatement lorsqu'un microphone ou une caméra est réellement actif, ou simplement prêt à être utilisé.
- **Identification des applications** — Identifiez le processus à l'origine de l'accès lorsque le système fournit une attribution fiable, avec la mention explicite *non identifié* dans le cas contraire.
- **Notifications natives & alertes** — Recevez des notifications discrètes et des carillons synthétisés optionnels dans sept langues (`en`, `fr`, `de`, `es`, `ja`, `zh`, `ru`).
- **Protections ciblées** — Coupez le microphone, bloquez la caméra ou gérez les règles par application dans les limites réelles prises en charge par chaque OS.
- **Historique local consultable** — Retrouvez les événements en heure locale avec recherche, filtres par ressource et rotation automatique par taille.
- **Respect de la confidentialité** — Aucun compte, aucun service cloud, aucune analyse d'usage, aucune capture média.
- **Multiplateforme, gratuit et open source** — Intégrations natives Windows, Linux et macOS sous licence MIT.

La détection et les contrôles respectent strictement les capacités réelles du système d'exploitation. Une observation incomplète ne vaut jamais preuve d'absence d'activité.

<br />

## Comment ça fonctionne

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/pillars-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/pillars-light.svg" />
  <img src="../assets/readme/pillars-dark.svg" width="900" alt="Les quatre piliers de MicCamWatch : Observer les métadonnées OS, Identifier les applications vérifiables, Contrôler les protections prises en charge et Rester informé via les alertes et l'historique local" />
</picture>
</div>

<br />

## Aperçu de la v0.24.0

Rendus authentiques de l'interface Flutter **MicCamWatch v0.24.0** générés directement à partir du code source de l'application avec des données de démonstration — aucune donnée personnelle.

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/board-rules-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/board-rules-light.png" />
  <img src="../assets/readme/board-rules-dark.png" width="900" alt="Vue Contrôles et protections par application de MicCamWatch v0.24.0 présentant la découverte ConsentStore, la restauration exclusive et les limites Win32 classiques" />
</picture>

<br /><br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/board-workspace-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/board-workspace-light.png" />
  <img src="../assets/readme/board-workspace-dark.png" width="900" alt="Vues Historique local et Réglages de MicCamWatch v0.24.0 côte à côte avec recherche, onglets de catégories et interrupteurs Fluent" />
</picture>

<br /><br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/board-themes-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/board-themes-light.png" />
  <img src="../assets/readme/board-themes-dark.png" width="900" alt="Vue d'ensemble MicCamWatch v0.24.0 en mode sombre et en mode clair côte à côte" />
</picture>

<sub>Les captures historiques v0.17.1 du terminal et du tray sont conservées avec leur provenance dans <a href="../../site/assets/captures.json"><code>site/assets/captures.json</code></a>.</sub>

</div>

<br />

## Architecture hybride

MicCamWatch sépare son **moteur Rust résident** de son **interface Flutter à la demande**. Fermer la fenêtre desktop laisse la surveillance, le tray, les notifications et les protections actives fonctionner en arrière-plan.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/architecture-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/architecture-light.svg" />
  <img src="../assets/readme/architecture-dark.svg" width="900" alt="Schéma d'architecture hybride MicCamWatch : interface Flutter à la demande, tray natif, CLI/TUI, IPC local v10, moteur Rust résident, données locales et intégrations natives Windows, Linux et macOS" />
</picture>
</div>

<br />

## Téléchargements

Dernière version stable : **[v0.24.0](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.24.0)** (publiée le 25 décembre 2026)

| Plateforme | Paquets | Prérequis et notes |
| --- | --- | --- |
| **Windows x64** | [MSI](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-windows-x86_64.msi) *(17,2 Mio)* · [ZIP](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-windows-x86_64.zip) *(18,7 Mio)* | Windows 10/11. Le MSI par utilisateur ajoute le PATH et le menu Démarrer. Exécutables et MSI **non signés**. |
| **Linux x64** | [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-linux-x86_64.tar.gz) *(14,7 Mio)* | glibc 2.35+, PipeWire, GTK3 et EGL/GLES pour Flutter. |
| **Linux ARM64** | [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-linux-aarch64.tar.gz) *(13,9 Mio)* | Mêmes prérequis. Qualification sur runner hébergé uniquement ; aucune carte ARM physique certifiée. |
| **macOS Apple Silicon** | [DMG](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-aarch64.dmg) *(23,5 Mio)* · [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-aarch64.tar.gz) *(20,5 Mio)* | macOS 15+. Signature **ad-hoc**, sans Developer ID ni notarisation. |
| **macOS Intel** | [DMG](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-x86_64.dmg) *(23,7 Mio)* · [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-x86_64.tar.gz) *(20,5 Mio)* | macOS 15+. Signature **ad-hoc**, sans Developer ID ni notarisation. |

- **Vérification d'intégrité :** Contrôlez chaque fichier avec [`SHA256SUMS`](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/SHA256SUMS) · [SBOM SPDX](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-sbom.spdx.json) · [Notes de signature et vérification](../SIGNING.md).
- **WinGet** — Vérifiez la version disponible dans la source WinGet avec `winget show --id RomanCuisset.MicCamWatch --exact --source winget`. Le [manifeste v0.24.0](https://github.com/microsoft/winget-pkgs/pull/517433) a été fusionné. Le MSI et le ZIP ci-dessus sont disponibles directement sur GitHub.
- **Signature et sécurité :** Les sommes de contrôle et attestations prouvent l'origine du paquet, pas une signature éditeur ni une validation antivirus. Ne contournez jamais Gatekeeper, SmartScreen ou les politiques de sécurité de votre organisation.

<details>
<summary><b>Vérifier les sommes SHA-256</b></summary>

<br />

```powershell
# Windows (PowerShell) — comparer avec la ligne correspondante dans SHA256SUMS
Get-FileHash .\miccamwatch-hybrid-windows-x86_64.msi -Algorithm SHA256
```

```sh
# Linux
sha256sum --check --ignore-missing SHA256SUMS

# macOS
shasum -a 256 miccamwatch-hybrid-macos-aarch64.dmg
```

</details>

<br />

## Démarrage rapide

1. **Installer et ouvrir :**
   - **Windows :** Exécutez le MSI par utilisateur, puis ouvrez **MicCamWatch** depuis le menu Démarrer (ou lancez `mcw-tray.exe --open` pour la version portable ZIP).
   - **macOS :** Montez le DMG correspondant, glissez `MicCamWatch.app` dans **Applications**, puis ouvrez-la depuis ce dossier.
   - **Linux :** Extrayez l'archive hybride complète et suivez le [guide d'installation gérée](../HYBRID_DISTRIBUTION.md).
2. **Consulter l'état et le diagnostic en ligne de commande :**

```sh
mcw status       # Observation micro/caméra en cours et état des collecteurs
mcw doctor       # Capacités natives, prérequis et limites de couverture
mcw top          # Tableau de bord terminal interactif
mcw tray open    # Ouvrir ou ramener au premier plan la fenêtre desktop
```

<details>
<summary><b>Autres commandes CLI v0.24.0</b></summary>

<br />

```sh
mcw status --json            # Instantané JSON exploitable par script
mcw rules capabilities       # Prise en charge réelle du blocage par application
mcw privacy-lock status      # État coordonné : sourdine micro vs blocage caméra
mcw busy                     # Diagnostiquer les périphériques occupés ou non attribués
mcw network                  # Compteurs de sockets locaux par PID actif (opt-in)
mcw history path             # Localiser l'historique local
mcw config settings-path     # Localiser les préférences enregistrées
```

Utilisez `mcw --help` ou `mcw --lang fr --help` pour l'ensemble des options. Consultez le [guide d'utilisation](../USAGE.md) pour les mises à jour sûres, les profils et la restauration.

</details>

<br />

## Capacités et limites par plateforme

Chaque cellule reflète ce que le système d'exploitation expose réellement — sans promesses uniformes trompeuses.

| Capacité | Windows 10/11 (x64) | Linux (x64 / ARM64) | macOS 15+ (ARM64 / Intel) |
| --- | --- | --- | --- |
| **Observation microphone** | Sessions WASAPI | Liens de capture PipeWire actifs | Activité d'entrée CoreAudio |
| **Observation caméra** | Media Foundation + Privacy Store | Liens PipeWire ; handles V4L2 limités | État d'exécution CoreMediaIO |
| **Attribution app / PID** | Vérifiée lorsque l'OS l'expose | Client PipeWire authentifié + `/proc` | Micro via `libproc` ; **PID caméra inconnu** |
| **Blocage par application** | **Apps empaquetées uniquement** (MSIX/Store)¹ | Indisponible *(stockage prêt)* | Indisponible *(protégé TCC/SIP)*² |
| **Contrôles globaux** | Sourdine SDK ; caméra PnP (UAC) | Sourdine PipeWire ; helper USB Polkit optionnel³ | Sourdine entrée modifiable ; profil Restrictions manuel |
| **Notifications natives** | ToastGeneric avec icône officielle | `org.freedesktop.Notifications` | Notifications macOS natives (autorisation utilisateur) |
| **Interface Flutter** | Incluse *(barre de titre 40 px intégrée)* | Incluse *(requiert GTK3 et EGL/GLES)* | Incluse *(compagnon barre de menus AppKit)* |
| **CLI et TUI `mcw top`** | Prise en charge complète | Prise en charge complète | Prise en charge complète |

<sub>
¹ Les exécutables Win32 classiques (<code>NonPackaged</code>) ne peuvent pas être bloqués individuellement via <code>ConsentStore</code> (vérifié empiriquement sur Windows 11 26H2) ; MicCamWatch les affiche à titre informatif uniquement et oriente vers les contrôles globaux. La sourdine logicielle du micro ne constitue pas un refus de permission de capture.<br />
² MicCamWatch ne modifie jamais <code>TCC.db</code> et n'affaiblit pas SIP.<br />
³ Le blocage USB <code>uvcvideo</code> sous Linux requiert un helper root distinct et une approbation Polkit explicite ; les caméras non USB ne sont pas prises en charge.
</sub>

<br />

## Confidentialité et sécurité

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/readme/privacy-flow-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="../assets/readme/privacy-flow-light.svg" />
  <img src="../assets/readme/privacy-flow-light.svg" width="900" alt="Frontière de confidentialité MicCamWatch : lit les métadonnées OS localement, n'enregistre jamais l'audio ni la vidéo et n'envoie aucune télémétrie" />
</picture>
</div>

<br />

- **Aucun enregistrement audio** — MicCamWatch n'ouvre ni ne stocke aucun échantillon sonore.
- **Aucune capture vidéo** — Il ne lit jamais d'images, de flux vidéo ni de captures caméra.
- **Aucune télémétrie** — Les chemins de surveillance ne contiennent ni analytics, ni traceur, ni envoi automatique de rapports de plantage.
- **Stockage local** — Préférences (`settings.toml`), politique (`policy.toml`), règles (`app-rules.json`) et historique rotatif (`history.jsonl`, rotation à 5 Mio avec trois sauvegardes, sans expiration par âge) restent sur votre machine.
- **Exceptions réseau explicites** — Les commandes explicites de téléchargement/mise à jour contactent GitHub, et une politique `trust_policy = "online"` activée manuellement peut interroger les services OS de certificats/révocation ou un serveur de clés.
- **Transparence d'observation** — Une observation inconnue, dégradée ou incomplète ne garantit **pas** l'absence d'accès au microphone ou à la caméra.

Consultez la [Politique de confidentialité officielle](https://miccamwatch.pages.dev/fr/privacy), [`PRIVACY.md`](../../PRIVACY.md) et [Signature et sécurité](../SIGNING.md).

<br />

## Sous le capot

- **Cœur Rust et intégrations natives** — Collecteurs (`WASAPI`, `Media Foundation`, `PipeWire`, `V4L2`, `CoreAudio`, `CoreMediaIO`), évaluation des politiques, propriété des protections et CLI/TUI partagent un même code source Rust.
- **Interface Flutter à la demande** — Design system desktop soigné ([`docs/DESIGN_SYSTEM.md`](../DESIGN_SYSTEM.md)) avec barre de titre Windows intégrée, interrupteurs Fluent 40×20, sept langues et thèmes clair/sombre/système — lancé uniquement lorsque vous en avez besoin.
- **IPC local authentifié (v10)** — Des canaux locaux bornés et propres à l'utilisateur relient Flutter, le tray et la CLI au moteur résident sans cloud ni port réseau ouvert.
- **Corrélation réseau locale (opt-in)** — Option désactivée par défaut (`network_correlation_enabled = false`) comptant uniquement les sockets TCP/UDP actifs par PID actif (`iphlpapi.dll` sous Windows, `/proc/net` sous Linux), sans inspection de paquets ; une activité réseau simultanée ne prouve jamais une transmission audio ou vidéo.
- **Carillons originaux synthétisés** — Alertes sonores sinusoïdales générées en mémoire avec temporisation anti-spam, sans fichier audio externe.
- **Conçu pour rester léger** — Le moteur résident et les protections ne dépendent pas de l'ouverture de Flutter. Consultez [`docs/ARCHITECTURE.md`](../ARCHITECTURE.md) pour les mesures documentées, le protocole et la méthodologie.

<br />

## Documentation et communauté

| Sujet | Lien |
| --- | --- |
| Guide utilisateur et commandes | [Utilisation et sécurité](../USAGE.md) |
| Installation, mises à jour et désinstallation | [Guide d'installation](../INSTALLATION.md) · [Distribution hybride](../HYBRID_DISTRIBUTION.md) |
| Design system et tokens UI | [Design system](../DESIGN_SYSTEM.md) |
| Protections individuelles par application | [Règles par application](../PER_APP_RULES.md) |
| Architecture technique | [Architecture](../ARCHITECTURE.md) |
| Signature, provenance et notes Defender | [Signature et sécurité](../SIGNING.md) |
| Limites par plateforme et qualification | [Validation](../VALIDATION.md) · [Notes de version v0.24.0](../RELEASE_0.24.0_NOTES.md) |
| Priorités et feuille de route | [Feuille de route](ROADMAP.fr.md) |
| Signaler un bug ou échanger | [GitHub Issues](https://github.com/Roman-Cuisset/miccamwatch/issues) |

Avant de publier un diagnostic dans une issue, masquez les noms d'utilisateur, chemins personnels et identités d'applications privées.

---

<div align="center">

<sub>
Distribué sous <a href="../../LICENSE">licence MIT</a> ·
<a href="https://miccamwatch.pages.dev/fr/">miccamwatch.pages.dev</a> ·
<a href="https://miccamwatch.pages.dev/fr/privacy">Confidentialité</a> ·
<a href="https://github.com/Roman-Cuisset/miccamwatch/releases">Versions</a> ·
<a href="https://github.com/Roman-Cuisset/miccamwatch/issues">Issues</a>
</sub>

</div>
