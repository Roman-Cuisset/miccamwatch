# Inventaire de l'ancienne interface graphique native (préparation M4)

Ce document recense les composants de l'ancienne fenêtre graphique native (Win32 / GTK3 / AppKit) et leurs dépendances restantes afin de préparer une décision éclairée de retrait en **Mission 4**.

**Règle M3 respectée** : aucune nouvelle fonctionnalité n'est ajoutée dans l'ancienne fenêtre graphique native, et aucun mécanisme de secours/récupération ni menu système natif n'est supprimé prématurément.

---

## 1. Fichiers concernés

| Fichier | Plateforme | Rôle actuel | Dépendance restante |
| --- | --- | --- | --- |
| `src/frontends/tray/windows_desktop.rs` | Windows | Ancienne fenêtre native Win32 (repli si frontend Flutter absent ou `--native-ui`) | Repli de secours hors bundle Flutter, tests `windows_desktop_proof.rs` |
| `src/frontends/tray/linux_desktop.rs` | Linux | Ancienne fenêtre native GTK3 | Repli pour paquets Linux natifs non hybrides (`linux_width_tests.rs`) |
| `src/frontends/tray/unix.rs` | Linux / macOS | Menu StatusNotifier/AppKit + lanceur de fenêtre | Menu système natif (**à conserver !**), lancement du frontend |
| `src/frontends/desktop/windows.rs` | Windows | Pont IPC/processus entre tray Rust et frontend Flutter | **À conserver** (utilisé par Flutter) |
| `src/frontends/desktop/unix.rs` | Linux / macOS | Pont IPC/processus entre tray Rust et frontend Flutter | **À conserver** (utilisé par Flutter) |

## 2. Parité fonctionnelle vérifiée en M3

| Capacité | Flutter | CLI | TUI | Menu tray natif |
| --- | :---: | :---: | :---: | :---: |
| Vue d'ensemble active + durées + icônes | Oui | `mcw status` | Oui | Résumé |
| Protection micro / caméra globale | Oui | `mcw mute` / `camera` | Oui | Oui |
| Protections individuelles M2 (`ConsentStore`) | Oui | `mcw rules` | Résumé (`p`) | Non (volontairement compact) |
| Corrélation réseau métadonnées M3 | Oui | `mcw network` | Non | Non |
| Diagnostic périphériques occupés M3 | Oui | `mcw busy` | Non | Non |
| Notifications simples / détaillées & sons M3 | Oui | `mcw notifications` | — | Oui |
| Démarrage automatique (corrigé M2) | Oui | `mcw autostart` | — | — |
| Historique et sessions JSONL | Oui | `mcw history` | — | — |

## 3. Recommandation pour M4

- **Conserver impérativement** : le moteur Rust, `mcw-tray`, les menus système natifs (Windows Tray / Linux StatusNotifier / macOS AppKit), les gardes de protection, `windows_desktop_proof` tant que les paquets non hybrides existent.
- **Candidats au retrait en M4** (après qualification complète des 5 plateformes) : basculer uniquement lorsque la distribution hybride Flutter est confirmée sur Windows, Linux x64/ARM64 et macOS Intel/Apple Silicon.
