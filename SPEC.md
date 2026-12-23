# Spec: Tide v1 (working name)

Status: **approved 2026-12-23**, with the defaults under Open Questions. Themes and unread counts added the same day. Plan: `tasks/plan.md`.
Last updated: 2026-12-23

## Objective

Tide is a Mac Dock replacement whose icons are alive. It looks and works like a modern custom Dock with switchable layouts, and every icon can be restyled, animated, and filled to show how much memory its app is using.

**Hook:** your Dock shows what is slowing down your Mac.

**User:** Mac users who care how their setup looks and keep heavy apps open (Chrome, Slack, VS Code, AI apps).

**User stories**

1. I install Tide and my current Dock apps are already there.
2. I keep separate Docks for Work and Personal, and switch in one action.
3. I make any icon my own, with my image, a colour or a material.
4. My icons react when I hover, launch or work an app hard.
5. I see at a glance which app is eating memory, and can quit or restart it there.
6. I turn a messy Dock into a grouped one in one click, and can undo it.
7. I pick a ready-made look, and my whole Dock matches in one click.
8. I see which apps have something unread without opening them.
9. When I quit Tide, my Mac's Dock is exactly as it was.

## Assumptions

Correct any of these that are wrong.

1. Tide draws its **own** Dock and hides Apple's. It does not change icons in Apple's Dock or in Command-Tab.
2. It ships as a direct download, not through the Mac App Store. Hiding Apple's Dock means changing another app's settings, which the App Store sandbox blocks.
3. v1 needs macOS 26 or later on Apple silicon. This gives us Liquid Glass, and it is what we can test on this machine.
4. No account, no server, no analytics. Everything stays on the Mac.
5. Payments and licensing come after v1 works. v1 is for you and a few testers.
6. "Similar to Dockset" means the same kind of product, with our own name, visuals, icons and code.

## Capability map

| Module | Responsibility | Depends on |
|---|---|---|
| `dock-shell` | Dock window, tiles, launching, reordering, hiding and restoring Apple's Dock | none |
| `layouts` | Named layouts, switching, one-click tidy, undo | `dock-shell` |
| `icon-studio` | Custom images, colours, materials | `dock-shell` |
| `unread` | Unread counts on app icons | `dock-shell` |
| `themes` | Ten ready-made looks for the whole Dock | `dock-shell`, `icon-studio` |
| `app-metrics` | Memory and CPU per app, heavy-app detection | none |
| `live-icons` | Shared animations, memory fill, special icons, quit and restart actions | `dock-shell`, `icon-studio`, `app-metrics` |

Build order: `dock-shell` and `app-metrics` → `unread` → `icon-studio` → `themes` → `live-icons` → `layouts`

The first milestone is a basic Dock with live memory icons, because that is the part that sets Tide apart.

## Requirements

### `dock-shell`

- **D1** A floating Liquid Glass Dock at the bottom centre of the main display.
- **D2** Shows pinned apps, a divider, running apps that aren't pinned, pinned folders, and Trash.
- **D3** First launch imports pinned apps and folders from Apple's Dock, in order. Apple's list is read, never changed.
- **D4** Click launches an app or brings it forward. Running apps have an indicator.
- **D5** Drag to reorder. Drag an app in from Finder to pin it. Drag a tile out to unpin it.
- **D6** Icons magnify under the pointer, with spring motion at the display's full refresh rate. Size and magnification are adjustable.
- **D7** Auto-hide is optional and off by default, so memory levels stay visible.
- **D8** "Replace Apple's Dock" is a setting the user turns on. Tide saves the original settings first.
- **D9** Apple's Dock settings are restored on quit. A small helper process restores them if Tide crashes or is force-quit.
- **D10** Over a full-screen app or Split View on the main display, Tide stays hidden and slides up when the pointer reaches the bottom edge, like Apple's Dock.
- **D11** A menu bar icon opens settings, switches layouts and quits.
- **D12** "Open at login" is a setting, off until the user turns it on.

### `layouts`

