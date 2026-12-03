# Isaac Setup

This is an unofficial Windows compatibility workaround. It requires your own Steam account, Rebirth, and the DLC required for Repentance. MacWin is free; it does not provide game licenses or files.

## 1. Install Free Prerequisites

Install Python 3.10 or later and MacWin using the [README](../README.md). Install Sikarugir from its [official project](https://github.com/Sikarugir-App/Sikarugir). Check upstream requirements for your macOS version; the current upstream documentation lists macOS 14.6 or later and Rosetta 2 for Apple Silicon.

With Homebrew already installed:

```sh
brew install --cask Sikarugir-App/sikarugir/sikarugir
```

If Homebrew asks you to trust the tap, review its source before approving it. On Apple Silicon, install Rosetta if needed:

```sh
/usr/sbin/softwareupdate --install-rosetta --agree-to-license
```

You do not need a separate Wine Stable installation when using the Sikarugir wrapper's bundled engine.

## 2. Create Your Own Wrapper

1. Open Sikarugir Creator, download its template, and select a Wine engine.
2. Create a wrapper named `MacWin` in `~/Applications/Sikarugir`.
3. Open its configuration. A placeholder such as `C:\nothing.exe` means no application is installed yet.
4. Download [Windows Steam from Valve](https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe).
5. In the wrapper, choose Install Software, then Choose Setup Executable, and select `SteamSetup.exe`.
6. Keep Steam's default destination, `C:\Program Files (x86)\Steam`.
7. Set the wrapper's Windows app to `C:\Program Files (x86)\Steam\steam.exe` after installation.
8. Sign in inside Windows Steam, complete Steam Guard there, and install Rebirth with your owned Repentance DLC and required preceding DLC.

Create a fresh Isaac wrapper rather than copying the maintainer's shared Isaac/MECCHA wrapper. MECCHA's graphics experiments are not needed for Isaac. Start with the selected engine's defaults; a verified clean-machine graphics recipe is still an open alpha checkpoint.

## 3. Attach and Check

```sh
macwin prefix attach-sikarugir steam-main --wrapper "$HOME/Applications/Sikarugir/MacWin.app"
macwin doctor
macwin prefix status
macwin steam apps
macwin launch dry-run repentance
```

Use your actual `.app` path if you named it differently. Attaching writes a small local record; it does not copy the wrapper or its contents.

The base Steam app id is `250900`. Repentance DLC may not have a separate app manifest, so a missing DLC manifest is not proof it is absent. Confirm the installed DLC and title screen in Windows Steam/the game. External Steam libraries are not currently discovered; use Steam's default library inside the wrapper for this alpha.

## 4. Launch

```sh
macwin launch run repentance
```

The command starts Windows Steam with `-applaunch 250900`. It reports a process id and log paths. Confirm that the game reaches the Repentance menu, loads a save, and completes a run before reporting your Mac as working.

If Steam or Wine gets stuck:

```sh
macwin launch stop
macwin launch run repentance
```

`launch stop` closes everything in the selected prefix, including Steam and other games. Use Steam's Exit command for a normal shutdown when possible. If macOS leaves an uninterruptible process after shutdown, a logout or restart may be necessary.

## 5. Optional Mod Troubleshooting

Run the game once to generate its settings, then close it before editing settings. MacWin searches:

```text
MacWin.app/Contents/SharedSupport/prefix/drive_c/users/<wine-user>/
  Documents/My Games/Binding of Isaac Repentance/options.ini
```

Inspect, then apply the reversible mod-disable fix:

```sh
macwin fixes plan repentance
macwin fixes apply repentance --fix-id isaac-disable-mods
```

To restore the full saved settings snapshot after closing Isaac:

```sh
macwin fixes undo repentance --fix-id isaac-disable-mods
```

If several Wine users have separate settings, MacWin refuses to choose between them. Locate the intended `options.ini` manually. The fix does not support Repentance+ settings yet. REPENTOGON, online co-op, and individual mods are unverified.

## 6. Gatekeeper and Feedback

If macOS blocks a runner, check its origin and follow the approval instructions in System Settings > Privacy & Security. MacWin does not disable Gatekeeper or remove quarantine attributes. Use [Apple's guidance](https://support.apple.com/en-us/102445) when reviewing an unsigned app.

For a compatibility report, include your Mac chip, macOS version, Sikarugir template and engine versions, game/DLC version, whether mods were disabled, and what actually worked. Redact personal details from `macwin doctor --json`, `macwin launch summary repentance`, and logs before posting. Do not attach your wrapper, prefix, game files, or Steam account files.
