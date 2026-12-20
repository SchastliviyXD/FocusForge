<p align="center">
  <img src="docs/icon.png" width="128" alt="FocusForge icon">
</p>

<h1 align="center">FocusForge</h1>

<p align="center">
  <b>A pomodoro timer for macOS that blocks distractions while you work and makes you rest on breaks.</b><br>
  Native, free, open source. No account, no subscription, no tracking.
</p>

<p align="center">
  <a href="https://github.com/SchastliviyXD/FocusForge/releases/latest"><img src="https://img.shields.io/github/v/release/SchastliviyXD/FocusForge?label=download&color=6b66fa" alt="Download"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-black" alt="Universal">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT"></a>
</p>

<p align="center">
  <img src="docs/popover.png" width="320" alt="FocusForge menu bar popover">
</p>

---

Most pomodoro apps only count time, and most blockers know nothing about your rhythm. FocusForge does both:

- During **focus**, it hides the apps and redirects the websites that pull you away.
- During **breaks**, it can cover your screen and block your work apps, so a break is actually a break.

## Features

- **Custom timing per mode**: focus, short break, long break, and how many blocks before a long break.
- **Modes** for different kinds of work, e.g. *Deep Work* (50/10, strict), *Outreach* (25/5, only browser + notes allowed), *Classic 25/5*. Each mode has its own icon and colour.
- **App blocking**:
  - **Block list**: hide Telegram, Slack, Spotify… while you focus.
  - **Allow list**: allow *only* the apps you pick, and hide everything else.
- **Website blocking** in Chrome, Safari, Brave, Edge and Arc. Blocked domains (subdomains included) are redirected to a calm "Not now." page.
- **Break enforcement**: block chosen apps (your IDE, email…) during breaks, plus an optional full-screen break screen on every display.
- **Strict mode**: stopping, skipping, quitting or editing a running block requires typing a commitment phrase, and breaks can't be skipped.
- **One task per session**: write down the one thing you're working on, and it shows next to the timer in the menu bar.
- **Stats**: today, the last 7 days, a streak counter, a daily chart and time per task. Raw data is a plain JSONL file.
- **Lives in the menu bar** with no Dock icon and a light footprint.

<p align="center">
  <img src="docs/mode-editor.png" width="49%" alt="Mode settings">
  <img src="docs/stats.png" width="49%" alt="Stats">
</p>
<p align="center">
  <img src="docs/break.jpg" width="90%" alt="Full-screen break">
</p>

## Install

### Option A: download (easiest)

1. Download **`FocusForge-x.y.z.zip`** from the [latest release](https://github.com/SchastliviyXD/FocusForge/releases/latest).
2. Unzip it and drag **FocusForge.app** into **Applications**.
3. Open it. Because the app isn't notarized by Apple (that costs $99/year), macOS will block it the first time:
   - Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to FocusForge.
   - *Or* run this once in Terminal:
     ```bash
     xattr -dr com.apple.quarantine /Applications/FocusForge.app
     ```
4. A timer icon appears in your menu bar. Click it.

> Prefer not to trust a binary? Use option B. It's about 1,700 lines of Swift you can read first.

### Option B: build from source

Requires the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/SchastliviyXD/FocusForge.git
cd FocusForge
./build.sh --install
```

### Start at login (optional)

**System Settings → General → Login Items → +** → choose FocusForge.

## How to use

1. Click the menu-bar icon and pick a **mode** (top left of the popover).
2. Type **the one thing** you're working on.
3. Press **Start focus**. The menu bar shows the countdown and your task.
4. When focus ends, the break starts (automatically, or with one click), and so on, with a long break after every N blocks.

The first time a site is blocked, macOS asks whether FocusForge may control your browser. Click **OK**, because that is how it reads and redirects the current tab.

### Editing modes

Open the settings window any of these ways:

- click the ⚙︎ gear in the popover (or press **⌘,**)
- right-click the menu-bar icon → **Settings & Stats…**
- open FocusForge again from Finder, Spotlight or Launchpad

For each mode you can set:

| Setting | What it does |
|---|---|
| Timing | Focus, short break, long break, long break after N blocks, auto-start next phase |
| Apps during focus | **Block selected** or **Allow only selected** |
| Apps blocked during breaks | e.g. your code editor, so you step away |
| Websites | Domains to block during focus; subdomains included |
| Strict mode | Typed phrase needed to stop, skip, quit or edit during focus; no skipping breaks |
| Full-screen break | Covers all displays during breaks |
| Quit blocked apps | Quit apps instead of hiding them (apps may ask to save first) |

### Automation

Start a focus block from a script, Raycast, Alfred or Shortcuts:

```bash
open -a FocusForge --args --start
```

## How it works

| Part | Mechanism |
|---|---|
| App blocking | Watches app launches and activations (`NSWorkspace`) and re-checks every second, hiding or quitting anything not allowed in the current phase. |
| Website blocking | Every 1.5 s during focus, reads the front browser tab's URL via AppleScript and redirects blocked domains to a local page. No root, no `/etc/hosts` edits, no VPN or proxy. |
| Timer | Based on the wall clock, so it stays correct through sleep or lag. |
| Data | `~/Library/Application Support/FocusForge/`: `config.json` (your modes) and `sessions.jsonl` (one line per focus block). |

### Honest limitations

- **It can be bypassed** with Activity Monitor → Force Quit. This is deliberate, so a bug can never lock you out of your Mac. If you need blocking that survives that, look at tools that use a system extension and admin rights.
- Website blocking only works in browsers with AppleScript tab support (Chrome, Safari, Brave, Edge, Arc). Firefox and some newer browsers can't be site-blocked. Block those whole apps in a mode instead.
- Finder, System Settings and Activity Monitor are always allowed, even in allow-list mode.

## Uninstall

```bash
pkill -x FocusForge; rm -rf /Applications/FocusForge.app ~/Library/Application\ Support/FocusForge
```

## Development

```
Sources/
  main.swift          app delegate, status item, popover, break overlay, toasts
  Engine.swift        pomodoro state machine
  Blocker.swift       app + website enforcement, installed-app catalog
  Models.swift        modes, persistence, session log
  Popover.swift       menu-bar popover + shared actions (strict-mode gate)
  Settings.swift      settings window: mode editor, app picker, stats
  BreakScreen.swift   full-screen break + toast views
  Theme.swift         colours, icons, ring, chips, controls
Resources/            app icon + Lucide SVG icons
Tools/make_icon.swift regenerates the app icon
Tools/snapshots/      renders the README screenshots from demo data
```

```bash
./build.sh              # build FocusForge.app (universal)
./build.sh --install    # build + copy to /Applications
./build.sh --release    # build + zip into dist/
Tools/snapshots/render.sh   # refresh docs/ screenshots
```

Issues and pull requests are welcome.

## Credits

- Icons: [Lucide](https://lucide.dev) (ISC licence, see `Resources/icons/LICENSE-lucide.txt`).
- Built with SwiftUI + AppKit. No third-party dependencies.

## License

[MIT](LICENSE)