- **L1** Create, rename, duplicate, recolour and delete layouts. At least one always exists.
- **L2** Each layout has its own pinned items, order and spacers. Icon styles are shared by all layouts.
- **L3** Switch from the menu bar or with a keyboard shortcut per layout.
- **L4** Switching never quits apps or moves windows.
- **L5** **Tidy** groups pinned apps using the category each app declares, with a spacer between groups. Apps with no category go in "Other".
- **L6** Tidy shows a preview first. Undo restores the exact earlier arrangement.
- **L7** A spacer is a plain gap that ignores the pointer. While the Layouts settings are open it shows a dashed outline and can be dragged to move, dragged off to remove, or clicked for Move Left, Move Right and Remove. A right-click offers the same at any time. Settings can remove all of them.

### `unread`

- **U1** Shows the same unread badge an app puts on its Apple Dock icon, for every running app that sets one.
- **U2** Shows badges as the app sets them: a number, or a dot or short text. Numbers over 99 show as "99+".
- **U3** Sits at the top right of the icon and never covers the memory label.
- **U4** Can be turned off, globally or per app.
- **U5** Reads the badge only, never message content, and needs no permission. If badges can't be read, none are shown.

### `icon-studio`

- **I1** Choose any app and set a PNG, JPEG, HEIC or ICNS image.
- **I2** Adjust tint, saturation and brightness.
- **I3** Apply one of eight materials (Glass, Gold, Brushed Metal, Neon, Wood, Ice, Holographic, Clay) or one of four art styles (Watercolour, Storybook, Pencil, Pixel).
- **I4** Changes preview live in the Dock.
- **I5** "Restore original" works for one app or all apps.
- **I7** One art style can redraw the whole Dock. It replaces the theme's material, but an app's own style still wins.
- **I6** App files on disk are never modified. Custom images are copied into Tide's own storage.

### `themes`

- **T1** Ten built-in themes, each built on its own idea with a painted scene, lettering and corner shape. They replaced the first five on 2026-12-23; saved settings move to the nearest new one.

| Theme | Scene | Icon material |
|---|---|---|
| Clear | Plain glass, no picture | none |
| Ink Wash | Misty mountains on rice paper | none |
| Mixtape | Stripes from a 1980s cassette | none |
| Arcade | Pixel creatures under the stars | neon |
| Greenhouse | Leaves pressed against the glass | none |
| Sunset Drive | Palms, haze and a low sun | glass |
| Terrazzo | Coloured stone chips | clay |
| Blueprint | An architect's drawing | none |
| Stargazer | Constellations traced in gold | holographic |
| Velvet | Theatre curtains with gold trim | gold |

- **T2** A theme sets the Dock background, edge, running indicator, memory fill colour, and default icon material. The heavy-app glow uses the same warning colour in every theme.
- **T3** Themes apply in one click, from settings or a choice of ten on first launch. Skipping that choice gives Clear.
- **T4** An app's own custom style always wins over the theme. "Restore original" clears the custom style and returns the app to the theme's look. A per-app option keeps the untouched macOS icon.
- **T5** A theme never changes pinned apps, order, layouts or the wallpaper. One theme applies to all layouts.
- **T7** The thin border around the Dock can be turned off, in any theme.
- **T6** Memory labels stay readable in every theme, over light and dark wallpapers.
- **T8** The Dock is split into boxes for pinned apps, widgets, other open apps and Trash. A switch joins them into one bar. Dragging keeps widgets and apps in their own boxes; dropping an open app on the pinned ones pins it.

### `app-metrics`

- **M1** Reports memory for each running app, **including its helper processes**.
- **M2** Refreshes every 2 seconds, or every 5 seconds on battery or in Low Power Mode. Pauses while the Dock is hidden.
- **M3** An app is **heavy** when it uses at least 15% of installed memory. The limit is adjustable from 5% to 50%.
- **M4** If helper matching is unavailable, falls back to matching by parent process and labels the value "approximate".
- **M5** If an app can't be read, shows no value. Never shows 0 or a guess.
- **M6** Needs no special permission.

### `live-icons`

- **A1** Every app gets four shared animations: **hover**, **launch**, **busy** (high CPU) and **idle** (still).
- **A2** Memory shows **only on heavy apps**, as a fill level relative to the heaviest running app. Lighter apps look normal.
- **A3** A small label shows the real amount, such as "3.6 GB". Percentage of total memory is an alternative.
- **A4** A heavy app's icon glows. Its right-click menu offers **Quit** and **Restart**.
- **A5** Quit and Restart ask the app politely, so it can prompt to save. Restart reopens it only after it has closed. Tide never force-quits.
- **A6** Memory display and animation can each be turned off, globally or per app.
- **A7** Five special icons that need no permission:

