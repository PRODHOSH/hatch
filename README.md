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
  <img src="docs/screenshots/calendar.png" width="49%" alt="Calendar tab: the day's reminders and events next to a month grid">
  <img src="docs/screenshots/status.png" width="49%" alt="Status tab: battery rings, CPU graph and memory bar">
  <img src="docs/screenshots/focus.png" width="49%" alt="Focus tab: Focus or Break with one-tap lengths">
  <img src="docs/screenshots/pills.png" width="49%" alt="Closed notch: timer, AirPods battery, screenshot copied, recording">
</p>

## Features

| | |
|---|---|
| **Now playing** | Spotify or YouTube in Chrome, with art and controls. If both play, Spotify wins until you pause it. |
| **Calendar** | The day's events and reminders beside a month grid. Tick reminders off; click one to see it in full or open it in Reminders. |
| **Focus** | One tap starts a 5, 15, 25, 45 or 60 minute timer. The countdown sits beside the notch. |
| **Status** | Mac and earbud battery, CPU and memory, measured only while you look. |
| **Earphones** | AirPods or any Bluetooth buds pop in with their battery. Wired EarPods get their own animation. |
| **Screenshot & record** | One click each. Both land on your clipboard, ready to paste. |
| **HUDs** | Volume and brightness in the notch instead of the system overlay. |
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
| Volume & brightness HUD | **Accessibility** | Click **+**, choose Hatch from Applications, switch it on, then reopen Hatch. |
| Screen recording | **Screen & System Audio Recording** | Switch Hatch on. |
| Calendar | **Calendars** and **Reminders** | Allow full access. |

Accessibility lets Hatch notice the volume and brightness keys. It doesn't read what you type. If you build Hatch yourself without a paid developer account, macOS forgets these permissions on every rebuild; remove Hatch from the list and add it again.

## Battery

When nothing is happening, Hatch does nothing: **0% CPU and no wake-ups at idle** on an M5 Pro. Earphones, Spotify and Claude Code arrive as system events, stats run only while their tab is open, and timers are a single end time.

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
