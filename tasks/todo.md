# Tide v1 Task List

Plan: [plan.md](plan.md). Spec: [SPEC.md](../SPEC.md). Codes such as D1 refer to the spec's requirements.

Every task also needs `make lint` and `make test` passing, and one commit. Paths such as `TideCore/` sit under `Sources/`. Size S is 1–2 source files, M is 3–5; tests are extra.

## Phase 1: Live Dock

### Task 1: Project scaffold

- [x] **Done**

Create the package, Makefile and an app that shows only a menu bar icon.

Acceptance:
- `make build`, `make test`, `make lint` and `make app` all succeed without Xcode
- `build/Tide.app` opens with a menu bar icon and quits from it
- The folder is a git repository with build output ignored

- **Verify:** `make test && make lint && make run`
- **Depends on:** None
- **Files:** `Package.swift`, `Makefile`, `Resources/Info.plist`, `Sources/TideApp/main.swift`, `.gitignore`
- **Size:** M
- **Covers:** D11 (quit)

### Task 2: Memory reader

- [x] **Done**

Read memory per app, including helper processes, with the fallback.

Acceptance:
- Total is within 5% of the summed footprints of the app's processes
- Without the undocumented function, uses parent process and marks the value approximate
- An unreadable app returns no value, never 0

- **Verify:** `make test`, including a test that starts a real child process
- **Depends on:** 1
- **Files:** `TideCore/AppMemory.swift`, `TideSystem/ProcessMemoryReader.swift`, tests for both
- **Size:** M
- **Covers:** M1, M4, M5, M6

### Task 3: Dock window with running apps

- [x] **Done**

Show a glass Dock with running apps you can click.

Acceptance:
- Sits at the bottom centre, above other windows, without taking keyboard focus
- Clicking brings an app forward; apps appear and disappear as they open and quit
- Stays out of full-screen spaces

- **Verify:** `make run`: open, click and quit three apps; put Safari in full screen
- **Depends on:** 1
- **Files:** `TideApp/DockPanel.swift`, `TideApp/DockView.swift`, `TideApp/TileLayer.swift`, `TideCore/DockModel.swift`, `TideSystem/RunningApps.swift`
- **Size:** M
- **Covers:** D1, D4, D10

### Task 4: Import pinned apps

- [x] **Done**

Copy pinned apps and folders from Apple's Dock on first launch, and save them.

Acceptance:
- Order matches Apple's Dock; missing files are skipped
- Apple's settings are identical before and after import
- A damaged config file is backed up, and Tide still opens

- **Verify:** `make test` with sample data, then compare with your real Dock
- **Depends on:** 3
- **Files:** `TideSystem/AppleDockImport.swift`, `TideCore/ConfigStore.swift`, `TideCore/DockModel.swift`, tests
- **Size:** M
- **Covers:** D2 (apps, divider), D3

### Task 5: Memory on icons

- [x] **Done**

Fill each running app's icon by memory use, with a label.

Acceptance:
- Only apps over the limit (15% by default) show memory; the heaviest is full, others in proportion
- Labels read like "3.6 GB" and refresh every 2 seconds
- Apps with no value show no fill and no label

- **Verify:** `make test` for fill and label rules; compare totals with Activity Monitor
- **Depends on:** 2, 4
- **Files:** `TideCore/FillLevel.swift`, `TideApp/MetricsStore.swift`, `TideApp/TileLayer.swift`, tests
- **Size:** M
- **Covers:** A2, A3, M2 (2 s)

### Checkpoint A

- [ ] You try it: do live memory icons feel worth building on? Early CPU and memory sample recorded.

## Phase 2: Safe replacement

### Task 6: Save and restore Dock settings

- [x] **Done**

Save, change and restore the settings used to hide Apple's Dock.

Acceptance:
- Settings that were unset are removed again on restore
- Restoring twice is harmless; saving twice never overwrites the original
- Tests use a throwaway domain only

- **Verify:** `make test`
- **Depends on:** 1
- **Files:** `TideSystem/AppleDockSettings.swift`, `TideCore/DockSnapshot.swift`, tests
- **Size:** S
- **Covers:** D8 (saving)

### Task 7: Crash watchdog

- [x] **Done**

A helper that restores settings when Tide disappears.

Acceptance:
- After a forced kill, every setting is restored within 5 seconds
- Does nothing after a normal quit, and exits with Tide
- If both processes die, the next launch restores the settings

- **Verify:** `make test`: start, force-kill and check against a throwaway domain
- **Depends on:** 6
- **Files:** `TideWatchdog/main.swift`, `TideSystem/WatchdogLauncher.swift`, `Package.swift`, tests
- **Size:** M
- **Covers:** D9

