# Phase 3 : backend macOS 15+ et validations restantes

**Lecture du journal :** les sections anciennes ci-dessous conservent l'état,
les défauts et les limitations de leur époque ; elles ne décrivent pas toutes
la source actuelle. Le dernier état publié est `v0.17.0`, tag immuable sur
`d1b8557f827e102df20c33dbac4ec99badba7d1a`. Le bloc final décrit la livraison
logiciel/native et ne remplace aucune preuve historique par une validation
matérielle nouvelle.

Les backends Linux/macOS de la PR #1 sont intégrés à `main`. [La répétition release 36682926446](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/36682926446) a réussi pour Windows, Linux x64 Ubuntu 22.04, macOS 15 Apple Silicon et Intel : archives extraites exécutées, helper Swift embarqué, CLI, arrêt SIGINT et MSI Windows. Le runner Apple Silicon était sous macOS 15.7.9. Les paquets Linux/macOS de v0.14.0 restent expérimentaux : cela ne prouve pas les transitions de micro/caméra physiques. Ne pas annoncer ces preuves matérielles.

## État après implémentation de la phase 3

- `src/platform/linux.rs` respecte `CaptureCollector` : graphe PipeWire réel, PID application rapproché du `pipewire.sec.pid` authentifié du Client puis validé dans `/proc`, V4L2 uniquement `Ready` pour FD ouvert. `src/watcher/unix.rs` distingue couverture dégradée et interruption d'observation ; les commandes CLI et SIGINT ont été exécutés sous Linux et sur runner macOS. Les contrôles Windows restent rejetés sur Unix.
- Sur `serveur@serveur-asus`, PipeWire 1.0.5 était joignable et `mcw devices --json` a listé `/dev/video0` et `/dev/video1`. `mcw status --json --include-ready` a rapporté l'audio `healthy`, la vidéo `degraded` (des FD `/proc` inaccessibles), sans accès observé ; `doctor` a émis `warning` pour la vidéo, `watch --json` s'est arrêté proprement par SIGINT. Une connexion PipeWire volontairement invalide via `PIPEWIRE_REMOTE` a donné `Unavailable` et des erreurs dans `doctor`, sans interrompre le serveur.
- Une source virtuelle temporaire créée avec `pw-loopback` et consommée par `pw-record` a vérifié sur `serveur-asus` : absence d'accès → `Active` avec PID authentifié du recorder → arrêt ; `watch` a émis START et STOP pour ce PID. Les processus temporaires ont été arrêtés. Aucun micro matériel n'est exposé, la caméra `/dev/video0` reste inaccessible ; transitions physiques et redémarrage réel de PipeWire restent non vérifiés.
- `src/platform/macos.rs` et `native/macos_capture.swift` utilisent CoreAudio et AVFoundation sans capture intrusive : identité micro vérifiée via `libproc`, caméra toujours `pid: null`, application inconnue, décision `Unknown`, santé caméra `Degraded`. Le helper embarqué a réellement compilé et tourné sur les runners macOS 15 Apple Silicon et Intel ; 23 tests macOS et 28 tests Linux natifs ont réussi. Windows : 65 tests locaux, CI complète avec audit et MSI réussie. XDG/HOME et verrouillage historique restent portables ; le tray Windows a été réparé séparément.

## Ordre de validation avant publication

1. Préserver la CLI commune, le schéma JSON, les tests Windows, le backend Linux existant et les refus des actions Unix non implémentées. Ne pas remplacer `Unavailable` par un instantané vide sain ; ne pas fabriquer de PID caméra, de blocage, de mute ou de notification macOS.
2. Maintenir la CI multi-OS verte ; build et smoke macOS 15 Apple Silicon/Intel ont réussi. La cible minimale 15.0 du helper ne constitue pas un test de chaque version mineure. Ne pas contourner les erreurs SDK en ignorant le helper ou en simulant une observation.
3. Compléter les scénarios matériels macOS : API/TCC refusé, périphériques absents ou déconnectés et flux réels. Les commandes `status`, `devices`, `doctor`, `watch` et SIGINT sont déjà vérifiées sur runner sans matériel. Une panne doit donner `Degraded`/`Unavailable`, pas un faux inactif ; caméra toujours sans PID ni application attribuée, `--kill-unauthorized` refusé.
4. Exécuter tests et scénarios macOS sur un vrai Mac avec micro et caméra si accessible : repos → capture → arrêt, app distincte pour la caméra, autorisation refusée, déconnexion et reprise. Vérifier `watch` et `doctor` pendant chaque transition. Un runner CI sans périphérique prouve build/API/erreurs, **pas** la détection matérielle. Sans Mac équipé, documenter exactement les transitions non observées et conserver le statut expérimental des paquets macOS.
5. Conserver le reliquat Linux : sur un hôte autorisé à utiliser les périphériques, vérifier flux micro/caméra réels, PID, arrêt, capture ouverte mais inactive, redémarrage PipeWire, débranchement et permissions. Sur `serveur-asus`, le compte SSH n'a pas accès à `/dev/video0` et aucun `Audio/Source` matériel n'a été observé : ne pas transformer les tests synthétiques en preuve matérielle ni modifier les permissions sans accord. Aucune nouvelle fonctionnalité Linux n'est demandée par défaut.

## Invariants Linux à conserver

- Audio `Active` : flux PipeWire et source `running` reliés par lien `active`, identité PID vérifiée dans `/proc`. Vidéo `Active` : même preuve de graphe ; un FD `/dev/video*` ouvert n'est qu'un signal `Ready`/faible confiance et la possibilité d'un contournement V4L2 dégrade la couverture.
- Serveur PipeWire indisponible ou permissions `/proc` limitées : santé explicite, jamais vide et sain. `watch` n'invente pas de STOP à la perte du collecteur ; SIGINT ferme proprement. La CI Ubuntu compile, teste, vérifie Clippy et construit en release, mais ne remplace pas les scénarios sur matériel.

## Backend macOS : contrat et critères d'acceptation

