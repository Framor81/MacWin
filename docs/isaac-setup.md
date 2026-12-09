# Setup Guide

Get Windows Steam running on an Apple Silicon Mac and play The Binding of Isaac: Repentance or any other game you own. Takes about 5 minutes, once. You need macOS 14 or later and a Steam account that owns the game.

## 1. Install MacWin

[Download the latest release](https://github.com/Framor81/MacWin/releases/latest/download/MacWin.zip), unzip it and drag **MacWin** to Applications.

MacWin isn't notarized by Apple yet, so the first time you open it macOS says it can't verify the developer:

1. Click **Done**. Don't move it to the Trash.
2. Open **System Settings → Privacy & Security** and scroll to **"MacWin" was blocked**.
3. Click **Open Anyway** and confirm with your password or Touch ID.

MacWin never asks you to turn off Gatekeeper. You can check the download against `SHA256SUMS` on the release page.

## 2. Follow the Setup checklist

MacWin opens on **Setup** until everything is ready. Click **Set Up** once; MacWin does each step in order and checks it off:

| Step | What happens |
| --- | --- |
| Rosetta 2 | If it isn't installed, MacWin installs it. macOS asks for your password in its own window. Windows programs need Apple's Rosetta translator. |
| Windows engine | MacWin downloads Sikarugir's wrapper template and Wine engine (about 250 MB) from Sikarugir's official GitHub, the exact versions every supported game was tested with (Template 1.0.11, engine `WS12WineSikarugir10.0_6`), and checks each against GitHub's checksum. You don't need Sikarugir Creator or to choose an engine. (Other sites offering "Sikarugir" aren't the project's.) |
| Windows Steam | MacWin creates `~/Applications/Sikarugir/MacWin Steam.app`, downloads Steam's installer from Valve and installs Windows Steam. Steam then updates itself for a few minutes. |
| Sign in to Steam | Sign in in Steam's own window with your Steam account. The sidebar turns green: **Signed in to Steam**. |

Each step checks whether it's already done, so if anything fails, click **Set Up** again.

Already made a wrapper with Windows Steam by hand? Choose **Steam → Use Existing Wrapper…** in the menu bar (it is also in **Settings**) and pick it.

## 3. Play

1. In Windows Steam, install the game (for Isaac: The Binding of Isaac: Rebirth with your DLC) in the default library folder. **Install in Steam** in MacWin's Library opens the install page for you.
2. In MacWin's **Library**, select the game and click **Play**. If Steam isn't signed in, MacWin opens it and waits for you.

## If something goes wrong

| Problem | Fix |
| --- | --- |
| A game won't start, or Steam's window won't open | **Settings → Restart Steam** (or ⇧⌘R). It quits Steam and every game, then opens Steam again. MacWin also offers it when a game hasn't appeared after a while. |
| Steam or a game is stuck | **Steam → Stop Everything** (⌘.). This closes everything in the wrapper. |
| "The d3dmetal graphics layer is missing", or a game says it needs a D3D11 or DirectX 12 GPU | MacWin normally fixes this by itself when it opens or when you click **Play**: it downloads Sikarugir's tested graphics files if needed. If it doesn't, click **Settings → Repair**, then **Play** again. |
| "Not signed in" after signing in somewhere else | Steam allows one signed-in client per account. Click **Show Steam** and sign in again. |
| Isaac crashes with mods installed | In the Library, choose **⋯ → Fixes…** and apply **Disable Isaac mods**. Undo it the same way. |
| The camera spins in Raft or another game | Switch the game to **fullscreen** in its settings. In a window, Wine can lose track of trackpad movement. |
| A game isn't in the Library | It must be installed in the wrapper's Windows Steam, not the Mac Steam app. |
| An error mentions a log | **Help → Show Logs in Finder.** Logs stay on your Mac. |

Not yet tested: Repentance+, online co-op, REPENTOGON, Intel Macs and individual mods.

## Report your result

Working or not, [file a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml) with your Mac chip, macOS version and whether you reached gameplay. Remove personal paths from any logs, and never attach your wrapper, game files or Steam files.