| App | Behaviour |
|---|---|
| Finder | Eyes follow the pointer |
| Calendar | Shows today's date |
| Clock | Shows the current time |
| Activity Monitor | Live CPU graph |
| Spotify | Record spins while music plays (needs a feasibility check; Spotify is not installed on this Mac) |

- **A16** Popular apps also come to life, using their own icon with its symbol lifted off the tile, never a redrawn logo. All follow the pointer and react when pointed at. An icon that cannot be taken apart stays still. One switch turns this off for every app, and each app can be left out.

| App | Behaviour |
|---|---|
| Chrome | The middle looks at the pointer; the ring turns, and keeps turning while Chrome works hard |
| Safari | The compass points at the pointer |
| Claude, ChatGPT, Slack, Photos | Spin; keep turning while the app works hard |
| VS Code, Cursor, Postman, Figma, Notion, Telegram | Lean towards the pointer and jump |
| iTerm | Leans, and its cursor blinks |
| WhatsApp, Messages, Phone, FaceTime, Mail, Discord, Zoom, Teams | Shake like a ringing phone |
| Music | Dances while it plays |
| Docker | Rocks like a boat |

- **A8** Reduce Motion turns off all non-essential animation.
- **A9** Apps show a heat face against the user's own limit: 🥵 at it and 🔥 at twice it. Nothing shows below it. 🥵 icons sweat every few seconds. Faces can be turned off, and the motion respects Reduce Motion.
- **A10** When a heavy app quits, its water drains, steam rises and a note says how much memory was freed.
- **A11** An app unused for 3 hours (or 1, 8, never) dims and shows 💤. Counted from when Tide starts. Finder and the app playing music never doze.
- **A12** An icon hops when its unread count goes up, but not when Tide starts.
- **A13** While Music or Spotify plays, the Dock's edge glows in the cover's strongest colour, or the theme's fill colour without a cover.
- **A14** Rain, snow or sun rays move in the weather widget. On battery this and the glow's pulse stop, except for the weather while pointed at.
- **A15** A vibe can go on top of any theme: Snow, Spring, Summer, Autumn, Mountains or Beach. It decorates the icons, adds a strip of scenery along the Dock, and lets flakes, petals or leaves fall while the pointer is on the Dock. The default follows the seasons, half a year apart south of the equator. It can be turned off.
- **A16** A second theme can take over at night, by the real sunset in the weather city, or 7 pm to 7 am without one. Off until chosen.
- **A18** Up to three animals live on the Dock's edge, in any mix of cat, tiger, leopard and elephant, with a count for each. One cat to start with; none is allowed. They stroll, sit, nap beside 💤 apps, run from 🔥 ones and keep off each other's spots. They sleep in Low Power Mode, with Reduce Motion or with animation off. Clicking one makes it jump and run to another icon, even when it is asleep; clicks beside it go to what is behind.
- **A17** "Share Your Dock…" makes a picture to copy, save or share. It leaves out unread counts, meetings and the city. Nothing is uploaded by Tide.

### Widgets (added 23 December 2026)

- **W1** Six widgets can be added to a layout, arranged like pinned items, and follow the theme: Music, Next Meeting, Reminders, Weather, Mac Stats and Timer.
- **W2** Permissions are asked for only when a widget that needs one is added or used. Tide works without any.
- **W3** Music shows the song in Music or Spotify and can play, pause and skip. Cover art comes from Music only.
- **W4** Next Meeting shows the next timed event within 24 hours, with a Join button for Zoom, Meet, Teams and Webex links.
- **W5** Weather is for a city the user picks. Only the city goes to open-meteo.com. Its free service is for non-commercial use.
- **W6** Mac Stats shows CPU, memory and battery. Timer runs from 5 to 60 minutes and plays a sound at the end.
- **W7** Nothing is read for a widget that is not in the active layout.
- **W8** Next Meeting counts invites from the next two weeks that have no answer, and shows the first one when no meeting is near. A repeating event counts once. Answering happens in Calendar, because macOS gives other apps no way to do it.
- **W9** Reminders shows what is due next, overdue first. Clicking its circle ticks it off, saved after four seconds in which a click undoes it. The menu lists the next eight.
- **W10** Breaks: water every 15 minutes, standing up every 30, eye rest, stretching, or the user's own. All off until turned on. A bubble above the Dock offers Done or 5 more minutes, and leaves after 45 seconds. Breaks due within a minute share one bubble. Five minutes without input counts as a break. Nothing shows over full-screen apps.

