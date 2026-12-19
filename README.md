<p align="center">
  <img src="brand/icon-256.png" width="128" height="128" alt="Hatch icon: a clay egg with its lid open and the notch peeking out">
</p>

<h1 align="center">Hatch</h1>

<p align="center">The notch on your MacBook, opened up.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift and SwiftUI">
  <img src="https://img.shields.io/badge/license-GPL--3.0-1b49a6" alt="GPL-3.0 license">
  <img src="https://img.shields.io/badge/built%20on-Boring%20Notch-444" alt="Built on Boring Notch">
  <img src="https://img.shields.io/badge/idle%20CPU-0%25-2ea043" alt="0% CPU at idle">
</p>

Hatch turns the notch into a small Dynamic Island: what's playing, what's next on your calendar, how charged your earbuds are, and whether Claude Code is waiting on you. It's free, it's open, and it leaves your battery alone when nothing is happening.

I made it because the polished notch apps cost money and the free one I tried drained my battery over a full day of college. Hatch is a fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch) with the parts I actually use pushed further.

## What's in the notch

**Music.** Spotify, Apple Music and anything playing in Chrome, YouTube included. Album art, controls and a visualizer, right in the closed notch.

**Calendar and Reminders.** Today's events and reminders, one hover away.

**Clipboard (off by default).** Turn it on in Settings → Clipboard and you get a tab with the last 25 things you copied, each with a copy button. It lives in memory only, skips anything a password manager marks as secret, and stops completely when switched off.

**Status.** One tab, three small cards: battery for your Mac and the one Bluetooth device you have connected (earbuds that only report now and then show their last level), CPU with a rolling dot graph of the last half minute, and memory with used, free, pressure and peak. It only measures while the tab is open. iPhone battery isn't there: macOS gives apps no way to read it.

**Calendar.** The picked day's reminders and events on the left, the month on the right. Click any date to jump to it; today also lists overdue reminders. Tick a reminder off and it fills, strikes through and slides away, synced to your iPhone.

**Focus.** A Pomodoro timer. Pick Focus or Break, scrub the time tape to anything from a minute to eight hours, add a title if you like and start. The closed notch shows a small ring and the countdown; a chime plays when it's done.

**Screenshot and record.** Two buttons in the open notch. Screenshot brings up Apple's crosshair (drag an area, Space for a window) and copies the picture. Record captures the screen until you tap stop, shows a red timer in the notch meanwhile, saves to Movies/Hatch and copies the file so you can paste it anywhere. macOS asks for Screen Recording once.

**HUDs.** Volume, brightness and keyboard backlight show in the notch instead of the system overlay. It needs Accessibility access once.

**Cleaner.** Settings → Cleaner removes an app together with the files it leaves behind in your Library, or clears big caches and logs. You review the list first, and everything goes to the Bin, never straight to deletion. Apple's apps and system folders are off limits.

**Earphones.** Connect Bluetooth earbuds and the notch drops into a card with a 3D pair spinning in and the battery filling up, for any brand, not just AirPods. Want your own animation? Put a square clip with a black background at `~/.hatch/earbuds.mp4` and Hatch plays that instead. Wired EarPods, through the headphone jack or USB-C, get a smaller pill with the EarPods symbol. The player's last button shows where sound is going (laptop, earbuds, AirPods, TV) and switches it.

**HUDs.** Volume, brightness and keyboard backlight, drawn in the notch instead of the stock overlay.

## Battery

If nothing is happening, Hatch does nothing. Measured on an M5 Pro MacBook Pro: **0.0% CPU and no wake-ups at idle**, about 85 MB of memory.

What keeps it there:

- Earphones and Claude Code ride on system events (CoreAudio listeners, a kernel file watch). Nothing polls.
- Stats sample every 1.5 seconds, and only while the Stats tab is open. Bluetooth batteries are read when a device connects and once a minute while the Batteries tab is open.
- When it's on, the clipboard check is one integer read a second, which macOS batches with its own wake-ups. When it's off, nothing runs.
- Caffeinate is a power assertion. Off means nothing runs.
- A fix over upstream: the idle face animation started a new repeating timer every time it appeared and never stopped any of them.

If you ever catch Hatch using power while idle, that's a bug. Open an issue.

## Run it

You need a MacBook on macOS 14 or later and Xcode (free on the App Store). Command Line Tools alone aren't enough.

1. Point the command line at Xcode, once:

   ```bash
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   ```

2. Get the code and open it:

   ```bash
   git clone https://github.com/PRODHOSH/hatch.git
   cd hatch
   open boringNotch.xcodeproj
   ```

3. Wait for Xcode to fetch packages. Click **boringNotch** at the top of the file list, choose the **boringNotch** target, open **Signing & Capabilities**, and pick your Apple ID under **Team**. A free account works. Do the same for the **BoringNotchXPCHelper** target.
4. Press **Cmd+R**.
5. Allow what it asks for: Accessibility for the HUDs, Calendar and Reminders, and the camera only if you use the mirror.

To keep it around, choose **Product → Archive → Distribute App → Copy App** and drag `Hatch.app` into Applications. With a free Apple ID the signature expires after a while; rebuild when it does.

To update, `git pull` and press Cmd+R again. Hatch never updates itself.

## Claude Code in the notch

Claude Code runs a tiny script at three moments. The script writes one line to `~/.hatch/claude.json`, and Hatch reacts right away.

Add this to `~/.claude/settings.json`, with the full path to your clone:

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "/path/to/hatch/scripts/hatch-claude-hook.sh working" }] }],
    "Notification":     [{ "hooks": [{ "type": "command", "command": "/path/to/hatch/scripts/hatch-claude-hook.sh waiting" }] }],
    "Stop":             [{ "hooks": [{ "type": "command", "command": "/path/to/hatch/scripts/hatch-claude-hook.sh done" }] }]
  }
}
```

Try it without Claude:

```bash
sh scripts/hatch-claude-hook.sh waiting
```

The very first time, Hatch takes up to a minute to notice the new `~/.hatch` folder. After that it's instant.

## Not there yet

- **Calls.** macOS gives other apps no way to see a call, and guessing from the microphone mistook voice chats for calls, so there's no call pill.
- **A download.** There's no signed DMG yet; build it as described above.

## Where the code lives

The Xcode project and source folder keep Boring Notch's names (`boringNotch`) on purpose, so upstream fixes merge cleanly. Everything Hatch adds is in [`boringNotch/Hatch`](boringNotch/Hatch). The app, its bundle id (`com.prodhosh.hatch`) and everything you see say Hatch.

## Credits

Hatch stands on [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam and its contributors: the notch window, animations, music, calendar and HUDs are their work. Hatch leaves out their shelf. [Atoll](https://github.com/Ebullioscopic/Atoll) was the reference for which extras were worth adding. The icon is a clay egg with its lid hinged open and the notch peeking out.

## License

GPL-3.0, the same as Boring Notch. See [LICENSE](LICENSE) and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).
