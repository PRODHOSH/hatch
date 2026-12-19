# Installing Hatch

About five minutes. You need a Mac on **macOS 14 Sonoma or later**. It's made for MacBooks with a notch, but runs on any Mac.

- [1. Download](#1-download)
- [2. Move it to Applications](#2-move-it-to-applications)
- [3. Open it the first time](#3-open-it-the-first-time)
- [4. Turn on the volume and brightness HUD](#4-turn-on-the-volume-and-brightness-hud)
- [5. The other permissions](#5-the-other-permissions)
- [6. Claude Code (optional)](#6-claude-code-optional)
- [Updating](#updating) · [Uninstalling](#uninstalling) · [Something's not working](#somethings-not-working)

## 1. Download

1. Go to the [latest release](https://github.com/PRODHOSH/hatch/releases/latest).
2. Under **Assets**, click **Hatch.zip**. It's about 11 MB and lands in your Downloads folder.

<details>
<summary>Optional: check the download wasn't changed</summary>

Each release lists a **SHA-256** for Hatch.zip. It isn't a password or a key: it's a fingerprint of the file. If even one byte of your download is different, the fingerprint is different. To check it, open **Terminal** and run:

```sh
shasum -a 256 ~/Downloads/Hatch.zip
```

The long code it prints should match the one on the release page exactly.
</details>

## 2. Move it to Applications

1. Open **Downloads** and double-click **Hatch.zip**. You get **Hatch** (the egg icon).
2. Drag **Hatch** into your **Applications** folder.

Hatch has to live in Applications. Run from Downloads, macOS keeps it in a locked-down copy and some features won't work.

## 3. Open it the first time

Hatch is free and not paid for through Apple's developer program, so Apple hasn't notarized it. macOS warns you once. This is normal for free, open-source Mac apps.

1. Double-click **Hatch** in Applications. macOS says it can't check the app. Click **Done** (or **OK**).
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the **Security** section. You'll see *"Hatch" was blocked to protect your Mac*. Click **Open Anyway**.
4. Confirm with Touch ID or your password, then click **Open Anyway** again.

You only do this once. Hatch now shows in the notch and as an egg in the menu bar. Settings and Quit live in that menu bar icon.

<details>
<summary>Prefer Terminal?</summary>

This removes the "downloaded from the internet" flag so macOS stops asking:

```sh
xattr -dr com.apple.quarantine /Applications/Hatch.app
```
</details>

## 4. Turn on the volume and brightness HUD

So Hatch can show volume and brightness beside the notch instead of the big system overlay, it needs **Accessibility**. Hatch uses it only to notice the volume, brightness and media keys. It never sees what you type.

1. On first launch Hatch asks. Choose **Open System Settings**.
   - Missed it? Click the egg in the menu bar → **Settings** → **HUDs** → **Allow…**
2. In **Privacy & Security → Accessibility**, switch **Hatch** on.
   - There's no **+** button on that page in recent macOS. An app shows up there only after it asks, which is what step 1 does.
3. On recent macOS you may see a long *System & App Protection Override* screen. It's the standard warning macOS shows for **any** app given Accessibility. Click **OK** on each item, then **Allow System & App Protection Override**.
4. Quit Hatch from the menu bar icon and open it again.

Skip this step if you like. Everything else works, and you'll just see the normal macOS volume overlay.

## 5. The other permissions

Hatch asks for each one the first time you use the feature. Say yes to the ones you want.

| When you… | macOS asks for | Why |
|---|---|---|
| Open the **Calendar** tab | **Calendars** and **Reminders** | To show today's events and reminders. They stay on your Mac. |
| Play **Spotify** | Permission to **control Spotify** | To show the song and make play, pause and skip work. |
| Press **Record** | **Screen & System Audio Recording** | To record your screen. The video goes to **Movies → Hatch**. |

You can change any of these later in **System Settings → Privacy & Security**.

## 6. Claude Code (optional)

If you use [Claude Code](https://claude.com/claude-code), Hatch can show when a session is **working**, **needs you**, or is **done**.

Open **Terminal** and run:

```sh
curl -fsSL https://raw.githubusercontent.com/PRODHOSH/hatch/main/scripts/install-claude-hook.sh | sh
```

That's it. Start a new Claude Code session to see it.

What this does (you can [read the script](scripts/install-claude-hook.sh) first):

- It writes a tiny script to `~/.hatch/claude-hook.sh`.
- It adds three hooks to `~/.claude/settings.json`: when you send a prompt, when Claude needs you, and when it finishes. Your other settings are kept, and a backup is saved as `settings.json.hatch-backup`.
- Each hook writes one line to `~/.hatch/claude.json`: the event, the project folder's name and the time. Hatch watches that file. Nothing is sent anywhere.

To take it out again:

```sh
curl -fsSL https://raw.githubusercontent.com/PRODHOSH/hatch/main/scripts/install-claude-hook.sh | sh -s -- --remove
```

## Updating

Download the new **Hatch.zip**, quit Hatch from the menu bar, and drag the new one into Applications, replacing the old one. You may need to repeat step 3, and switch Accessibility (step 4) off and on again.

## Uninstalling

1. Quit Hatch from the menu bar icon.
2. Drag **Hatch** from Applications to the Bin.
3. Optional: delete the `~/.hatch` folder, and remove Hatch from **Privacy & Security → Accessibility**.
4. If you set up Claude Code, run the `--remove` command above.

## Something's not working

| Problem | Fix |
|---|---|
| *"Hatch is damaged and can't be opened"* | Run the Terminal command in step 3, then open it again. |
| Volume still shows the big system overlay | Do step 4, then quit and reopen Hatch. |
| Hatch isn't in the Accessibility list | Menu bar egg → **Settings** → **HUDs** → **Allow…** |
| Spotify song doesn't show | Open Spotify once, then in **Privacy & Security → Automation** make sure Hatch can control Spotify. |
| Nothing shows for Claude Code | Start a *new* Claude Code session after running the setup. Check that `~/.hatch/claude.json` changes when you send a prompt. |

Still stuck? [Open an issue](https://github.com/PRODHOSH/hatch/issues).
