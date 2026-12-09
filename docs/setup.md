# Setup guide

About 5 minutes, once. Tick each step as you go.

**You need:** an Apple Silicon Mac (M1 or later) · macOS 14 or later · about 5 GB free · a Steam account that owns your games

## 1. Install MacWin

- [ ] [Download MacWin.zip](https://github.com/Framor81/MacWin/releases/latest/download/MacWin.zip) and unzip it.
- [ ] Drag **MacWin** to **Applications** and open it.
- [ ] macOS says it can't check the developer. Click **Done**, not Move to Trash.
- [ ] Open **System Settings → Privacy & Security**, scroll to **"MacWin" was blocked**, and click **Open Anyway**.

You approve it only once. MacWin isn't notarized by Apple yet, and it never asks you to turn off Gatekeeper. To check the download, compare it with `SHA256SUMS` on the [release page](https://github.com/Framor81/MacWin/releases/latest).

## 2. Set up Windows Steam

- [ ] On MacWin's **Setup** page, click **Set Up**.
- [ ] If macOS asks for your password, enter it. That installs Apple's Rosetta 2, which Windows programs need.
- [ ] Wait while MacWin checks off each step. Steam then updates itself for a few minutes.
- [ ] Sign in to Steam with your own account, in Steam's window. MacWin never sees your password.

The sidebar turns green when you're done: **Signed in to Steam**.

<details>
<summary>What Set Up does</summary>

| Step | What happens |
| --- | --- |
| Rosetta 2 | Installs Apple's translator for Intel code, if it's missing. |
| Windows engine | Downloads Sikarugir's Wine engine and wrapper template (about 250 MB) from [Sikarugir's official GitHub](https://github.com/Sikarugir-App/Sikarugir), in the exact versions the games were tested with, and checks them against GitHub's checksums. |
| Windows Steam | Creates `~/Applications/Sikarugir/MacWin Steam.app`, downloads Steam's installer from Valve and installs it. |

If a step fails, click **Set Up** again; it picks up where it stopped. Already made a Sikarugir wrapper with Steam yourself? Choose **Steam → Use Existing Wrapper…** instead.
</details>

## 3. Play

- [ ] Install a game in **Windows Steam**, not the Mac Steam app. For a supported game, **Install in Steam** in MacWin's Library opens its install page.
- [ ] In MacWin's **Library**, select the game and click **Play**.

A game marked **Untested** may need different settings. See [Add a game](add-a-game.md).

## If something goes wrong

| Problem | Try |
| --- | --- |
| A game or Steam won't open | **Steam → Restart Steam** (⇧⌘R) |
| Steam or a game is stuck | **Steam → Stop Everything** (⌘.) |
| "d3dmetal is missing", or "needs a DirectX 11/12 GPU" | **Settings → Repair**, then Play again |
| "Not signed in" after signing in on another computer | Click **Show Steam** and sign in again. Steam allows one sign-in at a time. |
| A game isn't in the Library | Install it in Windows Steam, not Mac Steam. |
| The camera spins (Raft and others) | Switch the game to fullscreen in its own settings. |
| Isaac crashes with mods | **⋯ → Fixes… → Disable Isaac mods** (you can undo it) |
| Something else | **⋯ → Diagnose…**, then copy the result into a [bug report](https://github.com/Framor81/MacWin/issues/new?template=bug_report.yml). |

## Tell us how it went

Working or not, [file a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml). Include your Mac's chip and macOS version. Never attach game files, Steam files or your wrapper.
