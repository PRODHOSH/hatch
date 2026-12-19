<p align="center">
  <img src="brand/icon-256.png" width="120" height="120" alt="Hatch icon: a clay egg with its lid open">
</p>

<h1 align="center">Hatch</h1>

<p align="center">A free Dynamic Island for the MacBook notch.<br>Quiet, small, and easy on your battery.</p>

<p align="center">
  <a href="https://github.com/PRODHOSH/hatch/releases/latest"><img src="https://img.shields.io/github/v/release/PRODHOSH/hatch?color=111&label=download" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/idle%20CPU-0%25-2ea043" alt="0% CPU at idle">
  <img src="https://img.shields.io/badge/license-GPL--3.0-1b49a6" alt="GPL-3.0">
</p>

<p align="center">
  <img src="docs/screenshots/demo.gif" width="80%" alt="Hatch in use: Money Trees on Home, Calendar, Focus, Status, EarPods and Realme buds connecting, and the Sound HUD">
</p>

<p align="center">
  <img src="docs/screenshots/home.png" width="80%" alt="Home: Money Trees playing, big album art, a bar you can drag, shuffle and controls">
</p>

<p align="center">
  <img src="docs/screenshots/hud.png" width="80%" alt="Volume and brightness beside the notch: icon, name and a slim level bar">
</p>

<p align="center">
  <img src="docs/screenshots/connect.gif" width="49%" alt="AirPods connecting: the earbuds swing in with their battery">
  <img src="docs/screenshots/two-players.png" width="49%" alt="Two players at once: Spotify and YouTube, each with its own play and pause">
  <img src="docs/screenshots/calendar.png" width="49%" alt="Calendar tab: the day's reminders and events next to a month grid">
  <img src="docs/screenshots/status.png" width="49%" alt="Status tab: battery rings, CPU graph and memory bar">
  <img src="docs/screenshots/focus.png" width="49%" alt="Focus tab: Focus or Break with one-tap lengths">
  <img src="docs/screenshots/pills.png" width="49%" alt="Closed notch: timer, AirPods battery, screenshot copied, recording">
</p>

## Why

Apps that do this well, like Droppy and Alcove, cost money. The free ones I tried kept my Mac awake doing nothing. I wanted the bits I actually use every day (my music, my calendar, a focus timer, my AirPods' battery) without paying for it in money or in battery. So I built Hatch for myself, and it's free for you too.

## Features

| | |
|---|---|
| **Now playing** | Spotify or YouTube in Chrome, with big album art, a bar you can drag, shuffle and controls. If both are going, you get both, each with its own play/pause. One you haven't touched for two minutes steps aside. |
| **Calendar** | The day's events and reminders beside a month grid. Tick reminders off; click one to see it in full or open it in Reminders. |
| **Focus** | One tap starts a 5, 15, 25, 45 or 60 minute timer. The countdown sits beside the notch. |
| **Status** | Mac and earbud battery, CPU and memory, measured only while you look. |
| **Earphones** | AirPods or any Bluetooth buds swing in as a 3D model with their battery. Wired EarPods get their own animation. |
| **Screenshot & record** | One click each. Both land on your clipboard, ready to paste. |
| **HUDs** | Volume and brightness as a slim bar beside the notch instead of the system overlay. |
| **Claude Code** | See when a session is working, done, or waiting on you. |
| **Cleaner** | Remove an app with its leftovers, or clear caches. Everything goes to the Bin. |

Everything shown in the closed notch uses the same small size, so nothing jumps around.

## Install

1. Download **Hatch.zip** from [Releases](https://github.com/PRODHOSH/hatch/releases/latest) and drag **Hatch** into Applications.
2. The first time, right-click Hatch and choose **Open**. It isn't notarized by Apple, so macOS asks once.

Prefer to build it? Open `boringNotch.xcodeproj` in Xcode, pick your Apple ID under **Signing & Capabilities** for both targets, and press **⌘R**.

## Permissions

Hatch asks only when a feature needs it. Each one is in **System Settings → Privacy & Security**:

| Feature | Setting | What to do |
|---|---|---|
| Volume & brightness HUD | **Accessibility** | Hatch asks on first launch. Choose **Open System Settings** in the prompt, switch **Hatch** on, then reopen Hatch. |
| Screen recording | **Screen & System Audio Recording** | Switch Hatch on. |
| Calendar | **Calendars** and **Reminders** | Allow full access. |

Accessibility lets Hatch notice the volume and brightness keys. It doesn't read what you type. Recent macOS has no **+** button on that page: an app only appears there after it asks. If Hatch isn't listed, open Settings from Hatch's menu bar icon, go to **HUDs** and click **Allow…**. If you build Hatch yourself without a paid developer account, macOS forgets these permissions on every rebuild, so switch it on again.

## Battery

When nothing is happening, Hatch does nothing: **0% CPU and no wake-ups at idle.**

Most notch apps lose battery the same way: they poll. A timer fires every second to ask "is music playing? did earbuds connect? what's the CPU?", and each tick wakes the processor even when the answer hasn't changed. Boring Notch also had idle animations that started repeating timers and never stopped them, so the app stayed busy with the notch closed.

Hatch only reacts:

- **Events, not polling.** Spotify, Now Playing, audio output changes and Claude Code all tell Hatch when something changes. Between events there's nothing running.
- **Only while you look.** CPU and memory are sampled while the Status tab is open, and stop the moment you close it.
- **Timers are one date.** The focus timer stores when it ends. The countdown is drawn only while it's on screen.
- **Animations stop.** The earbud model and the progress bar render while they move, then go still. The equaliser pauses with the music.
- **Heavy work is lazy.** Bluetooth battery is read once when a device connects, not on a loop.

## Claude Code

Add the hook to `~/.claude/settings.json` (use the full path to your clone):

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "/path/to/hatch/scripts/hatch-claude-hook.sh working" }] }],
    "Notification":     [{ "hooks": [{ "type": "command", "command": "/path/to/hatch/scripts/hatch-claude-hook.sh waiting" }] }],
    "Stop":             [{ "hooks": [{ "type": "command", "command": "/path/to/hatch/scripts/hatch-claude-hook.sh done" }] }]
  }
}
```

## Credits

Hatch is a fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam. The notch window, music and HUDs are their work. Hatch's own code lives in [`boringNotch/Hatch`](boringNotch/Hatch); the project keeps upstream's names so fixes merge cleanly.

GPL-3.0, like Boring Notch. See [LICENSE](LICENSE).