## Not in v1

- More widgets, window previews, and restoring individual minimised windows
- Message previews (see Peek, below)
- Unread counts for apps that aren't running, or for websites in a browser tab
- AI usage limits on icons
- Automatic layout switching by Focus, time or monitor
- Making or sharing your own themes, a theme for each layout, or wallpapers that match a theme
- More than one display, or left and right Dock positions
- Changing icons in Apple's Dock or Command-Tab
- Payments, licensing, automatic updates, Intel Macs

## Planned for version 2: Peek

Hovering over an icon opens a small card with the two most recent items.

| App | Shows | Needs |
|---|---|---|
| Slack, WhatsApp, Teams, Discord | Two latest notifications | Full Disk Access |
| Notes | Two recently edited notes | Permission to control Notes |
| Calendar | Next two meetings, with a Join button | Calendar access |

- Off by default and chosen per app. Message text is never saved or sent.
- **Chat apps depend on a test first.** If reading notifications proves unreliable, they are dropped and Peek ships with Notes and Calendar.
- **Ruled out:** Apple Mail, Gmail, Messages, Reminders, and anything needing an external sign-in or a company's app review.

## Known limitations

- **Windows can sit behind the Dock.** macOS reserves screen space only for Apple's Dock. Users can turn on auto-hide; moving windows automatically would need Accessibility permission.
- **Apple's Dock can still appear** in Mission Control.
- **Memory is charged to the app that started a process.** A dev server started in a terminal counts towards the terminal.
- **Three macOS details are undocumented:** the function that matches helpers to apps, the one that reads badges, and the settings used to hide Apple's Dock. Any of them could change in an update.

## Tech Stack

- Swift 6.3, strict concurrency
- AppKit for the Dock window and input, SwiftUI for settings and the icon studio
- Core Animation and Core Image for icon effects
- Swift Package Manager, Swift Testing
- **No third-party dependencies in v1**

Only Apple's Command Line Tools are installed on this Mac. A sample package using Liquid Glass built, and a sample test passed, without full Xcode. The Metal shader compiler and asset catalog tool are missing, so v1 avoids both. Install Xcode only if effects need custom shaders.

## Commands

`Makefile` targets, to be created in the first task:

```bash
make build    # swift build
make test     # swift test, with the framework paths below
make lint     # xcrun swift-format lint --strict --recursive Sources Tests
make format   # xcrun swift-format format --in-place --recursive Sources Tests
make app      # release build, bundled and ad-hoc signed as build/Tide.app
make run      # make app, then open build/Tide.app
```

Without Xcode, plain `swift test` fails with `no such module 'Testing'`. This form passed here:

```bash
CLT=/Library/Developer/CommandLineTools/Library/Developer
swift test -Xswiftc -F -Xswiftc $CLT/Frameworks \
  -Xlinker -F -Xlinker $CLT/Frameworks \
  -Xlinker -rpath -Xlinker $CLT/Frameworks \
  -Xlinker -rpath -Xlinker $CLT/usr/lib
```

## Project Structure

```
Package.swift
Makefile
SPEC.md
Sources/
  TideCore/        Logic with no UI: layouts, tidy, metrics maths, storage
  TideSystem/      macOS access: processes, Dock settings, running apps
  TideApp/         Dock window, icon rendering, settings, menu bar
  TideWatchdog/    Helper that restores Apple's Dock after a crash
Tests/
  TideCoreTests/
  TideSystemTests/
Resources/         Info.plist, app icon, special-icon artwork
tasks/             Plan and task list (next phase)
```

User data lives in `~/Library/Application Support/Tide/`: a versioned `config.json`, an `Icons/` folder and the saved Apple Dock settings.

## Code Style

Small value types, logic kept out of views, and system access behind protocols so it can be tested with fakes.