### Task 8: Replace Apple's Dock setting

- [ ] **Done**

A settings window with the replace option, off by default. **Ask before running on the real Dock.**

Acceptance:
- Turning it on hides Apple's Dock; off or quit brings it back
- A forced kill brings it back within 5 seconds
- Settings open from the menu bar

- **Verify:** Export current Dock settings, run all three cases, then compare
- **Depends on:** 4, 7
- **Files:** `TideApp/SettingsWindow.swift`, `TideApp/GeneralSettings.swift`, `TideApp/MenuBar.swift`
- **Size:** M
- **Covers:** D8, D9, D11 (settings)

### Checkpoint B

- [ ] Apple's Dock comes back after quit, turning the setting off, and a forced kill.

## Phase 3: Everyday Dock

### Task 9: Drag to arrange

- [x] **Done**

Reorder, pin and unpin by dragging.

Acceptance:
- Dragging reorders, and the order survives a restart
- Dropping an app from Finder pins it; duplicates are ignored
- Dragging a tile out unpins it without quitting the app

- **Verify:** `make test` for model moves; manual drag checklist
- **Depends on:** 4
- **Files:** `TideApp/TileDragging.swift`, `TideApp/DockView.swift`, `TideCore/DockModel.swift`, tests
- **Size:** M
- **Covers:** D5

### Task 10: Magnification and size

- [x] **Done**

Icons grow under the pointer, with size controls.

Acceptance:
- Runs at the display's refresh rate with 20 icons
- Neighbours scale smoothly, and the Dock never leaves the screen
- Size and magnification are saved

- **Verify:** `make test` for scaling maths; 60-second frame-time sample
- **Depends on:** 4, 8
- **Files:** `TideCore/Magnification.swift`, `TideApp/DockView.swift`, `TideApp/GeneralSettings.swift`, tests
- **Size:** M
- **Covers:** D6

### Task 11: Auto-hide

- [x] **Done**

Optionally hide the Dock until the pointer reaches the bottom edge.

Acceptance:
- Off by default
- Shows at the edge and hides after leaving, without flicker
- Memory reading stops while the Dock is hidden

- **Verify:** `make run`, plus a test that hidden means no readings
- **Depends on:** 5, 8
- **Files:** `TideApp/AutoHide.swift`, `TideApp/MetricsStore.swift`, `TideApp/GeneralSettings.swift`, tests
- **Size:** M
- **Covers:** D7, M2 (pause)

### Task 12: Folders and Trash

- [x] **Done**

Add pinned folders and a Trash tile.

Acceptance:
- Clicking a folder or Trash opens it in Finder
- Dropping a file on Trash moves it there, recoverably
- Neither needs a new permission

- **Verify:** `make run`: use a throwaway folder and file
- **Depends on:** 4
- **Files:** `TideApp/FolderTile.swift`, `TideApp/TrashTile.swift`, `TideCore/DockModel.swift`, tests
- **Size:** M
- **Covers:** D2 (folders, Trash)

### Task 13: Unread counts

- [x] **Done**

Show each running app's unread badge on its icon.

Acceptance:
- Matches Apple's Dock within 3 seconds, for numbers, dots and "99+"
- Reading 20 apps takes under 5 ms, stops while the Dock is hidden, and needs no permission
- Turns off for all apps or one; if badges can't be read, none show and nothing breaks

- **Verify:** `make test` for badge text and settings; compare Slack with Apple's Dock
- **Depends on:** 5, 8, 11
- **Files:** `TideCore/UnreadBadge.swift`, `TideSystem/BadgeReader.swift`, `TideApp/MetricsStore.swift`, `TideApp/TileLayer.swift`, `TideApp/GeneralSettings.swift`, tests
- **Size:** M
- **Covers:** U1, U2, U3, U4, U5

### Checkpoint C

- [ ] You use Tide as your only Dock for a day. Performance measured again.

## Phase 4: Icon studio and themes

### Task 14: Custom icon image

- [x] **Done**

Choose an image for any app, and restore the original.

Acceptance:
- Accepts PNG, JPEG, HEIC and ICNS; shows a clear error for anything else
- Appears within 100 ms and survives a restart
- Restore works for one app or all; app files are never changed

- **Verify:** `make test` for storage and formats; manual check with one image
- **Depends on:** 4, 8
- **Files:** `TideCore/IconStyle.swift`, `TideSystem/IconStorage.swift`, `TideApp/IconStudio.swift`, `TideApp/TileLayer.swift`, tests
- **Size:** M
- **Covers:** I1, I4, I5, I6

### Task 15: Colour controls

- [x] **Done**

Adjust tint, saturation and brightness.

Acceptance:
- The Dock updates while a slider moves
- Neutral settings give back the original image
- Finished icons are cached, not redrawn each frame

