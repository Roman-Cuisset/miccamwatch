# Protections individuelles par application (v0.24.0 — M2)

Ce document décrit l'architecture, les capacités natives réellement vérifiées, les limites honnêtes et les garanties de sécurité/confidentialité du moteur de règles individuelles microphone et caméra (`src/rules.rs`) introduit dans **MicCamWatch v0.24.0 (Mission 2)**.

---

## 1. Principes directeurs

1. **Aucune protection simulée** : une règle individuelle n'est jamais simulée par une sourdine ou une coupure globale.
2. **Distinction stricte entre demande et réalité** : un état `applied` n'est rapporté qu'après relecture effective de l'autorisation native écrite par MicCamWatch.
3. **Propriété exclusive et restauration sûre** : MicCamWatch sauvegarde exactement la valeur antérieure (`previous_value`) avant toute écriture et ne restaure que les modifications qu'il possède (`owned_write = true`). Un refus préexistant appartenant à l'utilisateur, à l'administrateur ou au système n'est jamais volé ni réactivé automatiquement.
4. **Respect des blocages globaux** : une règle individuelle ne contourne jamais un refus global système (`MIC_ROOT = Deny` / `CAM_ROOT = Deny`) ni une protection globale active.
5. **Zéro pilote noyau, zéro injection, zéro contournement** : aucun pilote, aucune injection de processus, aucune modification des bases système protégées (TCC/SIP).
6. **Confidentialité stricte** : le journal de règles (`app-rules-history.jsonl`) n'enregistre que des métadonnées minimales (application, ressource, action, résultat, horodatage). Aucun flux audio ou vidéo n'est ouvert ni enregistré.

---

## 2. Matrice des capacités natives par plateforme

| Plateforme | Cible applicative | Observation / Attribution | Refus individuel natif | Interruption d'un flux actif | Règles temporaires / persistantes | Privilèges | Mécanisme / Limite |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **Windows x64** | **Packagées (MSIX / Store / AppContainer)** | Oui (PFN + `ConsentStore`) | **Oui** (`Value = "Deny"`) | Selon l'application (souvent immédiat ou au redémarrage) | Oui (expiration à la demande / persistantes) | Utilisateur standard (HKCU) | `HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\{microphone,webcam}\<PFN>` |
| **Windows x64** | **Win32 classiques (`NonPackaged`)** | Oui (selon collecteur) | **Indisponible** | Non | Non (marqué `unavailable`) | N/A | **Preuve empirique Windows 11 26H2** (voir §3) : `NonPackaged\<exe>\Value = "Deny"` n'empêche pas la capture `IAudioClient`. Utiliser les contrôles globaux. |
| **Linux x64** | Flatpak / portail / natif | Selon PipeWire / portails | **Indisponible** (en attente de qualification Linux) | Non | Non (marqué `unavailable`) | N/A | Stockage et contrat de capacités prêts ; application native non qualifiée depuis l'hôte Windows. |
| **Linux ARM64** | Flatpak / portail / natif | Selon PipeWire / portails | **Indisponible** (en attente de qualification Linux) | Non | Non (marqué `unavailable`) | N/A | Même architecture que Linux x64. |
| **macOS Intel** | Applications / bundles | Selon API / profils | **Indisponible** | Non | Non (guide uniquement) | N/A | Base `TCC.db` protégée par SIP ; une application non privilégiée ne peut modifier les autorisations par application. |
| **macOS Apple Silicon** | Applications / bundles | Selon API / profils | **Indisponible** | Non | Non (guide uniquement) | N/A | Même garantie SIP/TCC que macOS Intel. |

---

## 3. Preuve empirique Windows 11 26H2 (`NonPackaged`)

Lors de l'étude préalable sur le poste Windows 11 26H2 (`26320.10270`), deux sondes WASAPI indépendantes sans enregistrement (`mcw_probe_a2.exe` et `mcw_probe_b2.exe`) ont été compilées et exécutées en isolation :

- Avant toute modification : `INITIALIZE_HR=0x00000000`, `START=0x00000000`, `BUF=0x00000000`, `FRAMES=480`, `FLAGS=0x1` sur les deux sondes.
- Après écriture de `HKCU\...\ConsentStore\microphone\NonPackaged\<chemin_a>\Value = "Deny"` :
  - `mcw_probe_a2.exe` obtient exactement le même résultat (`INITIALIZE_HR=0x00000000`, `START=0x00000000`, `BUF=0x00000000`, `FRAMES=480`, `FLAGS=0x1`).
