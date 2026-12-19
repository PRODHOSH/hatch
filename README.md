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
  <img src="docs/screenshots/demo.gif" width="720" alt="Hatch in use: Money Trees on Home, Calendar, Focus, Status, EarPods and Realme buds connecting, and the Sound HUD">
</p>

<p align="center">
  <a href="https://github.com/PRODHOSH/hatch/releases/latest"><b>Download</b></a> &nbsp;·&nbsp;
  <a href="INSTALL.md"><b>How to install</b></a> &nbsp;·&nbsp;
  <a href="#features">Features</a> &nbsp;·&nbsp;
  <a href="#battery">Battery</a>
</p>

## Why

Apps that do this well, like Droppy and Alcove, cost money. The free ones I tried kept my Mac awake doing nothing. I wanted the bits I use every day (my music, my calendar, a focus timer, my earbuds' battery) without paying for it in money or in battery. So I built Hatch for myself, and it's free for you too.

## Features

Move the pointer to the notch to open Hatch. Tabs on the left (**Home**, **Calendar**, **Focus**, **Status**), quick buttons on the right (screenshot, record, keep awake). When it's closed, small pills beside the notch tell you what's going on.

<table>
<tr>
<td><h3>Now playing</h3>Spotify, Apple Music or YouTube in Chrome. Nothing on? One tap starts Spotify or Apple Music. Big album art, a bar you can drag to any point, time left, shuffle, and the output switcher for AirPods or speakers.</td>
<td width="55%"><img src="docs/screenshots/home.png" alt="Home: Money Trees playing with big album art, a bar you can drag, shuffle and controls"></td>
</tr>
<tr>
<td><h3>Two players at once</h3>Spotify and a YouTube video both going? You get both, each with its own play and pause. One you haven't touched for two minutes steps aside.</td>
<td width="55%"><img src="docs/screenshots/two-players.png" alt="Two players at once: Spotify and YouTube, each with its own play and pause"></td>
</tr>
<tr>
<td><h3>Volume and brightness</h3>A slim bar beside the notch instead of the big overlay in the middle of your screen. Needs Accessibility (<a href="INSTALL.md#4-turn-on-the-volume-and-brightness-hud">how</a>).</td>
<td width="55%"><img src="docs/screenshots/hud.png" alt="Volume beside the notch: speaker icon, Sound, and a slim level bar"></td>
</tr>
<tr>
<td><h3>Earbuds</h3>AirPods or any Bluetooth buds swing in with their battery when they connect. Wired EarPods get their own icon.</td>
<td width="55%"><img src="docs/screenshots/connect.gif" alt="Earbuds connecting: the 3D earbuds swing in with their battery"></td>
</tr>
<tr>
<td><h3>Calendar</h3>Today's events and reminders beside the month. Tick reminders off, click one to read it in full, or tap a date to look ahead.</td>
<td width="55%"><img src="docs/screenshots/calendar.png" alt="Calendar: today's reminders and events next to a month grid"></td>
</tr>
<tr>
<td><h3>Focus timer</h3>Pick Focus or Break and tap a length. The countdown sits beside the notch while you work, and a chime tells you when it's done.</td>
<td width="55%"><img src="docs/screenshots/focus.png" alt="Focus: Focus or Break, with one-tap lengths"></td>
</tr>
<tr>
<td><h3>Status</h3>Mac and earbud battery, CPU and memory. Measured only while this tab is open.</td>
<td width="55%"><img src="docs/screenshots/status.png" alt="Status: battery rings, CPU graph and memory bar"></td>
</tr>
<tr>
<td><h3>Little pills</h3>The timer, your earbuds, a screenshot copied to the clipboard, a recording in progress. All the same small size, so nothing jumps around.</td>
<td width="55%"><img src="docs/screenshots/pills.png" alt="Closed notch pills: focus timer, AirPods battery, screenshot copied, recording"></td>
</tr>
</table>

Also:

- **Screenshot and record.** One click each, and both land on your clipboard ready to paste.
- **Claude Code.** See when a session is working, needs you, or is done. [Set it up](INSTALL.md#6-claude-code-optional) with one command.
- **Keep awake.** The cup button stops your Mac from sleeping until you click it again.
- **Cleaner.** In Settings: remove an app with its leftovers, or clear caches. Everything goes to the Bin, never deleted outright.

## Install

[**Download Hatch.zip**](https://github.com/PRODHOSH/hatch/releases/latest), drag it into Applications, and follow the [install guide](INSTALL.md). It walks through opening it the first time, the permissions, and Claude Code, step by step.

## Battery

When nothing is happening, Hatch does nothing: **0% CPU and no wake-ups at idle.**

Most notch apps lose battery the same way: they poll. A timer fires every second to ask "is music playing? did earbuds connect? what's the CPU?", and each tick wakes the processor even when nothing changed. Boring Notch also had idle animations that started repeating timers and never stopped them, so the app stayed busy with the notch closed.

Hatch only reacts:

- **Events, not polling.** Spotify, Now Playing, audio output and Claude Code tell Hatch when something changes. Between events nothing runs.
- **Only while you look.** CPU and memory are sampled while the Status tab is open, and stop when you close it.
- **Timers are one date.** The focus timer stores when it ends. The countdown is drawn only while it's on screen.
- **Animations stop.** The earbud model and the progress bar draw while they move, then go still.
- **Heavy work is lazy.** Bluetooth battery is read once when a device connects, not on a loop.

## Privacy

Hatch has no account, no analytics and no tracking. The only things it fetches from the internet are album art and song lyrics (the song title and artist go to [lrclib.net](https://lrclib.net)). Your calendar, reminders, clipboard and recordings stay on your Mac.

## Build it yourself

Open `boringNotch.xcodeproj` in a recent Xcode, pick your Apple ID under **Signing & Capabilities** for both targets, and press **⌘R**.

## Credits

Hatch is a fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam. The notch window, music and HUD plumbing are their work. Hatch's own code lives in [`boringNotch/Hatch`](boringNotch/Hatch); the project keeps upstream's names so fixes merge cleanly.

GPL-3.0, like Boring Notch. See [LICENSE](LICENSE).