- **Verify:** `make test` comparing rendered pixels
- **Depends on:** 14
- **Files:** `TideApp/IconRenderer.swift`, `TideApp/IconStudio.swift`, `TideCore/IconStyle.swift`, tests
- **Size:** M
- **Covers:** I2, I4

### Task 16: Four materials

- [x] **Done**

Add Glass, Gold, Brushed Metal and Neon.

Acceptance:
- Each looks distinct and keeps the app recognisable
- Materials combine with colour controls
- No Metal shader compiler needed

- **Verify:** Render a contact sheet of 10 apps for review
- **Depends on:** 15
- **Files:** `TideApp/Materials.swift`, `TideApp/IconRenderer.swift`, `TideApp/IconStudio.swift`, tests
- **Size:** M
- **Covers:** I3

### Task 17: Theme engine with Clear and Graphite

- [x] **Done**

Let one theme style the whole Dock, starting with two that look very different.

Acceptance:
- Switching restyles the Dock and all icons in under 200 ms with 20 icons, and survives a restart
- A custom app style wins over the theme; "Restore original" returns to the theme's look; one app can keep its macOS icon
- Pinned apps, order and wallpaper are unchanged

- **Verify:** `make test` for style priority and timing; `make run` to compare both
- **Depends on:** 5, 8, 16
- **Files:** `TideCore/Theme.swift`, `TideCore/IconStyle.swift`, `TideApp/DockView.swift`, `TideApp/TileLayer.swift`, `TideApp/ThemeSettings.swift`, tests
- **Size:** M
- **Covers:** T2, T3 (settings), T4, T5

### Task 18: Brass, Voltage and Paper, with a first-launch choice

- [x] **Done**

Add the other three themes, and let new users pick one.

Acceptance:
- Memory labels reach 4.5:1 contrast in all five themes, over black and white wallpapers
- First launch offers all five once; skipping gives Clear
- Artwork and names are original, not taken from other Dock apps

- **Verify:** `make test` for contrast; render a sheet of all five themes for review
- **Depends on:** 17
- **Files:** `TideCore/Theme.swift`, `TideApp/ThemePicker.swift`, `TideApp/ThemeSettings.swift`, tests
- **Size:** M
- **Covers:** T1, T3 (first launch), T6

### Checkpoint D

- [ ] You review the material and theme sheets, restyle one app, and try all five themes.

## Phase 5: Live icons

### Task 19: CPU reading

- [x] **Done**

Report CPU use per app and for the whole Mac.

Acceptance:
- A test process using one full core reads 90–110%
- The first reading is empty, not 0
- An app that closes between readings causes no error

- **Verify:** `make test` with a real busy process
- **Depends on:** 2
- **Files:** `TideCore/CPUUsage.swift`, `TideSystem/ProcessMemoryReader.swift`, `TideSystem/SystemCPU.swift`, tests
- **Size:** M
- **Covers:** Supports A1, A7

### Task 20: Shared animations

- [x] **Done**

Hover, launch, busy and idle for every app.

Acceptance:
- All four work on an app Tide has never seen
- Idle icons run no animation
- Reduce Motion turns off non-essential motion

- **Verify:** `make test` for state changes; 60-second CPU sample
- **Depends on:** 5, 19
- **Files:** `TideCore/IconState.swift`, `TideApp/IconAnimator.swift`, `TideApp/TileLayer.swift`, tests
- **Size:** M
- **Covers:** A1, A8

### Task 21: Heavy-app glow

- [x] **Done**

Detect heavy apps and make their icons glow.

Acceptance:
- Heavy means at least 15% of memory by default
- An app hovering around the limit doesn't flicker
- The glow is steady, not a constant animation

- **Verify:** `make test` for the rule, including 8 GB and 24 GB Macs
- **Depends on:** 5
- **Files:** `TideCore/HeavyAppRule.swift`, `TideApp/TileLayer.swift`, tests
- **Size:** S
- **Covers:** M3 (rule), A4 (glow)

### Task 22: Quit and Restart

- [x] **Done**

Right-click actions for running apps.

Acceptance:
- TextEdit with unsaved work shows its own save prompt
- Restart reopens the app only after it closes; cancelling the prompt cancels the restart
- Finder offers neither; Tide never force-quits

- **Verify:** `make test` with a small test app; manual TextEdit check
- **Depends on:** 21
- **Files:** `TideSystem/AppControl.swift`, `TideApp/TileMenu.swift`, tests
- **Size:** M
- **Covers:** A4 (actions), A5

### Task 23: Live display settings

- [x] **Done**

Control memory display and animation globally or per app.