```swift
/// Memory used by one app, including its helper processes.
struct AppMemory: Equatable, Sendable {
    let bundleID: String
    let bytes: UInt64
    let isApproximate: Bool
}

protocol MemoryReading: Sendable {
    func readRunningApps() async -> [AppMemory]
}

/// Fill level from 0 to 1, relative to the heaviest running app.
func fillLevel(for app: AppMemory, among apps: [AppMemory]) -> Double {
    guard let heaviest = apps.map(\.bytes).max(), heaviest > 0 else { return 0 }
    return Double(app.bytes) / Double(heaviest)
}
```

- `swift-format` defaults with four-space indentation
- No force unwraps outside tests
- Every undocumented macOS call sits in `TideSystem`, with a comment and a fallback

## Testing Strategy

| Level | Covers | How |
|---|---|---|
| Unit | Tidy, undo, layouts, heavy-app rule, fill level, config loading | Swift Testing, written before the code |
| Integration | Memory reading, Apple Dock save and restore | Real processes; a throwaway settings domain, **never the real Dock** |
| Manual | Dragging, animation, full screen, crash restore | Checklist run on the real app before each milestone |
| Performance | CPU, memory, smoothness | 60-second sample with 20 icons |

`TideCore` targets at least 85% line coverage. UI code has no coverage target.

## Boundaries

**Always**
- Save Apple's Dock settings before changing them, and prove the restore works
- Run `make lint` and `make test` before each commit
- Keep all user data on the Mac

**Ask first**
- Adding a dependency, a network call or a macOS permission
- Turning on "Replace Apple's Dock" on your real Mac for the first time
- Changing the saved config format, or anything under "Not in v1"

**Never**
- Modify other apps' files, or edit Apple's list of pinned apps
- Force-quit an app
- Require System Integrity Protection to be disabled
- Copy code from GPL projects such as Docky or DockDoor
- Copy SlickDock's, Dockset's or IconSwapper's artwork, wording or branding

## Success Criteria

1. First launch shows every app pinned in Apple's Dock, in the same order.
2. After quitting, and after a forced kill, every Apple Dock setting Tide changed matches its original value within 5 seconds.
3. Switching layouts takes under 200 ms with 20 items.
4. Undoing Tidy restores the exact previous arrangement.
5. A custom icon appears in the Dock within 100 ms and survives a restart of Tide.
6. An app's memory total is within 5% of the summed footprints of its processes, sampled at the same moment.
7. With 20 icons and the pointer away, Tide averages under 1% of one CPU core and under 150 MB of memory over 60 seconds, on AC power with no app busy.
8. Motion runs at the display's refresh rate with 20 icons, with fewer than 1% of frames late.
9. All v1 features work with no Accessibility, Screen Recording or Full Disk Access permission.
10. Restarting an app with unsaved work shows that app's own save prompt, and nothing is lost.
11. Switching themes takes under 200 ms with 20 icons, changes no pinned app, and keeps memory labels at a contrast of at least 4.5:1 over plain black and plain white wallpapers.
12. Unread badges match Apple's Dock within 3 seconds of a change, on AC power with the Dock visible.

## Risks

| Risk | Response |
|---|---|
| Animations drain the battery | Animate only on hover or change; treat criterion 7 as a release blocker |
| Apple's Dock is left hidden after a crash | Build and test the watchdog with forced kills before "Replace Apple's Dock" can be turned on |
| A macOS update breaks an undocumented detail | Isolate it in `TideSystem`, with a fallback for each |
| The market is crowded | Lead with live memory icons, not with "another Dock". SlickDock (launched 2026-12-22) has 113 widgets, so v1 does not compete on widgets |

## Open Questions

Each has a default that applies if you don't choose.

1. **Name.** "Tide" is a placeholder I picked for the fill effect. It has not been checked for trademarks or domains.
2. **macOS version.** Default: 26 or later. Supporting 14 or later reaches more people but needs a non-glass design and another Mac to test on.
3. **Tidy and heavy-app actions.** Default: both in v1. I added these; you didn't ask for them. Cutting Tidy is the easiest way to shrink v1.
4. **Special icons.** Default: the five in A7. Claude and ChatGPT usage icons would be popular, but need account data, so they wait for v2.
5. **Free or paid.** Default: decide after testers have used v1.