- Les clés de test et le dossier temporaire ont été supprimés immédiatement après le test.
- En complément, l'inspection des clés réelles du poste confirmait : `MIC_NONPACKAGED_TOTAL=15` avec `WITH_VALUE=0`.

**Conclusion** : afficher un bouton « Bloquer cette application » pour un exécutable Win32 classique via `NonPackaged` aurait constitué une **fausse promesse de sécurité**. MicCamWatch rapporte donc explicitement `unpackaged_per_app_supported = false` et oriente vers les protections globales pour les applications Win32 classiques.

---

## 4. Architecture et stockage

- **Module Rust** : [`src/rules.rs`](../src/rules.rs)
- **Identifiants stables** (`AppIdentity`) :
  - `windows_package_family` : PFN strictement validé (`is_valid_windows_pfn`, refuse `\`, `/`, `..`, `NonPackaged`, `ConsentV2Unverified`).
  - `windows_non_packaged_exe`, `linux_portal_app_id`, `linux_executable`, `macos_bundle_id`.
- **Fichier d'état versionné** : `app-rules.json` (schéma `1`, max `256` règles, durée temporaire max `30` jours), écriture atomique par fichier temporaire et remplacement (`MoveFileExW` sous Windows).
- **Journal de règles (métadonnées uniquement)** : `app-rules-history.jsonl`, séparé de `history.jsonl` pour ne pas altérer le format historique existant.
- **États effectifs** (`EffectiveState`) : `applied`, `partial`, `pending`, `unavailable`, `already_denied`, `global_blocked`, `failed`, `unknown`, `expired`.

---

## 5. Syntaxe CLI et parité multi-interface

### CLI (`mcw rules`)

```text
mcw rules capabilities [--json]
mcw rules apps [--json]
mcw rules list [--json]
mcw rules block --app <PFN_OU_ID> --resource <microphone|camera|both> [--duration <minutes>] [--json]
mcw rules remove <rule_id> [--json]
mcw rules expire [--json]
```

- **IPC** : extension additive dans le canal `tools` existant (protocole IPC v10, aucune rupture de compatibilité) : `rules_status`, `rules_block`, `rules_remove`.
- **TUI** : raccourci clavier `p` affichant le résumé réel des règles, des applications découvertes et des capacités natives.
- **GUI Flutter** :
  - **Mode simple** : section compacte `PerAppRulesPanel` sous « Applications observées » dans la Vue d'ensemble (gestion des applications packagées à la demande).
  - **Mode avancé** : tableau structuré searchable/filtrable dans `Contrôles`, avec confirmation avant blocage (durée persistante ou temporaire) et explication de portée lors du retrait (`owned_write` vs non possédé).
  - **Internationalisation** : intégralité des libellés et dialogues traduite dans les 7 langues (`en`, `fr`, `de`, `es`, `ja`, `zh`, `ru`).

---

## 6. Correctif démarrage automatique P1 associé

La cause racine de l'erreur `an unmanaged MicCamWatch Run value exists; it was not modified` a été identifiée et corrigée :

- La clé `HKCU\Software\Microsoft\Windows\CurrentVersion\Run\MicCamWatch` contenait le chemin légitime `"C:\Users\stcui\AppData\Local\Programs\MicCamWatch\mcw-tray.exe"`.
- Toutefois, `McwStartTray` (via `.canonicalize()`) relançait `mcw-tray.exe` avec le chemin verbatim `"\\?\C:\..."`, si bien que `owned_command()` échouait lors de la comparaison avec `"C:\..."`.
- `src/autostart.rs` introduit `normalize_windows_path()` (retire uniquement le préfixe exact `\\?\X:\...`, jamais UNC), reconnaît les entrées normales et verbatim héritées, et écrit toujours des chemins normaux propres.
- `src/updater/msi_actions.rs` normalise également le chemin transmis lors du redémarrage du tray après mise à niveau MSI.
- Le panneau `AutostartPanel` affiche désormais `État non confirmé` (`autostartUnconfirmed`) au lieu d'un badge `désactivé` contradictoire lorsqu'un état est périmé ou en erreur.
