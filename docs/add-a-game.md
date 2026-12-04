# Add a game

Got a Windows game working in MacWin, or want to try? This takes about 15 minutes and needs no coding. A game's settings live in one small text file called a **profile**. You'll write one, try it in MacWin, and share it so everyone gets the game.

**Before you start:**

- MacWin is set up, and its Windows Steam is signed in with the account that **owns the game**. (MacWin runs its own Windows copy of Steam, separate from Steam for Mac.)
- The game is installed in that Windows Steam: in MacWin's **Library**, select the game, click the **⋯** button, then **Install in Steam**.

## 1. Try it as it is

Every game in MacWin's Windows Steam shows up in the Library, marked **Untested**. Select it and click **Play**.

- **It plays well?** No profile needed. [File a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml) so it can be marked supported. Done.
- **It doesn't start, shows a black screen or an error, or plays badly?** Keep going.
- **Not in the Library?** Check MacWin's Steam is signed in with the account that owns the game, and that the game finished installing there.

## 2. Find two things

| What | Where | Example |
| --- | --- | --- |
| **Steam app ID** | The number in the game's Steam store link: `store.steampowered.com/app/`**`1966720`**`/Lethal_Company/` | `1966720` |
| **Main program** | In the Library, select the game, then **⋯ → Show Game Folder**. Find the `.exe` that starts the game (below). | `Lethal Company.exe` |

Finding the main program:

- **Unity games** have `Game Name.exe` next to a `Game Name_Data` folder.
- **Unreal Engine games** keep it deeper: `ProjectName/Binaries/Win64/ProjectName-Win64-Shipping.exe`. Write the whole path from the game folder, for example `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe`.
- Skip launchers, installers, and anything with `setup`, `redist` or `crash` in its name.
- **Copy the name exactly**, spaces and capitals included, and keep the `.exe`. Finder hides `.exe` by default; to see it, choose **Finder → Settings → Advanced → Show all filename extensions**.

## 3. Write the profile

**Three rules for this kind of file (JSON):**

- Use straight quotes `"`, never curly ones `“ ”`.
- Put a comma after every item except the last one in a `{ }` block.
- Write numbers without quotes: `1966720`, not `"1966720"`.

**Make the file:**

