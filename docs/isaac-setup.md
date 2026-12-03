# Setup

Get Windows Steam running on an Apple Silicon Mac, then play The Binding of Isaac: Repentance. Takes about 5 minutes, once.

## 1. Install the tools

You need macOS 14.6 or later and Python 3.10 or later. Install MacWin as shown in the [README](../README.md), then Sikarugir and Rosetta 2:

```sh
brew install --cask Sikarugir-App/sikarugir/sikarugir
```

```sh
softwareupdate --install-rosetta --agree-to-license
```

Open **Sikarugir Creator** once and let it download a template and a Wine engine. You don't need to create a wrapper in it.

## 2. Set up Windows Steam

```sh
macwin setup
```

This creates `~/Applications/Sikarugir/MacWin Steam.app`, downloads Steam's installer from Valve, installs Windows Steam in the wrapper and opens it. Steam updates itself for a few minutes, then asks you to sign in. Setup finishes once you're signed in. If anything fails, run it again: finished steps are skipped.

Already made a wrapper with Windows Steam by hand? Attach it instead: `macwin prefix attach-sikarugir --wrapper "$HOME/Applications/Sikarugir/MacWin.app"`.

## 3. Install and launch

In Windows Steam, install The Binding of Isaac: Rebirth with your DLC in the default library folder. Then:

```sh
macwin launch run repentance
```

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
