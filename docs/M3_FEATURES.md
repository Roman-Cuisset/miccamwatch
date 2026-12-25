# MicCamWatch v0.24.0 — Mission 3 : Confidentialité avancée et finalisation ergonomique

Ce document consigne les fonctionnalités livrées dans **M3**, les choix techniques et les limites honnêtes par plateforme.

---

## 1. Correction complète des notifications natives

### Cause racine identifiée sous Windows
Sur le candidat M2, les notifications Windows affichaient une icône générique pour deux raisons cumulées :
1. La clé `HKCU\Software\Classes\AppUserModelId\MicCamWatch.MicCamWatch` déclarait `DisplayName` et `ShowInSettings`, mais **aucune valeur `IconUri`**.
2. `src/notify.rs` utilisait l'ancien gabarit `ToastTemplateType::ToastText02` sans `<image placement="appLogoOverride">`.

### Correctif livré
- **Registre & MSI** ([`installer/miccamwatch.wxs`](../installer/miccamwatch.wxs), [`src/notify.rs`](../src/notify.rs)) : écriture de `IconUri` pointant vers le logo officiel `desktop\data\flutter_assets\assets\miccamwatch.png` (et `IconBackgroundColor = 00000000`).
- **XML moderne `ToastGeneric`** ([`src/notify.rs`](../src/notify.rs)) : ajout explicite de `<image placement="appLogoOverride" hint-crop="none" src="file:///..."/>` après normalisation sans préfixe `\\?\`.
- **Contenu lisible en mode simple (7 langues)** ([`src/notify/content.rs`](../src/notify/content.rs)) :
  - Par défaut (`detailed_notifications = false`) : ex. FR `Caméra en cours d’utilisation` / `Kontur Talk utilise votre caméra.` (ou `Une application non identifiée utilise votre caméra.`).
  - Les métadonnées techniques (PID, parent, risque, confiance, signature) sont strictement réservées à `detailed_notifications = true`.
- **Linux et macOS** :
  - Linux (`src/notify/unix.rs`) : `org.freedesktop.Notifications` avec nom d'application `MicCamWatch`, icône de thème `miccamwatch`, échappement HTML/markup, `suppress-sound: true` et même format simple/détaillé via `access_content()`.
  - macOS : helper natif `notify` utilisant l'identité applicative intégrée et même format simple/détaillé.

---

## 2. Identification immédiate et icônes locales

- **Cartes héro `Microphone` et `Caméra` (simple et avancé)** : affichent **toutes** les applications confirmées actives simultanément, avec leur nom convivial (`ktalk.exe` → `Kontur Talk`), leur icône locale extraite en lecture seule via `SHGetFileInfoW` + encodeur PNG minimal sans dépendance externe (`src/app_names.rs`, cache borné à 64 entrées) et la durée observée fiable.
- **Jamais d'identité inventée** : une capture confirmée sans application attribuable affiche explicitement `Application non identifiée`.
- **Règles individuelles M2 affinées** : boutons compacts (`Bloquer` / `Retirer`), noms conviviaux, barre de recherche dès 4 applications en mode simple, statuts `Autorisé` / `Refusé` / `Demander` / `Prêt` traduits dans les 7 langues, et distinction explicite de la ressource concernée en cas de refus global (`rulesGlobalCamDeny` / `rulesGlobalMicDeny`).

---

## 3. Corrélation réseau locale (métadonnées uniquement)

- Module : [`src/network_correlation.rs`](../src/network_correlation.rs) — **désactivé par défaut** (`network_correlation_enabled = false`).
- **Windows** : `GetExtendedTcpTable` / `GetExtendedUdpTable` (`iphlpapi.dll`, sans nouvelle dépendance) comptant uniquement les sockets TCP établis/écoute, UDP et points distants non-loopback par PID actif.
- **Linux** : lecture de `/proc/net/{tcp,tcp6,udp,udp6}` corrélée à `/proc/<pid>/fd` (utilisateur courant, sans élévation).
- **macOS** : rapporté honnêtement `unavailable` sans privilèges élevés.
- **Avertissement obligatoire** : *une activité réseau simultanée ne prouve pas une transmission audio ou vidéo*. Aucun paquet ni contenu n'est inspecté, aucune donnée n'est transmise à l'extérieur.

---

## 4. Verrouillage coordonné et diagnostics périphériques occupés

- Le verrouillage coordonné (`lock_policy` / `Controls`) combine sourdine micro SDK et blocage caméra natif **sans jamais confondre sourdine logicielle et refus d'accès**, en rapportant exactement les états partiels ou indisponibles.
- `mcw busy [--json]` et le panneau `BusyDiagnostics` détaillent les applications actives confirmées, les entrées `Ready` non confirmées et les lacunes d'observation sans fermer automatiquement aucun processus.

---

## 5. Alertes sonores et étude de faisabilité Push-to-Talk

### Alertes sonores originales ([`src/sound_alerts.rs`](../src/sound_alerts.rs))
- Carillons sinusoïdaux doux générés mathématiquement en mémoire (PCM 16 bits mono 22 050 Hz, zéro fichier externe, licence 100 % originale), avec temporisation anti-spam (`4 s` par type) :
  - `sound_mic_start` (début micro)
  - `sound_cam_start` (début caméra)
  - `sound_stop` (fin d'utilisation, désactivé par défaut)
  - `sound_protection` (protection appliquée ou échec)
- Contrôlés par l'interrupteur principal `sound_enabled` et désactivables individuellement.
- Sous Unix : repli sûr sur `platform::play_chime()`.

### Étude de faisabilité Push-to-Talk (décision M3 : **non activé**)
Une activation Push-to-Talk globale a été évaluée selon les critères de sécurité de MicCamWatch :
1. **Windows** : un raccourci global maintenu (`RegisterHotKey` ne fournit pas nativement d'événement *key-up* fiable ; il faudrait un hook clavier `WH_KEYBOARD_LL` permanent). Un crash, une perte de focus ou un blocage du hook risquerait de **laisser le microphone ouvert involontairement**.
2. **Linux / Wayland** : pas d'API standard non privilégiée pour l'écoute globale de maintien de touche sous Wayland.
3. **macOS** : exige l'autorisation *Accessibilité / Input Monitoring* (surface d'attaque et friction utilisateur disproportionnées).

**Conclusion honnête** : conformément aux consignes M3, le Push-to-Talk **n'est pas implémenté** afin de garantir l'absence de réactivation involontaire du microphone et d'éviter tout hook clavier résident. Il reste hors périmètre tant qu'une API OS dédiée sûre n'est pas disponible.
