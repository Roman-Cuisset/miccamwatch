# Feuille de route de MicCamWatch

[English](../ROADMAP.md) · [Versions publiées](https://github.com/Roman-Cuisset/miccamwatch/releases) · [Documentation](https://miccamwatch.pages.dev/fr/documentation) · [Archives techniques](../ROADMAP-HISTORY.md)

MicCamWatch aide à savoir quand le microphone ou la caméra sont utilisés et à gérer leur protection dans les limites du système d’exploitation. Le projet se concentre sur les ordinateurs Windows, Linux et macOS. Le moteur natif Rust reste léger en arrière-plan et l’interface Flutter s’ouvre à la demande.

## Plan des versions

| Version | Objectif | Statut |
| --- | --- | --- |
| [v0.24.0](#v0240) | Refonte de l’interface et protections | Terminée et publiée |
| [v0.25.0](#v0250) | Automatisation et intégrations | Prévue |
| [v0.26.0](#v0260) | Distribution et accessibilité | Prévue |
| [v0.27.0](#v0270) | Détection et protection | Prévue |
| [v0.28.0](#v0280) | Performances et consolidation | Prévue |
| [v0.29.0](#v0290) | Préparation de la publication | Prévue |
| [v1.0.0](#v100) | Première version majeure stable | Soumise à qualification |

Aucune date de publication n’est fixée. Les travaux **conditionnels** dépendent de la faisabilité et de la qualification. Les **études** ne constituent pas un engagement de livraison. Les lots historiques clôturés sont consignés dans les [archives techniques](../ROADMAP-HISTORY.md).

### v0.24.0

La v0.24.0 est entièrement terminée. [Version GitHub et téléchargements](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.24.0) · [Notes de version et limites par plateforme](../RELEASE_0.24.0_NOTES.md)

- L’architecture hybride associe un moteur Rust natif, une CLI, une TUI et une icône native de zone de notification ou de barre de menus à une interface Flutter ouverte à la demande. L’interface refondue propose les modes simple et avancé et les thèmes clair, sombre et système.
- La surveillance du microphone et de la caméra restitue les observations disponibles sur chaque système. L’attribution aux applications dépend du collecteur natif et des permissions. Sur macOS, par exemple, l’activité d’une caméra peut être observée sans identifier l’application.
- Les protections individuelles du microphone et de la caméra sous Windows s’appliquent aux applications empaquetées compatibles. Les entrées Win32 classiques sont informatives et le blocage individuel équivalent est indisponible sous Linux et macOS dans cette version.
- Les notifications natives et les alertes sonores facultatives utilisent les services de la session graphique. La corrélation réseau locale facultative sous Windows et Linux compte les sockets des processus observés. Elle n’inspecte pas le contenu des paquets et ne permet pas d’établir qu’un flux audio ou vidéo a été transmis.
- La version comprend le diagnostic des périphériques occupés (`mcw busy`) et l’état de la protection coordonnée (`mcw privacy-lock status`). Les actions automatiques au verrouillage de la session sont facultatives et propres à chaque plateforme. Sous Windows, l’autorisation de la caméra doit être obtenue avant le verrouillage lorsqu’elle est nécessaire. Sous Linux, ces actions couvrent le microphone dans les sessions graphiques compatibles. Sous macOS, elles sont indisponibles.
- Les paquets sont publiés pour Windows x64, Linux x64 et ARM64, et macOS Intel et Apple Silicon. L’application et le centre de documentation couvrent l’anglais, le français, l’allemand, l’espagnol, le japonais, le chinois simplifié et le russe. Les README GitHub anglais et français, le site officiel et le centre de documentation multilingue sont terminés.
- Le manifeste WinGet v0.24.0 a été fusionné et correspond au MSI GitHub. Au moment de cette mise à jour, la source WinGet interrogée proposait encore la v0.23.0 comme dernière version disponible. [PR du manifeste WinGet](https://github.com/microsoft/winget-pkgs/pull/517433)

### v0.25.0

**Automatisation et intégrations**

- Ajouter des déclencheurs locaux lors des transitions d’activité du microphone et de la caméra. L’exécution des scripts choisis par l’utilisateur doit être activée explicitement et rester dans les permissions de son compte. Borner leur exécution et gérer leurs échecs sans interrompre la surveillance.
- Documenter et réutiliser le flux d’événements JSON existant pour les barres d’état sous Linux et macOS et pour une intégration locale facultative à OBS Studio (**priorité moyenne**). Le moteur résident reste la source unique des événements.
- Ajouter une action manuelle de verrouillage coordonné des protections prises en charge, avec autorisation native explicite et indication des résultats partiels.
- Ajouter des applications favorites, un accès rapide aux protections fréquentes et des préférences de notification par application qui complètent les réglages globaux existants (**priorité haute**).
- **Conditionnel** — Ajouter des raccourcis clavier natifs lorsque la plateforme le permet de façon sûre et fiable.

### v0.26.0

**Distribution et accessibilité**

- Préparer, valider et maintenir dans le dépôt les paquets Homebrew pour macOS et AUR pour Arch Linux. Leur soumission et leur publication dépendent de l’autorisation du propriétaire, des comptes externes ou accès mainteneur requis et de l’acceptation par chaque canal.
- **À étudier** — Évaluer les paquets DEB et RPM et le coût de maintenance de leurs modes de distribution.
- Améliorer les mécanismes de mise à jour existants, simplifier l’installation sous Linux et améliorer l’accessibilité graphique et clavier en s’appuyant sur le design system v0.24.0.
- Ajouter la sauvegarde, l’export et l’import locaux des préférences (**priorité moyenne**). Exclure des préférences portables les données de propriété des protections natives et les journaux de restauration des périphériques.

### v0.27.0

**Détection et protection**

- Améliorer l’attribution aux applications et approfondir le diagnostic des périphériques occupés. Améliorer les capacités Linux et macOS dans le cadre des API natives, des permissions effectives et des environnements qualifiés.
- **À étudier** — Évaluer des protections individuelles supplémentaires pour les applications Win32 classiques. Toute action prise en charge devra être appliquée de façon vérifiable par le système et permettre une restauration sûre.
- **Conditionnel** — Envisager le push-to-talk uniquement avec une implémentation sûre, fiable et respectueuse des permissions du système.
- Enrichir la recherche et les filtres existants de l’historique et ajouter un export CSV/JSON explicite des événements locaux conservés (**priorité haute**).
- Enrichir les profils existants par des options de personnalisation dans les limites des protections prises en charge et des permissions (**priorité moyenne**).

### v0.28.0

**Performances et consolidation**

- Optimiser le moteur résident Rust ainsi que le démarrage et la consommation de Flutter. Mesurer le CPU et la mémoire dans des scénarios reproductibles au repos, en activité et avec l’interface ouverte. Effectuer des essais prolongés et rechercher les fuites, puis comparer les résultats à une référence documentée.
- Ajouter des statistiques locales facultatives d’utilisation du microphone et de la caméra et des rapports locaux journaliers et hebdomadaires fondés sur l’historique conservé (**priorité moyenne**). Rendre visibles les lacunes d’observation et borner les traitements.
- **Conditionnel** — Retirer l’ancienne fenêtre native uniquement lorsqu’une solution de secours suffisante en cas d’échec de lancement est disponible et qualifiée sur les cibles prises en charge.

### v0.29.0

**Préparation de la publication**

- Mener un audit de sécurité approfondi, qualifier le matériel lorsque les équipements sont disponibles et traiter les problèmes signalés par les utilisateurs.
- Stabiliser les interfaces CLI et les contrats JSON/IPC. Vérifier les installations, migrations, mises à jour, restaurations et désinstallations via les points d’entrée pris en charge.
- Consolider la documentation, évaluer les fonctions facultatives selon les mêmes critères de qualification et préparer les preuves nécessaires à la publication de la v1.0.0.
- **À étudier** — Évaluer une intégration locale à Stream Deck avec les interfaces documentées et le matériel disponible. Cette étude ne conditionne pas la v1.0.0.

### v1.0.0

La première version majeure stable doit être fiable, légère, sécurisée, documentée et maintenable sur les cinq cibles desktop. Sa publication dépend des preuves suivantes pour le candidat réel.

| Domaine | Preuves requises |
| --- | --- |
| Couverture des plateformes | Une matrice de qualification pour les cinq cibles consigne les systèmes et matériels, les capacités attendues, les résultats observés et les cas non pris en charge ou non testés. Les capacités annoncées se limitent à ce que les preuves établissent. |
| Installation et restauration | Les vérifications d’installation neuve, de migration et de mise à jour prises en charge, de restauration et de désinstallation réussissent pour les modes de distribution publiés. Les résultats identifient le candidat exact et vérifient, le cas échéant, la conservation des préférences et de l’état des protections détenues. |
| Sécurité et confidentialité | L’audit couvre les permissions, l’IPC local, les intégrations et la propriété des protections. Les constats bloquants sont corrigés et les corrections vérifiées. Le refus d’autorisation, l’application partielle des protections et la restauration sont exercés sur les plateformes compatibles. |
| Performances et fiabilité | Des mesures reproductibles consignent l’environnement, la charge et la compilation. Le CPU, la mémoire, le démarrage de Flutter et le fonctionnement prolongé sont comparés à une référence qualifiée. Les régressions qui bloquent la publication sont corrigées et les corrections vérifiées. |
| Interfaces et ergonomie | La compatibilité des contrats CLI, JSON et IPC publiés est vérifiée. Les parcours essentiels de surveillance, protection et restauration sont vérifiés là où ils sont pris en charge. L’accessibilité clavier et la couverture des sept langues sont documentées. |
| Documentation de publication | Les deux README, le site et la documentation correspondent aux fonctions, modes de téléchargement et limites du candidat. Chaque paquet publié peut être relié au candidat qualifié et à ses métadonnées de vérification. |

## Engagements permanents

- Conserver le moteur Rust résident léger, l’interface Flutter à la demande et les points d’entrée natifs. Faire évoluer le design system v0.24.0 de façon cohérente et maintenir les cinq cibles et les sept langues.
- Garder MicCamWatch gratuit et open source sous [licence MIT](../../LICENSE), sans télémétrie, serveur ni compte cloud obligatoire. La surveillance ne requiert aucun enregistrement audio ou vidéo.
- Exiger une autorisation explicite pour les actions privilégiées. Respecter les permissions et protections des systèmes et documenter les limites propres à chacun ainsi que les états inconnus.
- Donner la priorité à la sécurité, à la fiabilité et à la confidentialité. Garder les extensions facultatives, locales et économes en ressources. Continuer à optimiser les ressources en préservant la qualité.
- Maintenir la documentation, les deux README et le site officiel à chaque publication. Regrouper les travaux compatibles pour limiter les missions, les compilations et la consommation de quotas IA tout en conservant la qualification nécessaire.

[Documentation du dépôt](../README.md) · [Architecture](../ARCHITECTURE.md) · [Rapports de qualification](../VALIDATION.md) · [Historique des versions](../RELEASE_HISTORY.md) · [Archives techniques](../ROADMAP-HISTORY.md)
