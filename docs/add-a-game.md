# Add a game

Got a Windows game you'd like to play in MacWin? Trying it takes a few minutes. You don't edit any files: you pick options in MacWin and click Play.

**Before you start:** MacWin is set up, and its Windows Steam is signed in with the account that **owns the game**. Then add the game: in MacWin's **Library**, click **+ Add a Game** (or **File → Add a Game…**, ⌘N). It opens Steam for you; find the game and click **Install**. When the install finishes, the game appears in the Library by itself. There's no folder to pick: games come from your Steam account.

## 1. Click Play

Every game installed in MacWin's Steam shows up in the Library, marked **Untested**. Select it and click **Play**.

- **Not in the Library?** Make sure the game finished installing in that Steam window, signed in with the account that owns it.

## 2. If it doesn't run well, open Game Settings

Quit the game first. Select it, then click **⋯ → Game Settings…** (also in the menu bar: **Game → Game Settings…**, ⌘I). MacWin has already filled in the usual answer: it starts the game's own program, marked **recommended**, with **D3DMetal** graphics. Most games need only that. Click **Save & Play**.

Still not right? Change one thing at a time, then click **Save & Play** again:

| If you see | In Game Settings |
| --- | --- |
| "Failed to initialize graphics", or a black screen | Set **Graphics** to **DXMT**. If that fails too, try **DXVK**. |
| A launcher or an "install prerequisites" window | In **Start the game**, try the next program in the list, from the top down. |
| It starts, then quits after a few seconds | Set **Start the game** to **Through Steam**. |
| Graphics still fail with every option | Set **Graphics** back to **D3DMetal**. Under **Launch options**, click **Suggest** and try each one, starting with `-force-d3d11`. |
| The camera spins, or the mouse feels wrong | Switch the game to **fullscreen** in its own settings, and write that in **Tip for players**. |

MacWin saves your settings on your Mac and never changes the game's files. Once you've saved, the game's label says **Experimental** until you rate it (step 3), and a **Reset** button appears that goes back to MacWin's own settings.

## 3. Say how well it runs, and share

Play for at least 10 minutes: menus, gameplay, sound, controls, and online with friends if the game has it. Then quit the game and open **Game Settings** (⋯ → Game Settings…):

1. Under **How well does it run?**, pick **Works**, **Works with a tip** (and write the tip), or **Doesn't work**. Players see your answer and your tip under the game.
2. Click **Share…**. MacWin saves your settings and opens a GitHub form in your browser with everything filled in. Sign in to GitHub if it asks (a free account is enough), add how long you played at the end of **How you tested it**, and click **Create**.

Sharing is how a game becomes supported for everyone, and a **Doesn't work** report helps too. Only share games you own.

## Good to know

- **Stuck?** Ask in [Discussions](https://github.com/Framor81/MacWin/discussions), or [file a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml) with what you tried.
- **Check the graphics layer:** with Terminal, `/Applications/MacWin.app/Contents/Helpers/macwin diagnose GAME-ID` runs the game for 45 seconds and says which graphics layer loaded. The id is the file name in the folder **Help → Open My Profiles Folder** opens, without `.json`.
- **Games that need a file changed**, such as a setting turned off, and everything else a profile can do, are in the [profile reference](profile-schema.md), including how to write one by hand.