1. In MacWin, choose **Help → Open My Profiles Folder**. (It's `~/Library/Application Support/MacWin/profiles`; Finder hides `~/Library`, so use the menu.)
2. Open **TextEdit**. Choose **Format → Make Plain Text**, and turn off **Edit → Substitutions → Smart Quotes**.
3. Paste this:

```json
{
  "id": "YOUR-GAME-ID",
  "name": "YOUR GAME NAME",
  "steam_app_ids": { "game": 123456 },
  "platform_status": { "native_macos": false, "listed_windows_requirement": "Windows 10 64-bit" },
  "compatibility": { "preferred_backend": "sikarugir", "graphics": ["d3dmetal"] },
  "status": { "rating": "experimental", "tested_on": "YYYY-MM-DD", "hardware": "YOUR MAC CHIP" },
  "launch": {
    "steam_required": true,
    "default_executable": "YOUR PROGRAM.exe",
    "renderer": "d3dmetal"
  }
}
```

4. Replace these six values, keeping the quotes around everything except the app ID:

| Replace | With | Example |
| --- | --- | --- |
| `YOUR-GAME-ID` | A short id: lowercase letters, numbers and hyphens only. Use hyphens for spaces and drop other punctuation. | `lethal-company`; R.E.P.O. becomes `repo` |
| `YOUR GAME NAME` | The game's name | `Lethal Company` |
| `123456` | The Steam app ID, **no quotes** | `1966720` |
| `YYYY-MM-DD` | Today's date, year-month-day | `2026-12-03` |
| `YOUR MAC CHIP` | Apple menu → About This Mac → Chip | `Apple M2 Pro` |
| `YOUR PROGRAM.exe` | The main program from step 2, exactly | `Lethal Company.exe` |

5. **File → Save** into the folder that opened in step 1. Name it **your id plus `.json`**, for example `lethal-company.json`. If TextEdit offers to add `.txt`, untick that option, and if macOS asks, choose **Use .json**.

**Check it worked:** within a few seconds, the game in MacWin's Library changes from **Untested** to **Experimental**.

- **MacWin shows "Couldn't load lethal-company.json"** at the top of the Library: it says what's wrong and on which line, such as a missing comma, curly quotes or a misspelling. Fix that line, save, and the message goes away.
- **Still says Untested, with no message?** The file probably ended up as `lethal-company.json.txt`. Select it in Finder, choose **File → Get Info**, and fix the name. Also check the app ID matches the store link.

Prefer Terminal? This checks a file and explains any mistake:

```sh
/Applications/MacWin.app/Contents/Helpers/macwin profile check ~/Library/Application\ Support/MacWin/profiles/lethal-company.json
```

## 4. Test it

Click **Play**. MacWin now starts the game's own program with D3DMetal, Apple's Direct3D translation, which is what most games need. Play for at least 10 minutes: menus, gameplay, sound, controls, and online with friends if the game has it.

| If you see | Change |
| --- | --- |
| It plays | Nothing. Go to step 5. |
| "Failed to initialize graphics", or a black screen | First check `default_executable` is exactly right. Then change `"d3dmetal"` in the `renderer` line to `"dxmt"`, and if that fails, to `"dxvk"`. |
| A launcher or "install prerequisites" window | Point `default_executable` at the real game program, past the launcher. |
| The camera spins, or the mouse feels wrong | Switch the game to **fullscreen** in its own settings. |
| Graphics still fail on a Unity game | Add an `arguments` line (complete example below). For Unreal games, try `"-dx11"` or `"-d3d12"`. |
| It starts, then quits after a few seconds | Let Steam start it instead: delete the `default_executable` line (complete example below). |

Adding `arguments`, with the commas in the right places:

```json
  "launch": {
    "steam_required": true,
    "default_executable": "Lethal Company.exe",
    "arguments": ["-force-d3d11"],
    "renderer": "d3dmetal"
  }
```

Without `default_executable`:

```json
  "launch": {
    "steam_required": true,
    "renderer": "d3dmetal"
  }
```

Save after each change; MacWin picks it up in a few seconds. Then click **Play** again.

Some games need a file changed, such as a setting turned off. MacWin can do that and undo it; see [fixes in the profile reference](profile-schema.md#fixes).

**Optional, for certainty about graphics:** this runs the game for 45 seconds and reports which graphics layer loaded (use your own id):

```sh
/Applications/MacWin.app/Contents/Helpers/macwin diagnose lethal-company
```

## 5. Rate it honestly

Open your file again and change `"experimental"` in the `status` line to one of these, written exactly, in lowercase:

- `works`: you played properly and it was fine.
- `tweaks-required`: it works, but players need to know something. Add a note above the `launch` line; MacWin shows it under the game's rating. For example:
  ```json
    "risk_notes": ["Play in fullscreen: in a window, the camera can spin."],
  ```
- `experimental`: it starts, but you didn't play enough to say.
- `broken`: it doesn't work yet. Still worth sharing.

## 6. Share it

Pick whichever is easier:

- **No GitHub experience:** open a [game profile issue](https://github.com/Framor81/MacWin/issues/new?template=game_profile.yml) and paste your file into it.
- **Pull request in the browser:** open the [`profiles`](https://github.com/Framor81/MacWin/tree/main/profiles) folder on GitHub, click **Add file → Create new file**, name it after your id (`lethal-company.json`), paste your file, and click **Commit changes…** (sometimes labeled **Propose changes**). GitHub makes your own copy of the project (a fork) and then shows **Create pull request**; click it.

Include your Mac, macOS version and how far you played. Only share games you own, and never include account names, personal paths (anything with `/Users/yourname`) or game files.

## Good to know

- **Undo:** delete your file from the profiles folder, and the game goes back to Untested.
- **Change a supported game:** a file of yours with the same `id` as a built-in game (see the [`profiles`](https://github.com/Framor81/MacWin/tree/main/profiles) folder) replaces it on your Mac. Great for testing a fix.
- **Real examples:** every supported game's profile is in the [`profiles`](https://github.com/Framor81/MacWin/tree/main/profiles) folder. [peak.json](../profiles/peak.json) is a simple Unity one; [meccha-chameleon.json](../profiles/meccha-chameleon.json) shows an Unreal program path and arguments.
- **Stuck?** Ask in [Discussions](https://github.com/Framor81/MacWin/discussions), or [file a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml) marked "Doesn't start" with what you tried. That helps too.
- **Every field** a profile can use is in the [profile reference](profile-schema.md).