Acceptance:
- Memory and animation switch off separately, for all apps or one
- Label style and heavy threshold can be changed
- Refresh slows to 5 seconds on battery or in Low Power Mode

- **Verify:** `make test` for setting priority and refresh rules
- **Depends on:** 20, 21
- **Files:** `TideCore/LiveSettings.swift`, `TideApp/LiveIconSettings.swift`, `TideApp/MetricsStore.swift`, tests
- **Size:** M
- **Covers:** A3 (percentage), A6, M2 (battery), M3 (threshold)

### Task 24: Calendar and Clock icons

- [x] **Done**

Icons showing the real date and time.

Acceptance:
- The date changes at midnight and after waking from sleep
- The clock updates once a minute
- A custom image takes priority over the special icon

- **Verify:** `make test` with a fake clock
- **Depends on:** 14, 19
- **Files:** `TideApp/Special/SpecialIcon.swift`, `TideApp/Special/CalendarIcon.swift`, `TideApp/Special/ClockIcon.swift`, tests
- **Size:** M
- **Covers:** A7 (Calendar, Clock)

### Task 25: Finder and Activity Monitor icons

- [x] **Done**

Eyes that follow the pointer, and a live CPU graph.

Acceptance:
- Eyes follow the pointer, and stop when it stops
- The graph shows the last 60 seconds
- Artwork is original, not copied

- **Verify:** `make run`; CPU sample while moving the pointer
- **Depends on:** 14, 19
- **Files:** `TideApp/Special/FinderIcon.swift`, `TideApp/Special/ActivityIcon.swift`, tests
- **Size:** M
- **Covers:** A7 (Finder, Activity Monitor)

### Task 26: Spotify icon

- [ ] **Done**

Check whether Spotify announces play and pause without permission, then build the icon only if it does. **Needs Spotify installed.**

Acceptance:
- The result of the check is written into SPEC.md
- If it works: the record spins only while music plays
- If it doesn't: removed from v1, with four special icons shipped

- **Verify:** Play, pause and quit Spotify while watching the icon
- **Depends on:** 14, 20
- **Files:** `TideSystem/SpotifyState.swift`, `TideApp/Special/SpotifyIcon.swift`, `SPEC.md`
- **Size:** S
- **Covers:** A7 (Spotify)

### Checkpoint E

- [ ] You review the animations. Idle Dock still under 1% of a core.

## Phase 6: Layouts

### Task 27: Multiple layouts

- [x] **Done**

Create and manage separate layouts with spacers.

Acceptance:
- Create, rename, duplicate, recolour and delete; the last one can't be deleted
- Each keeps its own items, order and spacers; icon styles are shared
- Existing single-layout settings carry over

- **Verify:** `make test`, including carrying over old settings
- **Depends on:** 4, 8
- **Files:** `TideCore/Layout.swift`, `TideCore/ConfigStore.swift`, `TideApp/LayoutSettings.swift`, `TideApp/DockView.swift`, tests
- **Size:** M
- **Covers:** L1, L2

### Task 28: Fast switching

- [x] **Done**

Switch layouts from the menu bar or a shortcut.

Acceptance:
- Switching 20 items takes under 200 ms
- Shortcuts work in any app with no permission; conflicts are reported
- No app quits and no window moves

- **Verify:** `make test` with timing; manual shortcut check
- **Depends on:** 27
- **Files:** `TideSystem/GlobalShortcut.swift`, `TideApp/MenuBar.swift`, `TideApp/LayoutSettings.swift`, tests
- **Size:** M
- **Covers:** L3, L4, D11 (layouts)

### Task 29: Tidy with undo

- [x] **Done**

Group pinned apps by category, with preview and undo.

Acceptance:
- Nothing changes until the preview is accepted
- Groups have spacers between them; apps with no category go in "Other"
- Undo restores the exact arrangement, even after a restart

- **Verify:** `make test`; preview on your real 10 apps
- **Depends on:** 9, 27
- **Files:** `TideCore/Tidy.swift`, `TideSystem/AppCategory.swift`, `TideApp/TidyPreview.swift`, tests
- **Size:** M
- **Covers:** L5, L6

### Task 30: Release checks

- [ ] **Done**

Measure the finished app against every success criterion.

Acceptance:
- All 12 success criteria pass, with results recorded
- Under 1% of a core and under 150 MB over 60 seconds
- Works with no Accessibility, Screen Recording or Full Disk Access

- **Verify:** Independent checks run in parallel; the performance sample runs alone
- **Depends on:** 1–29
- **Files:** `tasks/release-check.md`, `scripts/measure.sh`
- **Size:** S
- **Covers:** Success criteria 1–12

### Checkpoint F

- [ ] All success criteria pass. Decide on testers, name and pricing.
