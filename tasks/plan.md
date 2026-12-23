# Implementation Plan: Tide v1

Spec: [SPEC.md](../SPEC.md). Full task details: [todo.md](todo.md).
Status: **built**. Tasks 8, 26 and 30 still need a live check; see `release-check.md`.

## Overview

30 tasks in six phases. Each phase ends with something you can run and judge. Phase 1 gives you a real Dock with live memory icons running **next to** Apple's Dock, so nothing on your Mac changes until Phase 2 has proven it can be undone.

## Phases

| Phase | Tasks | What you can try at the end |
|---|---|---|
| 1. Live Dock | 1–5 | Your pinned and running apps in a glass Dock, filled by memory use |
| 2. Safe replacement | 6–8 | Tide takes over from Apple's Dock and always gives it back |
| 3. Everyday Dock | 9–13 | Dragging, magnification, auto-hide, folders, Trash and unread counts |
| 4. Icon studio and themes | 14–18 | Your own images, colours and materials, plus five ready-made looks |
| 5. Live icons | 19–26 | Animations, heavy-app glow, Quit and Restart, special icons |
| 6. Layouts | 27–30 | Work and Personal Docks, Tidy, final checks |

## Architecture Decisions

- **One source of truth.** A main-thread `DockModel` holds the tiles. Views read it and send it actions. Only `ConfigStore` writes to disk.
- **Icons are layers.** Each tile stacks base artwork, material, memory fill, animation and label. Icon studio, memory and animation can then change separately.
- **Core Animation for the tiles, SwiftUI for settings.** Core Animation runs animations outside our process loop, which helps the CPU target.
- **Styled icons are rendered once and cached.** Colours and materials don't run every frame.
- **A theme is plain data.** It feeds the same style settings as the icon studio, in a fixed order: custom app style, then theme, then original icon.
- **Metrics run off the main thread** and publish only changes, so an idle Dock redraws nothing.
- **Full screen comes mostly from window settings.** A window that isn't marked as a full-screen companion should stay out of full-screen spaces. Task 3 confirms this.
- **Global shortcuts use the system hotkey function**, which should need no permission. Task 28 confirms this.
- **Package targets are added when first used**, not as empty shells.

## Dependency Graph

Main links only. Each task's "Depends on" line in [todo.md](todo.md) is the full list.

```
1 Scaffold
├── 2 Memory reader ──────────────┐
├── 3 Dock window ── 4 Import ── 5 Memory on icons   ◆ A
│                      ├── 9 Drag
│                      ├── 10 Magnify
│                      ├── 12 Folders, Trash
│                      ├── 14 Custom image ── 15 Colour ── 16 Materials
│                      │                    └── 17 Theme engine ── 18 Five themes   ◆ D
│                      └── 27 Layouts ── 28 Switching
│                             └── 29 Tidy (also needs 9)
└── 6 Save/restore ── 7 Watchdog ── 8 Replace setting   ◆ B
                                        └── 11 Auto-hide ── 13 Unread counts   ◆ C (with 9–12)

2 ── 19 CPU ── 20 Animations (also needs 5)
5 ── 21 Heavy apps ── 22 Quit, Restart
20, 21 ── 23 Display settings
14, 19 ── 24, 25, 26 Special icons   ◆ E
everything ── 30 Release checks   ◆ F
```

## Could run in parallel

Tasks 2, 3 and 6 are independent after Task 1. Tasks 24 and 25 are independent of each other. The rest share the Dock model or tile view, so run them in order.

## Risks and Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Apple's Dock stays hidden after a crash | High | Tasks 6 and 7 use a throwaway settings domain. Task 8 touches your real Dock only after you say yes |
| Animation uses too much CPU | High | Measure at checkpoint A, then again at C, E and F, not just at the end |
| Magnification stutters | Medium | Task 10 has its own 60 fps check |
| Quit or Restart loses work | High | Polite quit only. Tested with an unsaved TextEdit document |
| The helper-matching function disappears | Medium | Task 2 builds the fallback alongside it |
| The badge function disappears | Low | Show no badges; the rest of the Dock is unaffected |
| Themes look like quick recolours | Medium | Build two contrasting themes first (Task 17), then review all five at checkpoint D |
| Spotify gives no usable signal | Low | Task 26 is a check first. If it fails, ship four special icons |

## Findings from planning

- All 10 apps pinned to your Dock resolve to real files, so the import approach works on your setup. You have no pinned folders, so tests use sample data for those.
- Your Apple Dock uses defaults for all six settings Tide would touch. Restoring must therefore **remove** the settings, not write values back.
- This Mac has one display, so behaviour with a second one can't be tested here.

- Unread badges can be read without permission. A test here read all 11 open apps in 0.8 ms, finding Slack at 1 and ChatGPT at 7. The spec had wrongly said this needs Accessibility.
- Peek (message previews) is version 2. No task here covers it.

## Needs from you

- **Before Task 8:** a yes to replacing Apple's Dock on this Mac for the first time.
- **Before Task 26:** Spotify installed, or agreement to skip its icon.
- **At each checkpoint:** a quick try of the app.
