# 🌊 Tide

**See which apps are using your Mac’s memory, right in the Dock.**

When an app crosses your memory threshold, its icon fills like a glass of water. A label shows how much RAM it’s using. Switch from a work layout to a personal one, skip a song, or check your next meeting without leaving the app you’re in.

[Install locally](#install-locally) · [First launch](#first-launch) · [Make it yours](#make-it-yours) · [Restore Apple’s Dock](#restore-apples-dock) · [Update or uninstall](#update-or-uninstall)

## Install with Homebrew

Install the precompiled app on Apple silicon running macOS 26 or later. No Xcode required.

```sh
brew install --cask sagargiri1707/tide/tide
```

Open **Tide** from Applications. This preview is ad hoc signed and has not been notarized by Apple. macOS may block first launch. Keep Apple’s Dock enabled while testing because forced-quit recovery still needs verification. Quit Tide before upgrading or removing it with `brew uninstall --cask sagargiri1707/tide/tide`.

### Build from source with Homebrew

If you prefer a local build, install Xcode 26 or later and use the source formula instead.

```sh
brew tap sagargiri1707/tide https://github.com/Sagargiri1707/mac-desktop.git
brew install sagargiri1707/tide/tide-dock
tide-dock
```

Keep Apple’s Dock enabled while testing this preview. Recovery after a forced quit still needs verification. Before upgrading or uninstalling, turn off Dock replacement and quit Tide from the wave menu. Use `brew uninstall tide-dock` to remove a Homebrew installation.

## Install locally

You’ll need an **Apple silicon Mac running macOS 26 or later** and **Swift 6.2 or later**. The Swift package has no external dependencies.

### 1. Check your tools

Open Terminal and run the following commands.

```sh
swift --version
xcode-select -p
```

If the developer tools are missing, run `xcode-select --install` and finish the installation. If Swift is older than 6.2, update the Command Line Tools or Xcode before continuing.

### 2. Get the source

Choose **Code → Download ZIP**, double-click the ZIP in Downloads, then open the extracted folder in Terminal.

```sh
cd ~/Downloads/mac-desktop-main
```

If you extracted it elsewhere, type `cd ` with a trailing space, drag the folder from Finder into Terminal, and press Return. You should see `Makefile` and `Package.swift` when you run `ls`.

### 3. Build and install

```sh
make app && open build
```

Once the build succeeds, Finder opens the build folder. **Drag Tide.app into Applications**, then open it from Applications. Keep the whole app bundle together. It includes the helper that restores Apple’s Dock.

<details>
<summary>Prefer to try Tide before installing?</summary>

Run `make run` from the source folder. This builds and opens `build/Tide.app`. Choose **Quit Tide** from the wave menu before moving the app to Applications. Enable **Open Tide at login** only after the app is in its permanent location.

</details>

## First launch

1. **Pick a theme.** Tide starts with your pinned apps in a layout called **Everyday**. Changes you make in Tide stay separate from Apple’s pinned apps.
2. **Find the wave icon in the menu bar.** Choose **Settings…** there. Opening Tide again from Finder also brings up Settings.
3. **Try both Docks first.** Apple’s Dock stays enabled by default. When you’re ready, open **Settings → Dock → Replace Apple’s Dock**. You can turn it off at any time.

> [!NOTE]
> macOS only reserves screen space for its own Dock. If a window covers the bottom of your screen, try **Settings → Dock → Hide the Dock until the pointer reaches the bottom edge**.

## Make it yours

| In Settings | Try this |
| --- | --- |
| **Memory & Motion** | Start with the default threshold of 15% of installed RAM. Lower it to highlight more apps. Choose a label in GB or percent. |
| **Layouts** | Create a second layout and assign **Control + Option + 2**. Switch back to Everyday with **Control + Option + 1**. Preview a cleanup with **Tidy…** and reverse it with **Undo Tidy**. |
| **Themes** and **Icons** | Choose a look for the whole Dock, then give one app a custom image or turn off its animation. |
| **Widgets** | Add Music, Next Meeting, Reminders, Weather, Mac Stats, or a Timer alongside your apps. |
| **Vibes** and **Breaks** | Give the Dock a seasonal look or set reminders to step away from the screen. |

### What Tide can access

The basic Dock works without extra permissions. Unread badges use the label an app puts on its Dock icon. Tide doesn’t read your messages.

- **Next Meeting** and **Reminders** request full access to the corresponding macOS data when enabled.
- **Music** uses macOS Automation to control Apple Music or Spotify.
- **Weather** sends city searches and the selected city’s coordinates to Open-Meteo for forecasts.

Tide stores your layouts, preferences, and custom icons in `~/Library/Application Support/Tide/`. To open it, press **Shift + Command + G** in Finder and paste that path.

## Restore Apple’s Dock

Turn off **Settings → Dock → Replace Apple’s Dock**, or choose **Quit Tide** from the wave menu. Closing Settings leaves Tide running.

While replacement is on, Tide saves the original Dock settings in `apple-dock.plist` and temporarily changes auto-hide, size, magnification, and bounce behavior. A bundled helper watches for unexpected exits and attempts to restore those settings.

**If Apple’s Dock is still hidden after a crash**, reopen Tide, turn off replacement, then quit normally. Keep the Tide support folder intact until you’ve confirmed Apple’s Dock is back. It contains the recovery snapshot.

## Update or uninstall

**Update** · Quit Tide, download a fresh ZIP, and run `make app` in the newly extracted folder. Replace the old app in Applications and reopen it. Your settings live outside the app bundle.

**Uninstall** · Turn off **Open Tide at login** and **Replace Apple’s Dock**, then quit Tide. Once Apple’s Dock is back, move Tide.app to the Trash. Keep the support folder for a future install, or remove it if you also want to erase your layouts and custom icons.

## Troubleshooting

| What you see | What to do |
| --- | --- |
| `No rule to make target 'app'` | Run `pwd` and `ls`. Change into the extracted folder that contains the Makefile. |
| Tide is running but has no icon in the Dock | Look for the wave in the menu bar, or reopen Tide from Applications to show Settings. |
| A layout shortcut does nothing | Check **Layouts** for a warning triangle. Pick a different digit if another app already uses that shortcut. |
| No icons show memory use | Check **Memory & Motion → Show memory on heavy apps**. The pane shows how many running apps meet your current threshold. |
| Tide asks for login approval | Click **Allow Tide in Login Items…** under **Settings → Dock** and approve it in macOS. |

## Working on Tide

| Command | Result |
| --- | --- |
| `make build` | Compile a debug build |
| `make test` | Run the core and system test suites |
| `make lint` | Check Swift formatting |
| `make app` | Build and locally sign the release app and watchdog |
| `make run` | Build and open the local app bundle |

[**TideApp**](Sources/TideApp) draws the Dock and settings windows. [**TideCore**](Sources/TideCore) handles layouts, themes, and memory calculations. [**TideSystem**](Sources/TideSystem) talks to macOS. [**TideWatchdog**](Sources/TideWatchdog) handles recovery after an unexpected exit.

See the [release checks](tasks/release-check.md) for measurements and scenarios that still need hands-on testing.
