# Contributing

New here? The easiest ways to help:

- **Add a game you own:** [Add a game](docs/add-a-game.md) walks you through it in a few minutes, with no coding or file editing.
- **Test a game you own** and [file a compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml), working or not.
- **Pick up a [good first issue](https://github.com/Framor81/MacWin/issues?q=is%3Aopen+label%3A%22good+first+issue%22).**
- **Ask or share in [Discussions](https://github.com/Framor81/MacWin/discussions).**

Please follow the [code of conduct](CODE_OF_CONDUCT.md). Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## Building

MacWin is a small Swift package with no third-party dependencies. You need an Apple Silicon Mac and Xcode or its Command Line Tools (Swift 6).

```sh
swift test        # run the tests
make app          # build dist/MacWin.app and its zip, then check the zip
make run          # build and open the app
```

| Folder | What's there |
| --- | --- |
| `Sources/MacWinKit` | Everything the app and CLI share: profiles, Steam library, prefixes, launch, sign-in, fixes, setup |
| `Sources/MacWinApp` | The SwiftUI app |
| `Sources/macwin` | The `macwin` command-line tool |
| `profiles` | One JSON file per supported game |
| `tests/MacWinKitTests` | Tests, using Swift Testing |

## Adding a game

Adding a game needs no coding: choose its settings in MacWin's **Game Settings**, then click **Share…** to send them as a prefilled issue. Follow [Add a game](docs/add-a-game.md). Every field is in the [profile reference](docs/profile-schema.md).

## Rules

- Keep the core in `MacWinKit`, so the app and the CLI behave the same.
- Add a test for each behavior you add or fix.
- Never commit account data, Steam credentials, game files, wrappers, prefixes or proprietary DLLs.
- MacWin never strips quarantine, never disables Gatekeeper and never handles Steam passwords. Keep it that way.

## Releasing

1. `make app`, then open `dist/MacWin.app` and play a game.
2. Push and wait for CI, which tests, builds the app and checks the zip.
3. Tag the commit and publish `dist/MacWin-<version>.zip` and `dist/SHA256SUMS` with the notes in `docs/releases`.