- **Microphone, macOS 15+** : consulter et vérifier dans le SDK cible `AudioHardwareSystem.processes`, `AudioHardwareProcess.isRunningInput` et `pid`. `isRunningInput == true` prouve un flux d'entrée pour le processus exposé par CoreAudio ; rapprocher le PID d'une identité d'instance fiable avant toute attribution stable. Si cette identité ou la propriété manque, conserver l'activité observée sans inventer d'instance, et dégrader la santé selon la perte de couverture. Un périphérique présent ou une permission TCC ne prouve pas un flux.
- **Caméra** : `AVCaptureDevice.isInUseByAnotherApplication` signale l'utilisation par **une autre** application, sans identité de celle-ci. Si la propriété vaut `true`, l'observation par périphérique conserve `pid: null`, application inconnue, `EnforcementDecision::Unknown` et preuve de l'API ; le collecteur reste `Degraded` puisque l'usage par l'application elle-même et la couverture d'un environnement non interactif ne sont pas confirmés. Vérifier ce signal sur caméra physique, caméra virtuelle et partage multi-apps avant de revendiquer une détection matérielle. Ne jamais ouvrir la caméra pour fabriquer de l'activité ou contourner TCC.
- **Intégration** : `PlatformMonitor` implémente `CaptureCollector`, fournit inventaire et diagnostic et alimente le watcher Unix sans STOP mensonger lors d'une panne. TUI, tray, autostart, notifications, contrôle matériel et updater macOS restent désactivés. Tests, compilation helper et smoke CLI natifs ont réussi sur le runner macOS ; les transitions physiques restent à vérifier.
- Sources Apple consultées : [processes](https://developer.apple.com/documentation/coreaudio/audiohardwaresystem/processes), [isRunningInput](https://developer.apple.com/documentation/coreaudio/audiohardwareprocess/isrunninginput), [pid](https://developer.apple.com/documentation/coreaudio/audiohardwareprocess/pid), [isInUseByAnotherApplication](https://developer.apple.com/documentation/avfoundation/avcapturedevice/isinusebyanotherapplication). Vérifier les disponibilités dans le SDK utilisé.

## Livraison de la phase 3

- Modifications ciblées du backend et du watcher macOS, tests comportementaux pertinents ; Windows et Linux sans régression. Exécuter formatage, Clippy, tests, build et scénarios CLI sur chaque OS accessible ; distinguer compilation croisée, CI réelle et essai matériel.
- Mettre à jour README et `docs/ARCHITECTURE.md` avec une matrice par OS **et par ressource** : `Active`, `Ready`, PID, santé, permissions, notifications, tray et limites de version. Ne pas présenter le support macOS ou Linux matériel comme validé sans les observations correspondantes.
- Rapport final : commandes et résultats observés, SDK et version macOS, modèle des appareils, transitions réellement constatées, refus TCC, couverture CI, limites et prérequis restants. Ne pas publier de binaire macOS sur la seule base d'un build. Android reste hors périmètre ; `mcw update` reste désactivé sur Unix, où les archives natives s'installent manuellement après vérification de `SHA256SUMS`.

## Preuves et décisions de portée retenues pour 0.15.0

- Portées explicitement approuvées : Linux mute/restauration des sources de
  session PipeWire, sans déni global ALSA/V4L2 ; macOS mute INPUT uniquement
  lorsqu'il est inscriptible et profil caméra possédé approuvé manuellement.
  Aucune promesse de blocage universel du micro macOS. Observation du
  verrouillage macOS par API publiques seulement : Unknown, enable refusé.
- Canal de publication approuvé : `v0.15.0` Unix en prerelease, jamais stable
  latest sans Windows. Installer avec `--version v0.15.0` ; `v0.14.0`, ses
  artefacts Windows et les consommateurs `/releases/latest` restent préservés.
  Publication/installation Windows nouvelle retenue ; aucun contournement
  Defender, rétablissement de quarantaine, certificat fictif ou verdict AV.
- [Dry run natif 37270375386](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37270375386)
  réussi : Ubuntu 22.04/PipeWire 0.3.48, macOS 15.7.9 ARM/Intel, SDK 15.5,
  Swift 6.1.2 en mode Swift 5, cible 15.0 ; format/Clippy/tests/builds,
  CLI extraite, sept langues et aides directes, TUI, vrais tray/menu bar,
  autostart possédé, son accepté par API, bundle SPDX et provenance.
  Linux : notification visible et START schema-3 livré à journald ; panne
  PipeWire réelle sans faux START/STOP. macOS : vrai NSSound et LaunchAgent.
- [CI Windows 37267498847](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37267498847) :
  99 tests, audit et MSI natif per-user install/uninstall réussis en runner.
  Sur le poste Windows, capture C270 temporaire observée hors ktalk :
  121 frames jetées, Camera Active, PID inconnu conservé, START/STOP ;
  aucune conservation média. Mise à jour du PE CLI mappé : deux renames
  récupérables avec bref trou de pathname, tray remplacé atomiquement.
- `serveur-asus` réel, PipeWire 1.0.5 : PID Client authentifié, source virtuelle
  active, mute False→True→False confirmé indépendamment, source prémutée
  préservée, sélection TUI puis K/Esc/Q sans terminaison, STOPPED humain
  explicitement « dernière observation ». Fixtures et processus possédés retirés.
- Limites non revendiquées : MacBook M1 Pro/macOS 27 sans accès distant ni
  runner configuré ; capture physique Linux/macOS, effet matériel du mute
  INPUT/profil caméra, transitions lock/unlock, autorisation notification
  macOS et audibilité des haut-parleurs. Les runners sans matériel ne
  prouvent pas ces scénarios. L'attribution INPUT Sound/Telegram reste
  inconnue : les devices OUTPUT CoreAudio ne la prouvent pas.
- Les modifications utilisateur du TUI et de ce handoff sont préservées ;
  `WATCHDOG.yml` n'est pas inclus dans les commits de cette livraison.

### Canal final approuvé : v0.15.1

Le tag nouveau `v0.15.0` reste immuable et non publié. Son smoke associait
incorrectement un scan complet dégradé de shutdown à une période indisponible.
Le test distingue maintenant cette frontière, conformément aux invariants
ci-dessus ; aucun changement de production n'est masqué. L'utilisateur a choisi
la nouvelle prerelease Unix `v0.15.1` (`--version v0.15.1`) plutôt que déplacer
le tag. Stable/latest `v0.14.0` et les anciens artefacts restent inchangés.

### Publication et vérification finales de v0.15.1

- Prerelease Unix publiée :
  https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.15.1
  via le run natif vert `37299861471`. Trois archives Unix, SPDX et SHA256SUMS ;
  aucun nouveau ZIP/MSI Windows. API `latest` reste `v0.14.0` ; tag `v0.15.0`
  inchangé, sans release/artefacts.
- Migration publique réelle `v0.14.0` → `v0.15.1` verte sur Linux x64,
  macOS ARM et Intel, avec bash/zsh/fish :
  https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37301377449
  PATH interactif/login et consentement, refus d'exécutable actif, échecs sans
  corruption, préférences/historique et désinstallation possédée exercés.
- Trois archives et SPDX vérifiés par SHA256SUMS/digests API et attestations
  du workflow release, commit exact et ref `refs/tags/v0.15.1`. Le manifeste
  SHA256SUMS n'est pas lui-même attesté.
- SSH réel : upgrade bash, nouveaux shells et désinstallation dans un préfixe
  temporaire privé ; `mcw update` garde `0.15.1`, ne rétrograde pas vers stable
  `0.14.0`. Bannière système bash laissée intacte ; aucun paquet zsh/fish ajouté.
- CI Windows du commit publié verte : 99 tests, audit et MSI per-user natif,
  https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37299189617
  sans publication/installation nouvelle sur le poste utilisateur ni verdict AV.
- Le smoke ne fige plus les diagnostics doctor sur la liste des collecteurs ;
  ses vrais contrôles JSON et lifecycle restent exercés. Les limites matérielles
  macOS 27/INPUT/caméra/profil/TCC/verrouillage/audio restent celles ci-dessus.

## État final avant nouvelles fonctions — source 0.16.0

Ce bloc décrit l'état courant et supplante les limites historiques du footer
ci-dessus. L'implémentation accessible est terminée et exercée ; les seuls
scénarios non certifiés sont les effets physiques/sessions explicités plus bas.
Ne pas les convertir en succès parce qu'un runner n'a pas le matériel.
Les notes et travaux utilisateur précédant ce footer restent préservés.

### Source, vérifications et canaux

- Branche : `work/native-parity-20261003`. Code vérifié :
  `8be1f1b78a907fbeaa47c60e3995369974212588`.
- [Dry run natif 37429480145](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37429480145)
  vert sur Linux x64, macOS Apple Silicon et Intel : format, Clippy strict,
  tests, builds debug/release, véritables CLI/PTY/tray/menu bar, lifecycle,
  bundle SPDX/SHA256SUMS et attestations. Linux : 74 tests bibliothèque + 1 CLI,
  contrôle micro virtuel, vrais menu/notification inspectés visuellement,
  restauration après SIGTERM/SIGKILL et frontières root/utilisateur vérifiées.
- [CI complète 37429482692](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37429482692)
  verte sur ce même code, y compris Windows : tests, audit Rust, build release
  et installation/désinstallation MSI per-user natifs.
- [Migration publique 37422717465](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37422717465)
  verte : `v0.14.0` → `v0.15.1`, bash/zsh/fish, Linux x64 et deux architectures
  macOS, consentement/PATH, erreurs sans corruption et désinstallation possédée.
- Canal maintenant approuvé par l'utilisateur : `v0.16.0` stable **latest** sur
  `main`, avec ZIP/MSI Windows et trois archives Unix. `v0.14.0`, `v0.15.1` et
  le tag `v0.15.0` restent immuables ; aucune ancienne release n'est remplacée.
  `WINDOWS_RELEASE_APPROVED=true` autorise cette publication complète, pas un
  certificat de signature ni un verdict antivirus. La preuve publique de
  publication/migration est consignée séparément après génération des artefacts.
- Windows local reste la paire réelle CLI/tray `0.15.1`, issue de la source
  publiée `7d1e3dc17a6171b521a2f53b3cfebe663425ceb0` : CLI/TUI/tray/update
  exercés, autostart possédé préservé, scans Defender réels terminés aux chemins
  installés avec protections actives. Pas de signature/certificat inventé,
  exclusion, restauration de quarantaine ni verdict AV universel.
  Voir [SIGNING.md](SIGNING.md) pour les digests et limites exactes.

### Caméra USB Linux : validation matérielle terminée

- `serveur-asus`, UID 1000, noyau `7.0.0-28-generic`, PipeWire `1.0.5` :
  webcam USB `13d3:5a11`, configuration unique, interfaces `1-6:1.0`/`1-6:1.1`
  initialement `uvcvideo`.
- Archive de source `e4886c345c656c430c589893fceec95cf2838d6e` réellement
  vérifiée par SHA-256 et provenance GitHub, puis re-vérifiée après transfert :
  `2fb1dbabeb5f297317c3fc99c32164b2cc3485646573a3f40b58d07541e4b86a`.
- Installation root explicitement revue, aucune action caméra implicite.
  Annulation Polkit : tous les bindings et nœuds vidéo inchangés.
- CLI non-root, véritable agent Polkit utilisateur enregistré et mots de passe
  administrateur frais : block révoque une capture FFmpeg déjà active
  (`VIDIOC_DQBUF: No such device`), supprime les deux nœuds vidéo et refuse
  une nouvelle capture même en root. Bluetooth, Ethernet et hubs inchangés.
- Allow avec nouvelle approbation Polkit restaure exactement les deux drivers
  originaux et les nœuds ; cinq images YUYV 640x480 capturées à nouveau vers
  `null`. Aucun média conservé. Un cycle sudo séparé vérifie aussi block répété
  sans adoption d'un état extérieur.
- L'agent interne de `pkexec` échoue sur cet hôte avec `No session for cookie`,
  également hors MCW ; redémarrer le daemon n'a pas corrigé ce défaut.
  L'agent standard `pkttyagent` non privilégié enregistré pour le PID CLI
  fonctionne. Aucune règle d'autorisation, PAM, permission ou compte assoupli.
  Un agent fonctionnel est un prérequis, pas un contournement de Polkit.
- Après allow : journal vide, retrait root possédé réussi, helper/policy/receipt
  et cache/journal vides retirés, inode du verrou permanent préservé.
  Candidats privés, configuration isolée et agent temporaire retirés.
  Aucun helper expérimental laissé installé ; bindings physiques restaurés.

### Mute PipeWire : défaut systemd corrigé et vérifié

- Le socket activé par systemd expose le PID du gestionnaire utilisateur
  (`1021`), pas l'exécutable PipeWire. L'ancien code échouait sur son
  `/proc/1021/exe` inaccessible.
- `procfs::verify_peer_instance` vérifie UID et génération PID/starttime sans
  exiger cet exécutable ; boot/socket/core cookie/node serial restent épinglés.
  L'identité complète des processus de capture n'est pas relâchée.
  Régression permanente avec vrai processus non-dumpable et refus du mauvais UID.
- Archive corrigée `8be1f1b`, SHA-256
  `df7c4700ad34d1c141dbdf806c044f15972de511f80460d48b9b82a55383d966`,
  provenance et transfert vérifiés. Sur le socket réel : doctor passe de
  l'erreur à exit 0, source virtuelle silencieuse False→True→False confirmée
  indépendamment par `pw-dump`, original prémuté maintenu après restore.
  Zéro état original retenu et zéro restauration en attente ; source retirée.
  Cela ne prouve pas un mute physique, ni un déni global ALSA.

### Correction macOS : preuves et limites

- Telegram/macOS 27 : AVFoundation restait false, CoreMediaIO 0→1→0 et
  FaceTime HD Camera START/STOP dans le build corrigé de l'ami : preuve rapportée
  par l'ami, pas un scénario rejoué par le mainteneur.
- Source `0.16.0` : inventaire AVFoundation passif, activité CoreMediaIO publique,
  état nullable/unknown conservé, aucune fausse inactivité ni faux STOP ;
  PID/client inconnus, confiance medium, couverture dégradée, aucune frame lue
  et aucune attribution/enforcement par application inventée.
- Builds et surfaces macOS natifs exercés ; preuve observée macOS `15.7.9`,
  SDK `15.5`, ARM/Intel. Inventaires système et MCW séparés : zéro caméra sur
  runners ; ce n'est pas une réfutation du défaut matériel de l'ami.
  [PR #2](https://github.com/Roman-Cuisset/miccamwatch/pull/2) conserve le crédit
  anglais correct. Les fichiers bruts `debug_macos/*` ne sont pas publiés.

### Portées finales et seules preuves restant inaccessibles

| Contrôle | Linux | macOS |
| --- | --- | --- |
| Micro | Mute/restauration des sources de la session PipeWire ; pas de déni ALSA/autres sessions. | INPUT uniquement lorsqu'il est inscriptible ; pas de blocage universel. |
| Caméra | USB/UVC conforme, autorisation explicite, restauration possédée ; cycle physique vérifié ci-dessus. | Profil Restrictions possédé à approuver/retirer manuellement ; effet matériel non exercé ici. |
| Verrouillage | Session graphique logind locale nécessaire ; aucun block caméra automatique au lock. | État public Unknown, activation lock-policy refusée ; aucun mécanisme privé ajouté. |
| Attribution | PID PipeWire authentifié avec identité complète quand observable ; V4L2 direct reste limité. | Activité caméra par device, client/PID unknown ; identité INPUT non garantie pour Sound/Telegram. |

- Linux : aucun microphone physique exporté ; seule session seat0 observée =
  greeter lightdm, pas une session graphique utilisateur testable. Mute physique,
  vrais lock/unlock et audibilité ne sont pas certifiables depuis cet accès SSH.
- MacBook M1 Pro/macOS 27 : pas d'accès Mac SSH ni runner auto-hébergé fourni.
  INPUT physique, caméra/profil approuvé, autorisation notifications/TCC et
  audibilité restent non exercés. Actions natif couvre le logiciel, pas ce matériel.
- Aucun développement accessible ni scaffold n'est laissé à terminer.
  Les nouvelles fonctions peuvent partir de cette base testée, dans ces portées ;
  ne pas transformer les limites ci-dessus en promesse de parité universelle.
- Travaux utilisateur TUI/handoff et `WATCHDOG.yml` préservés. `secrets.env`
  exclu par `/secrets.env` dans `.gitignore`, non suivi ; mot de passe jamais
  affiché, mis en argument de commande ou committé.

## Publication stable latest v0.16.0 — 2026-10-06

- Autorisation utilisateur ultérieure : fusionner dans `main` et publier
  `v0.16.0` stable/latest, Windows compris. PR #2 fusionnée :
  `0e7cc9c97d6cb926ad61ab2b26a25ae85096638a`.
- Tag immuable `v0.16.0`, source `9515fb664ac0c75601ebf6b8321b6954666faec9`.
  [CI main 37435307905](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37435307905)
  verte sur Windows/Linux/macOS ARM/Intel avant création du tag.
- [Release 37437092551](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37437092551)
  verte ; [release publique](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.16.0)
  publiée à `2026-10-06T08:42:55Z`. API latest : ID `404493096`,
  `draft=false`, `prerelease=false`, sept assets complets.
- ZIP/MSI Windows, trois archives Unix, SPDX, SHA256SUMS téléchargés et vérifiés
  contre les digests API ; six payloads/SBOM également contre le manifeste et
  les attestations GitHub, workflow release/source/ref/runner hébergé exacts.
  Le manifeste n'est pas séparément attesté.
- Migrations publiques par l'installateur courant, bash/zsh/fish et trois
  architectures : depuis [v0.14.0](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37438076601)
  et [v0.15.1](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37438076504),
  toutes vertes. Default du workflow natif désormais `v0.16.0`.
- Sur Linux SSH réel, installation sans `--version` résout bien latest 0.16.0.
  **Limite de migration :** `mcw update` Linux 0.15.1 embarque l'ancien
  installateur à trois fichiers et refuse le nouveau paquet à six fichiers.
  Refus exercé : CLI 0.15.1 préservée. Relancer l'installateur public courant
  avec le même préfixe migre réellement vers 0.16.0 ; le nouvel updater
  confirme ensuite up-to-date. Ne pas prétendre que l'ancien updater migre seul.
- Windows : véritable updater 0.15.1 → 0.16.0 dans un préfixe portable privé,
  deux EXE identiques au ZIP public ; second appel up-to-date, valeurs HKCU
  autostart inchangées. Pendant la vérification, la paire réellement installée
  a été observée en 0.16.0, avec les deux hashes du ZIP public. L'origine de
  cette mise à jour concurrente n'est pas observée ; ne pas l'attribuer au smoke
  privé. Le nettoyage n'a restauré/remplacé aucun fichier installé utilisateur.
  ZIP/tray et MSI install/remove natifs également exercés dans Actions.
- Aucun certificat configuré : les deux EXE et le MSI sont `NotSigned`.
  Defender actif, signature `1.459.568.0`, scan privé exact 1000/1001 terminé,
  zéro événement 1116/1117 dans l'intervalle observé ; pas un verdict Microsoft
  ni une garantie AV universelle. Aucun contournement de protection.
- Anciennes releases/tags immuables ; aucun secret, debug brut ou travail local
  utilisateur publié. Les limites matérielles précédentes restent inchangées.

## Patch stable/latest v0.16.1 — 2026-10-06

Ce bloc supplante l'état de publication v0.16.0 ci-dessus, pas ses preuves
historiques ni les limites matérielles.

- [Release publique v0.16.1](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.16.1),
  tag immuable sur `7b134e3500860bd185ddc3955107b8082d414e78`.
  [CI main](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37487806861)
  et [publication native](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37493346742)
  vertes sur Windows/Linux/macOS ARM/Intel.
- API latest/tag : stable, non draft, sept assets complets. Assets téléchargés,
  digests API et six entrées du manifeste vérifiés ; six attestations GitHub
  authentifiées avec workflow release, source/ref exacts et runners hébergés.
- [Migration publique v0.16.0](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37495128116)
  verte : Linux x64, macOS ARM/Intel, bash/zsh/fish, bootstrap macOS standalone
  et updater corrigé contre les vrais assets HTTPS. L'ancien binaire macOS
  extrait doit passer une fois par l'installateur public `--update-portable` ;
  il ne peut pas acquérir la correction avec son updater embarqué refusant.
  Commandes et limites de propriété/layout dans le README.
- Remplacement macOS en place hors `bin` : permissions/quarantaine conservées,
  cible en cours d'exécution refusée, aucune création de receipt/PATH/autostart,
  hash/identité vérifiés. Rollback SIGTERM exact et modifications concurrentes
  préservées, avec backup conservé quand son retour serait destructif.
- Menus natifs compacts sur les trois OS avec détails complets séparés :
  Win32 560/562 px à 125 % de DPI, XFCE 399/398 px Latin/CJK, AppKit 240 pt.
  Boutons `top` adaptatifs : sept langues, clavier/souris, fenêtres réduites
  et contrôles indisponibles exercés sur chaque OS.
- Windows : updater public réel 0.16.0 → 0.16.1 dans un préfixe privé ;
  les deux EXE égalent le ZIP public, deuxième appel up-to-date.
  EXE/MSI téléchargés `NotSigned`, aucun nouveau verdict/scan Defender revendiqué.
- Default du workflow d'installation publique désormais v0.16.1.
  Roadmap actualisée ; P1-UPGRADE demeure partiel, aucune autre phase clôturée.
  Pas de mesure RAM <15 Mo, Linux ARM64, Homebrew/AUR/Winget ou contrôle nouveau.

## Livraison 0.17.0 — Windows-first, qualification native validée

P1-RAM/P1-RESTORE sont **Publiés avec validation logiciel/natif**, sans
certification physique. [Stable/latest v0.17.0](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.17.0)
est publié ; les pins d'installation passent à cette version. Aucune signature
Windows ni notarisation Apple nouvelle n'est revendiquée. Homebrew/AUR/Winget/
ARM64 et les autres lots de roadmap demeurent ouverts.
Contrat détaillé : [Architecture de protection](ARCHITECTURE.md#candidate-0170-windows-first-protection-contract).

### Portées livrées et invariants de migration

- Windows a été explicitement choisi en premier pour la protection persistante.
  L'intention manuelle micro appartient au broker natif jusqu'à `unmute`
  explicite ; fermer `top`/tray ne la relâche pas. Pas de service login/autostart
  implicite. Origine, génération et token automatiques par endpoint ; priorité
  d'une action manuelle plus récente, readback et release-pending en cas d'échec.
- Intention demandée, état SDK effectif et capture observée restent indépendants.
  Mute logiciel n'est pas déni exclusif/ASIO/driver/hardware. GUID de contexte
  CoreAudio consultatif, `SetMute` même valeur/`S_FALSE` sans callback possible :
  pas d'attribution exacte Ktalk/Audition ni de détection de toute intention
  externe invisible, pas de frontière absolue d'ownership/sécurité.
- Caméra Windows : Block global même à zéro/1 000 appareils, helper temporaire
  UAC pour arrivées futures ; Allow restaure uniquement les changements possédés.
  Une caméra absente n'est ni inventaire attendu ni erreur en soi. Fenêtre brève
  d'enforcement à l'arrivée, restart/veto/unknown/partiel restent visibles.
  Journal admin protégé ; aucun import d'ownership legacy non signé.
  `camera allow --restore-legacy INSTANCE_ID` = action explicite mono-cible,
  nouvelle UAC et validation de classe caméra, pas exception Logitech.
- IPC partagé à capacités fixes : SID/session/data-dir hash exacts, identité
  native/birth time authentifiée, contrôle borné, pas de chemin/device arbitraire
  en RPC normal. Admin alternatif : délégation QUERY-only, pas token-use ou kill.
- Avant remplacement binaire, release micro/caméra explicite et restauration
  achevée ; fermer l'UI ne suffit pas. Pas de release implicite par l'updater.
  Le portable Windows 0.17.0 réserve les deux request locks et ressources
  natives avant stop/swap ; propriétaire actif/étranger, intention/token,
  release-pending et journals illisibles/corrompus/non supportés refusent.
  Les reçus protégés caméra requested/owned/unfulfilled bloquent ; l'ancien
  historique non signé `restore_on_arrival` owed-only, seul, ne bloque pas un
  update autrement permis et reste inchangé pour recovery explicite, sans
  acquérir d'autorité privilégiée.
  Readiness en lecture seule sans collector/helper/mutation SDK ; réservation
  swap/rollback, reprise avant rollback après échec restart. Si protection
  reprise, rollback refusé et backups préservés ; no-op paire identique sans
  réservation de remplacement. MSI externe/manuelle n'est pas protégée par ce
  mécanisme portable : release préalable explicite reste obligatoire.
- Linux/macOS conservent leurs contrôles one-shot approuvés, sans propriétaire
  Windows fictif : session PipeWire, INPUT writable et profil manuel macOS,
  helper USB Linux explicite, pas de déni global ALSA/V4L2 ou matériel universel.

### Bornes et preuves locales réelles

- Le lecteur PipeWire 0.17.0 est streaming borné (stdout/stderr, graphe,
  deadlines) ; dépassement/blocage/erreur = santé explicite et lacune, pas STOP.
  Files UI/notifications/caches bornés ; six boutons TUI dans une seule rangée
  horizontale, représentation compacte en terminal étroit.
- Windows local source `fe86151` : Clippy strict feature, deux suites natives
  et build release réussis (160 lib +1 main, 1 visuel ignoré), huit tests IPC
  natifs réels réussis. ConPTY sept langues à 120/150/40/20 colonnes avec
  refresh/souris/quit ; hitbox hors Quit à 150 colonnes et rendu FR150 inspecté.
  Absence normale du helper, erreurs natives et réservations update rebâties.
  Fixture native isolée : pipes du parent terminé retenus jusqu'à la fin d'un
  enfant de cinq secondes ; lancement sans héritage → EOF en 0,282 seconde.
- Inventaire Windows read-only : un micro actif annonçant hardware mute et une
  caméra présente ; aucune mutation physique ni capture nouvelle. Dernière
  comparaison ressources `fe86151`/stable functional/completed true :
  **15 Mo non atteints**, sans garde/tray actif. Chiffres RAM/CPU/latence et
  lacunes d'échantillonnage dans la
  [table canonique](ARCHITECTURE.md#local-candidate-evidence-and-remaining-qualification).
- Linux : fixture PipeWire privée réellement exercée, unmute externe encore
  présent après cinq secondes ; fixture nettoyée sans accès audio physique.
  macOS : limitations candidates source seulement, pas nouvelle preuve physique.

### Qualification validée et limites restantes

La [CI main native `32f87cd`](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38051530685)
est verte sur Windows/Linux/macOS ARM et Intel : TUI multilingue, menus/détails,
IPC fini, propriétaires Windows sans conhost sur runner vide, packaging/MSI et
bootstrap Unix. Les quatre comparaisons RAM/CPU baseline/candidat ont terminé
et sont qualifiées. Les anciens échecs Quit de la référence macOS ARM restent
conservés ; le gate candidat explicite ne transforme pas une référence échouée
en comparaison réussie. Les deux suites Windows comprennent 161 tests lib +1
main ; le visuel ignoré est exercé par le harness natif. Test ACL admin→medium
passé sans élargissement des permissions. Recovery legacy ciblé UAC achevé,
client medium status exit 0 et aucune nouvelle UAC.

La requalification [native `29db092`](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38055262096)
est également verte sur les quatre targets après correction de la course
readiness AppKit/serveur stop. Contrôles stop et sorties tray Linux/macOS à 0,
comparaisons ressources qualifiées et preuve composée Windows réussie ; ancien
échec candidat conservé dans Architecture et journal, pas transformé en succès.

Qualification composée réelle : deux gardes + top/tray, tous les rôles présents
à chaque sample ; fermeture UI sans release, release explicite et cleanup
réussis. Médianes **42,820/43,516 Mo**, gardes seules 27,922 Mo ; pic scénario
complet 56,041 Mo. **15 et 30 Mo non atteints en scénario composé** ; 30 Mo
reste une référence, pas un seuil dur. Tableaux et limites canoniques dans
Architecture : RSS partagé, enfants brefs, CPU lower-bound et gaps explicites.
Source intégrée main, commit de validation avant tag et release publique native
réussis. Les observations de publication sont consignées ci-dessous sans
déplacer le tag. Runner vide/fixtures ne certifient pas une protection physique
ou un déni exclusif/ASIO. Homebrew/AUR/Winget/Linux ARM64 et les autres lots
restent ouverts.

### Publication et migrations publiques v0.17.0

- Tag annoté immuable sur `d1b8557f827e102df20c33dbac4ec99badba7d1a`.
  [CI exacte avant tag](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38056837640)
  et [release native](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38058344725)
  vertes Windows/Linux/macOS ARM/Intel. API tag/latest concordantes : stable,
  non-draft, sept assets ; digests API, six entrées manifeste et six attestations
  workflow/ref/source/runner exacts vérifiés après téléchargement.
- Updater public Windows 0.16.1→0.17.0 réellement exécuté dans un préfixe privé :
  paire exacte au ZIP, préférences conservées, second appel no-op avec hashes/
  mtimes inchangés, processus exact du tray utilisateur étranger préservé.
  Installation utilisateur non remplacée. CLI publique readonly schema 3/version
  0.17.0, caméra Allow normale sans pending/absent/unknown ; aucune mutation SDK.
  EXE/MSI publics `NotSigned` ; aucun verdict Defender ou notarisation inventé.
- [Migrations Unix publiques](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38059262974)
  vertes sur trois runners : packages réels, managed 0.16.1→0.17.0,
  bash/zsh/fish, PATH/préférences/history et désinstallation possédée.
  Session installer Linux sans PipeWire utilisable : indisponibilité visible.
  Bootstrap standalone Mac depuis vrai 0.16.0 public vers archive 0.17.0 ;
  quarantaine, interruptions et changements concurrents conservés. La fixture
  updater corrigé inter-version utilise la source actuelle avec métadonnées
  privées anciennes et sélection transport ; pas preuve du vieux client
  historique, d'autostart activé ou d'approbation Gatekeeper.
- Page DNS `/mcw/` déployée 0.17.0 sans changer/redémarrer Caddy ; script byte-for-
  byte identique au commit tagué. HTTPS strict, redirect/404/nosniff/root existant
  vérifiés ; vues desktop/mobile et exemple PowerShell curl réels réussis.
  Default du workflow public porté à 0.17.0 après disponibilité vérifiée.
- Observations consignées dans ce commit post-publication, sans déplacement de
  tag. P1-RAM/P1-RESTORE publiés logiciel/natif ; 15 Mo non atteints, scénario
  composé Windows ~43 Mo, aucune certification physique/exclusif/ASIO nouvelle.
  Homebrew/AUR/Winget/Linux ARM64 et les autres lots restent ouverts.

## Correctif 0.17.1 — publié stable/latest et installé sur PC avec accord

- Source finale `dd35f7ddc1bb36c079017f235703175c52d77da5`, tag annoté sans
  réécriture d'une ancienne release. [CI native quatre OS](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38152020817)
  et [installer Unix trois OS](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38152020898)
  verts ; [release native](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38210407613)
  verte. Sept assets/digests et six attestations du workflow/ref/source exacts
  vérifiés après publication ; CLI publique Windows réellement 0.17.1, compagnon
  inspecté sans lancement. Tag annoté non signé, EXE/MSI non signés ; ni antivirus
  ni permission/capture physique certifiés.
- Tray Windows : résumé compact et détails natifs complets ; erreurs récupérées
  par ressource/origine, acceptation notification native distincte de visibilité.
  Aucun remplacement/arrêt du tray installé ni release implicite de ses gardes.
- Script DNS revu livré seul : SHA-256
  `b7348c9a6f37a3d4f89faa2b767fd4880162d90c8f5d7c151185e0823384d1bb`.
  Vrai curl/terminal Linux coloré avec HOME/préfixe isolés, version native et
  uninstall possédé réussis ; Caddy, racine et page `/mcw/` inchangés.
- Bindgen amont 0.72.1 résout les définitions complètes avec Clang 22+ ; ne pas
  coder les offsets SPA à la main. Roundtrip C/Rust Ubuntu ancien et Arch courant
  réussi ; [paquet Arch natif](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38152020811)
  install/reinstall/pkgrel-upgrade/remove, PipeWire/PTY et user-state validés.
- Homebrew non publié : Cellar ARM 0775 inscriptible par groupe, formule source
  z3 Intel défaillante avant LLVM/Rust. Ne pas relâcher la vérification d'ancêtres,
  chmod le préfixe, fabriquer un keg ou patcher ces dépendances externes.
  AUR non soumis : empreinte ED25519 officielle vérifiée, authentification
  `Permission denied (publickey)` ; accès SSH mainteneur requis.
- SITE-PAGES : priorité urgente consignée pour un site MCW complet et soigné,
  statique prêt pour Cloudflare Pages ; pas de site réalisé/déployé ici.
  SITE-ROOT/SITE-MCW restent différés. Aucun remerciement récurrent ajouté aux
  nouvelles notes ; attribution technique historique inchangée.

- DNS curl latest requalifié sur la vraie 0.17.1 publique dans un HOME/préfixe
  isolé ; terminal coloré, version native et uninstall possédé réussis. Recettes
  épinglées sur archive release SHA-256
  `cb6da0697df60e4f5a5ff3286154b29b9eee6ab994c5710a04726fbbe64c2575`.
  [Migrations Unix 0.17.0→0.17.1](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38212488807)
  trois OS et [Arch source release exacte](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38212488566)
  entièrement validés ; publication externe toujours distincte.
- Lecture readonly PC après publication : version installée 0.17.0, capture
  active, intention micro non demandée et caméra Allow. Origine du changement
  non attribuée ; aucune mutation de notre part. Ne pas redémarrer le tray pendant
  la capture sans accord ; l'updater doit revalider la readiness native à l'instant
  du remplacement. Ne jamais libérer une protection implicitement.

- L'utilisateur a ensuite choisi **Maintenant** pour le redémarrage UI. Updater
  natif terminé, paire installée exacte du ZIP public 0.17.1. L'ancien tray lancé
  dans le CLI restait 0.17.0 et tenait son image de backup ; stop CLI signalait
  absent malgré son menu réel. Handoff autorisé via message natif coopératif,
  identité/PID et ack validés, jamais de kill ou de commande de protection.
- Nouveau compagnon réellement 0.17.1, menu compact et croix grise absente
  observés sur ce PC ; cinq collecteurs healthy, mute/caméra inchangés. Snapshot
  final sans accès actif, pipeline prêt visible ; origine de ce changement non
  attribuée. Backup retiré normalement après sortie ancienne UI, aucun bypass
  ACL/antivirus ni restauration de quarantaine. Scaffolds privés retirés.
- P1-UPGRADE conserve l'identification sûre du tray legacy main-exe comme travail
  restant ; ne pas faire croire qu'un swap de fichiers prouve la version GUI
  active. SITE-PAGES est le prochain chantier web urgent demandé dans la roadmap.

## Priorité utilisateur du 2026-10-12 — diagnostic actuel seulement

- SITE-PAGES temporairement suspendu ; ne pas reprendre le site avant la demande de l'utilisateur. Le correctif urgent à préparer est **P0-CAM-TRAY**, consigné avec preuves et critères dans les [archives de la roadmap technique](ROADMAP-HISTORY.md#p0-cam-tray--caméra-zoom-non-attribuée-et-croix-grise-pendant-une-capture).
- MCW installé/menu natif 0.17.1 : croix grise réellement observée, `État incomplet — détails`, panneau générique `telemetry degraded`. Micro Zoom détecté actif ; caméra détectée active mais non attribuée, report FILETIME `Some(0)`, `sensor_activity:degraded`. L'utilisateur confirme que Zoom utilise aussi la caméra ; cela ne constitue pas une identité native autorisant attribution ou kill.
- Cause MCW vérifiée : gate `created_at <= reported_at` refuse le zéro ; perte d'attribution puis promotion Strict ; le tray priorise tout collector dégradé sur les captures et les masque dans son résumé. Origine du zéro et PID/HRESULT bruts restent à qualifier, pas de faute du pilote inventée. Ne pas supprimer les garanties anti-réutilisation de PID, les avertissements ou les règles pour cacher le défaut.
- Diagnostic effectué en lecture seule, menu/panneau ouverts puis refermés sans commande de contrôle : aucun mute, blocage, permission, redémarrage ou arrêt Zoom. Micro non protégé et caméra Allow au relevé : pas de preuve d'un démutage automatique par Zoom, Ktalk ou Audition. **Aucun correctif appliqué à ce stade.**

## Reprise du 2026-10-13 — correctif source qualifié et site statique livré

- L'utilisateur a demandé de reprendre la roadmap : P0-CAM-TRAY implémenté, source non publiée et installation PC 0.17.1 inchangée. Conserver refus d'attribution sur timestamp nul/absent et identité non garantie ; erreurs natives détaillées, jamais PID seul/nom pour autoriser un kill. Tray Partial distinct, captures conservées, détails collector/raison et récupération scoped.
- Local : format/Clippy/167 tests/build et vraie CLI SDK ; popup natif, rendu HWND `PrintWindow` et HICON réel orange→rouge sur scénario UI. Les premières images détails=fond écran/icône=chevron ne sont pas des preuves ; harness corrigé. Ne pas confondre fixture UI, CLI matérielle et déni physique.
- Zoom lancé réellement par l'utilisateur pour cinq minutes : sonde C++ SDK et candidat voient micro/caméra ; PID natif actuel Zoom concordant, mais GetReportTime S_OK/FILETIME zéro. Cause du zéro amont non déterminée, bindings Rust exclus par sonde indépendante ; caméra reste non attribuée faute de fraîcheur sûre. Ktalk ensuite observé par watcher no-kill avec timestamp caméra valide et attribution réussie ; STOP Zoom non observé. Aucun contrôle/arrêt d'app/notification/clipboard.
- SITE-PAGES : `site/`, build `node site/build.mjs`, output `site-dist/`, ZIP prêt dans Téléchargements ; Node 24/Wrangler 4.149.0, desktop/mobile/no-JS/clavier/MIME/404/CSP, curl HTTPS Linux install/version/uninstall isolés prouvés. Clipboard refusé/manual fallback exercés, succès système non exercé. Publication Cloudflare non effectuée : projet autorisé/upload et contrôle HTTPS de production requis ; instructions README/ROADMAP.
- Pins version/source/checksum de l'ancienne page installer ASUS alignés sur 0.17.1, HTTPS digest exact et racine inchangée ; aucun changement de Caddy/routes/design. Ne pas démarrer SITE-ROOT/SITE-MCW implicitement.

- Source intégrée `233398024fa822b6ed99748971bd272d60e3d7d2` : [CI native complète 38355075760](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38355075760) réussie Windows/Linux/macOS ARM/Intel, frontends/packages/guards/MSI et Copy all sur clipboard runner isolé. Aucun nouveau tag/release ni swap PC ; prochaine distribution reste une release coordonnée distincte, ne pas annoncer installé/published sur la seule intégration main.

## État courant après livraison coordonnée 0.17.2

- **Stable/latest et PC : 0.17.2**, source immuable `a58c8b9f3a967589a576879d6d27bfdbc40f9dff`, tag annoté `02442ba59b0bc49e5c838e18266096c69b876cfa`. CI pré-tag 38361454701/release 38364052525 quatre OS réussies ; sept assets téléchargés/API et six entrées nommées SHA256SUMS/attestations exactes validés. SHA256SUMS ne se contient pas lui-même. EXE/MSI NotSigned, aucun certificat/notarisation fictif.
- Migration Windows privée publique 0.17.1→0.17.2 et no-op réussies, scope/prefs/copied-history/foreign-tray préservés ; warning nettoyage ancien CLI mappé consigné. Unix run 38366922327 : neuf migrations **installer managed** 0.17.1→0.17.2 bash/zsh/fish sur trois OS et bootstrap public Mac ; ne pas annoncer cross-version managed CLI ou ancien self-updater public réparé.
- Recettes version172/source a58/archive SHA `bda453c43ae9cc98c34757eecec615f287365ca7b6ec785d9aeb638b91626dc1`. Arch 38362707189 réussit makepkg/pacman/PipeWire/PTY/pkgrel/state ; Homebrew prérequis et publication AUR SSH restent réellement bloqués, pas de chmod/patch amont ou identité mainteneur inventée.
- Accord utilisateur explicite **« Maintenant »** pour seul handoff MCW : paire finale exacte ZIP public, nouveau compagnon réel, menu172 **319×262**, captures Mic/Cam Ktalk et pipeline Edge Ready distinct dans détails ; vraie icône shell rouge identifiée UIA. Cinq collectors healthy et protection JSON strictement égal avant/après ; Ktalk/Zoom jamais arrêtés, aucun mute/Block/Allow/permission/UAC ou clipboard.
- Capture de sortie updater PC a bloqué puis timeout kernel ; exit/stdout non observés, aucune seconde mise à jour. Source `restart` hérite des trois flux ; **[INFERENCE]** compagnon maintient EOF ouvert. **Priorité P1-UPGRADE** : détacher les seuls flux et qualifier handoff/output borné sur desktop jetable, préserver lease/refus/protection/identité. Ne pas tuer tray utilisateur ni supprimer garde pour finir un script.
- **Priorité TRAY-WIN** : infobulle shell lit « aucun accès actif 2 active… » malgré menu/détails fidèles. Littéral dans `idle_text`, références hors workspace LSP non résolues ; diagnostiquer branche exacte avant patch. Préfixe neutre, résumé borné truthful et tests actifs/partial/error/idle/UTF-16/langues ; pas de message idle masquant capture.
- P0 Partial/raisons/fraîcheur publié ; Zoom SDK S_OK/FILETIME0 historique reste Unknown, jamais PID caméra/kill deviné. Current smoke est Ktalk timestamp valide ; aucun nouveau Zoom, STOP, réassertion sous protection demandée ou déni physique certifié.
- SITE-PAGES172 prêt : `node site/build.mjs`, export `site-dist/`, `Téléchargements/miccamwatch-pages-0.17.2.zip` **137 898 octets**, 13 fichiers/index racine, SHA `570d96a6f1805753b36aa704af1d0283608cef7c6add4a89b686ab96eb2d4158`. Carte sociale cohérente verte/product172, screenshots171 explicitement historiques. Vrai desktop/mobile/FAQ/HTTP/404/script exact ; anciens smokes no-JS/clavier/copie refusée historiques. Pas de Pages déployé : projet autorisé/upload puis HTTPS/canonical/clipboard nécessaires.
- ASUS page metadata seule alignée172/a58, script51 249/SHA b734 inchangé et HTTPS strict ; racine byte-identique. Vrai curl latest172/nativeLinux/uninstall dans HOME privé réussi sans tray/autostart/protection/root-helper. **SITE-ROOT/SITE-MCW toujours différés**, aucune route/Caddy/refonte changée.
- Preuves privées `release-0172-20261013-090127/` ; snapshots user/PIDs/historique non publics. Clone utilisateur dirty intact ; toutes modifications dans clone de travail propre. Les sections précédentes consignent leur moment historique, pas l'état courant.


## Reprise prioritaire du 2026-10-14

- Projet principal `C:\Users\stcui\Documents\miccamwatch` utilisé ; note locale ancienne conservée en stash nommé, jamais appliquée/effacée implicitement.
- Nouvelle croix grise : cinq collecteurs healthy, micro protégé/muted, caméra Block possédée/helper élevé inactif ; vrai panneau confirme Status error. Après choix explicite « Réactiver avec UAC », `mcw camera block` réussit, helper actif et même tray récupère sans restart ; aucun Allow/unmute. Origine de l'arrêt du helper inconnue, ne pas masquer ce défaut réel de protection ou promettre persistance après reboot.
- Cloudflare Git : source-root site + build/output vides causaient les templates/404installer. Utilisateur a choisi le réglage root vide/build `node site/build.mjs`/output `site-dist` ; check f1344bf success, vraie page172 sans tokens et curl HTTPS Pages depuis ASUS installe/versionne/désinstalle172 sous HOME privé. Aucun compte/token/bypass inventé.
- Site sept langues intégralement implémenté : templates partagés, catalogues223 en/fr/de/es/ja/zh/ru, main.js feedback localized, `--lang` commandes, 404/SEO/social. Quatre tests Node et vrai runtime desktop/mobile/clavier/no-JS/refus clipboard/404 par langue passent ; JP/RU typo ajustée visuellement. Pas de clipboard système écrit ni screenshots natifs réécrits.
- `site/origin.json` définit vraie production miccamwatch.pages.dev, overrideMCW_SITE_URL ; CF_PAGES_URL preview ne sert plus de canonical. Source web `07eb1734dd177a5319969da5645983a6b94097d5` CI site38530338888 et Cloudflare deploy4653ef80 success ; sept préfixes HTTPS, canonical stable/404 localisées/images/commandes same-origin/valeurs réelles et script200/51249/SHA b734 vérifiés. Website réellement publié, pas seulement compilé.
- ZIP prêt `Téléchargements/miccamwatch-pages-0.17.2-multilingual.zip`,490598octets/34fichiers/SHA `1747056b969ea5ca017895743af6d6b05eeb6f925c391af4eba8b6caa720bf65`. Ancien site-dist primaire refusé EPERM et préservé, sorties neuves exactes passent ; ne pas remplacer en force ni désactiver AV.
- Demandes supplémentaires inscrites, non implémentées : P1-MAC-APP-DMG (.dmg/.app ouverte directement en barre de menus), P1-UNINSTALL (`mcw uninstall` adapté ownership/protection/gestionnaire, données conservées). Priorités Windows tooltip/stdout hérités restent ouvertes ; pas de swap du PC encore protégé.
- Provider Cloudflare injecte beacon Web Analytics ; notre CSP le bloque réellement. Ne pas whitelist/désactiver CSP pour masquer les erreurs. Désactiver ce réglage projet seulement avec accès Cloudflare autorisé ; aucun accès navigateur relay/token n'est disponible dans cette session et aucune mutation de compte n'a été faite.

## Reprise Codex du 2026-11-13 — v0.22.0, étape 2

La session oh-my-pi s'arrête à `f70c7f7` (branche `work/flutter-hybrid-0220`).
Le travail de cette phase concerne l'application Flutter native et non les
backends Linux/macOS : ne pas relancer les campagnes matérielles déjà bornées.

Décisions validées pour les deux P1 restants :

- O02 : cadence de présentation seulement, collecte native inchangée ;
- O05 : journaux JSONL dans un répertoire possédé par Rust, sans chemin Flutter.

Le plan, les fichiers, les tests et les limites sont dans
[`HANDOFF_CODEX_2026-11-13.md`](HANDOFF_CODEX_2026-11-13.md). Les limites
matérielles décrites plus haut restent valables : un runner hébergé ou Xvfb ne
prouve ni TCC/UAC/Polkit, ni capture physique, ni ARM/SBC.

