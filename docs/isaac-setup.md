# Isaac Setup

Get The Binding of Isaac: Repentance running on an Apple Silicon Mac. You need a Steam account that owns Rebirth and the Repentance DLC. Takes about 15 minutes, once.

## 1. Install the tools

You need macOS 14.6 or later and Python 3.10 or later. Install MacWin as shown in the [README](../README.md), then Sikarugir and Rosetta 2:

```sh
brew install --cask Sikarugir-App/sikarugir/sikarugir
```

```sh
softwareupdate --install-rosetta --agree-to-license
```

## 2. Create a wrapper with Windows Steam

1. Open **Sikarugir Creator**, download a template, pick a Wine engine, and create a wrapper named `MacWin` in `~/Applications/Sikarugir`.
2. Download [Windows Steam from Valve](https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe).
3. In the wrapper's configuration, choose **Install Software → Choose Setup Executable** and pick `SteamSetup.exe`. Keep the default install folder.
4. Set the wrapper's Windows app to `C:\Program Files (x86)\Steam\steam.exe`.
5. Open the wrapper, sign in to Steam, and install The Binding of Isaac: Rebirth with your DLC. Use Steam's default library folder.

Start from a fresh wrapper with the engine's default settings.

## 3. Attach and launch

```sh
macwin prefix attach-sikarugir steam-main --wrapper "$HOME/Applications/Sikarugir/MacWin.app"
```

```sh
macwin doctor
```

```sh
macwin launch run repentance
```

Use your own `.app` path if you named the wrapper differently. Attaching only records the path; nothing is copied.

## If something goes wrong

| Problem | Fix |
| --- | --- |
| Steam or the game is stuck | `macwin launch stop`, then launch again. This closes everything in the wrapper. |
| Isaac crashes with mods installed | Close the game, then `macwin fixes apply repentance --fix-id isaac-disable-mods`. Undo with `macwin fixes undo repentance --fix-id isaac-disable-mods`. |
| `steam apps` doesn't list Isaac | Check it's in Steam's default library. Repentance DLC may not show separately, so confirm it in the game's title screen. |
| macOS blocks an app | Check where it came from, then allow it in **System Settings → Privacy & Security** ([Apple's guide](https://support.apple.com/en-us/102445)). MacWin never disables Gatekeeper. |
| Stuck processes after `launch stop` | Log out or restart. |

Not yet tested: Repentance+, online co-op, REPENTOGON, Intel Macs, and individual mods.

## Report your result

Working or not, [file a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml) with your Mac chip, macOS version, Sikarugir engine version, and whether you reached a run. Remove personal paths from any logs, and never attach your wrapper, game files, or Steam files.
