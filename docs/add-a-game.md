# Tutorial: add a game and change its settings

This walks you through getting a new Windows game running in MacWin, and through every setting you can change. You don't edit any files: everything is a button or a menu in MacWin.

**Before you start:** MacWin is set up (the **Setup** page shows four green checks), and its Windows Steam is signed in with the account that **owns the game**.

## 1. Add the game

1. In MacWin's **Library**, click **+ Add a Game** (or **File → Add a Game…**, ⌘N). Steam's window opens.
2. Find the game in Steam and click **Install**. Steam downloads it.
3. When the download finishes, the game appears in the Library by itself, marked **Untested** if MacWin doesn't know it yet. There's no folder to pick: games come from your Steam account.

Not showing up? Make sure the download finished in that Steam window, and that Steam is signed in with the account that owns the game.

## 2. Play it

Select the game and click **Play** (or double-click its cover). While it starts, the game's page says what's happening: checking the graphics files, starting Steam, then starting the game. The game opens in its own window.

Once it's running, the page says which graphics layer it really uses, for example **Running on D3DMetal**. If that isn't the one its settings ask for, an orange message says what went wrong and what to do.

To close just this game, click **Stop**. To close everything (Steam and every game), use **Steam → Stop Everything** (⌘.). Both show **Closing…** with a spinner until it's done.

## 3. If it closes right away

If a game closes within a few seconds of starting, its page offers:

- **Restart Steam:** quits Steam and every game, then opens Steam again. Fixes most "it won't start" problems, especially after a game closed badly. Then click **Play**.
- **Try Another Graphics Mode:** starts the game once with the other graphics layer (DXMT or D3DMetal), without changing its settings. If it runs, click **Keep DXMT for this game** to save that.
- **Diagnose…:** checks everything and tells you what's wrong (step 6).

## 4. Change its settings

Select the game, then **⋯ → Game Settings…** (or **Game → Game Settings…**, ⌘I). Quit the game first. MacWin has already filled in the usual answer: the game's own program, marked **recommended**, with **D3DMetal** graphics. Most games need only that.

<img src="media/tutorial-game-settings.jpg" alt="Game Settings for Lethal Company: Program, Graphics, Launch options, Steam overlay, Show frame rate, Retina resolution and How well does it run" width="640">

| Setting | What it does |
| --- | --- |
| **Program** | Which program MacWin starts. The **recommended** one is MacWin's best guess at the game itself, skipping launchers, installers and crash reporters. **Through Steam** lets Steam start it instead. |
| **Graphics** | How the game's Windows graphics (DirectX) become Mac graphics (Metal). **D3DMetal** is Apple's own and works for most games. **DXMT** and **DXVK** are alternatives to try when D3DMetal fails. **Wine's default** is slowest; a last resort. |
| **Launch options** | Extra words passed to the game, like `-force-d3d11`. **Suggest** has common ones for Unity and Unreal games. Leave it empty unless a tip or the table below says otherwise. |
| **Steam overlay** | Steam's in-game overlay (Shift+Tab). Turn it off if the mouse or keyboard stops working in the game; invites still work from Steam's window. |
| **Show frame rate** | Shows Metal's performance overlay in the **Top left** or **Top right** corner of the game: frames per second and frame time. Handy for checking how well it runs. |
| **Retina resolution** | Draws at your screen's full sharpness. Looks crisper but runs slower, and some games then show tiny menus. |
| **How well does it run?** | Your rating: **Untested**, **Works**, **Works with a tip** or **Doesn't work**. |
| **Tip for players** | A short note shown on the game's page, like "Play in fullscreen". |

Then click:

- **Save & Play** to try it straight away, **Save** to keep it for later, or **Cancel** to change nothing.
- **Reset** to drop your changes and go back to MacWin's own settings for the game.
- **Share…** to send your settings to MacWin so everyone gets them (step 7).

MacWin keeps your settings on your Mac and never changes the game's files. Change **one thing at a time**, then **Save & Play**, so you know what helped.

### What to change when

| If you see | Try this |
| --- | --- |
| "Failed to initialize graphics", "DirectX 12 is not supported", or a black screen | **Graphics → DXMT**. If that fails too, **DXVK**. |
| A launcher or an "install prerequisites" window | **Program:** the next program in the list, from the top down. |
| It starts, then quits after a few seconds | First **Restart Steam** and play again. Then **Program → Through Steam**. |
| Graphics fail with every option | **Graphics → D3DMetal**, then **Launch options → Suggest**, starting with `-force-d3d11` (Unity) or `-dx11` (Unreal). |
| The mouse or keyboard stops working | Turn off **Steam overlay**. |
| The camera spins, or the mouse feels wrong | Switch the game to **fullscreen** in its own settings, and write that in **Tip for players**. |
| It runs but looks blurry | Turn on **Retina resolution**. |
| It runs but feels slow | Set **Show frame rate** to a corner to see the number; turn off **Retina resolution** if it's on. |

## 5. Fixes for supported games

Some supported games come with **Fixes**: changes to the game's files that make it run, like copying a runtime it needs. If a game has any, its **⋯** menu shows **Fixes…**. Each fix says what it does, and has **Apply** and **Undo**. MacWin backs up what it changes.

## 6. Diagnose

Something still wrong? Select the game, then **⋯ → Diagnose…** (or **Game → Diagnose…**, ⇧⌘D). MacWin checks the game's settings, its graphics files, stray graphics files in its folder and Wine itself. Then it starts the game, checks which graphics layer loaded and whether it stays open for 30 seconds, and ends with a plain verdict: what's wrong and what to do.

<img src="media/tutorial-diagnose.jpg" alt="Diagnose for Lethal Company: seven checks passed, ending with a verdict and Copy for Discord" width="640">

Click **Copy for Discord** to copy the results, with personal details removed, and paste them when asking for help. **Report a Problem…** opens a GitHub form with the details filled in.

## 7. Share how it runs

Play for at least 10 minutes: menus, gameplay, sound, controls, and online with friends if the game has it. Then quit and open **Game Settings**:

1. Under **How well does it run?**, pick **Works**, **Works with a tip** (and write the tip), or **Doesn't work**.
2. Click **Share…**. MacWin saves your settings and opens a GitHub form with everything filled in. Sign in to GitHub if it asks (a free account is enough), add how long you played at the end of **How you tested it**, and click **Create**.

Sharing is how a game becomes supported for everyone, and a **Doesn't work** report helps too. Only share games you own.

## Good to know

- **Restart Steam** (Steam menu, ⇧⌘R) and **Stop Everything** (⌘.) are also in **Settings**, along with **Repair**, which checks and fixes the whole setup.
- **Your settings files** are in the folder **Help → Open My Profiles Folder** opens, one per game.
- **Stuck?** Ask in [Discussions](https://github.com/Framor81/MacWin/discussions), with the Diagnose results.
- **Everything a profile can do**, including writing one by hand, is in the [profile reference](profile-schema.md).
