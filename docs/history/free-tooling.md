# Free Tooling

> Historical design note from before MacWin became a Mac app (0.2.0). The current design is in [architecture.md](../architecture.md).

This project has a strict no-payment rule.

## Required Free Tools

### Wine

Wine is the compatibility layer. It translates Windows API calls instead of running a full Windows VM.

Wine is the compatibility foundation. Sikarugir supplies its own engine, so a separate Wine Stable installation is optional and is only needed for the standalone fallback. It may trigger macOS Gatekeeper warnings.

Install path:

```sh
brew install --cask wine-stable
```

### Sikarugir

Sikarugir is the default free wrapper path for this alpha's Isaac setup. It creates Wineskin-style wrapper apps and supplies a Wine engine. A standalone Wine path remains available as a fallback.

Install path:

```sh
brew trust Sikarugir-App/sikarugir
brew install --cask Sikarugir-App/sikarugir/sikarugir
```

### Rosetta 2

Rosetta is required on Apple Silicon when x86_64 Windows code is involved.

Install path:

```sh
/usr/sbin/softwareupdate --install-rosetta --agree-to-license
```

## Optional Free Tools

### Winetricks

Winetricks can install runtime components and apply per-game Wine fixes.

Install path:

```sh
brew install winetricks
```

## Tools We Exclude

- Paid compatibility products.
- Paid VM workflows.
- Paid cloud game streaming.
- Paid APIs.
- Paid installer services.

## SteamCMD Position

SteamCMD is not the default path for this project. It can be useful for servers or some app depots, but many paid Steam client games need the normal Steam client, account login, Steamworks, and ownership checks.

The default path remains Windows Steam inside a free Wine-based prefix.

## References

- WineHQ: https://www.winehq.org/
- Sikarugir: https://github.com/Sikarugir-App/Sikarugir
- Winetricks: https://github.com/Winetricks/winetricks
- Homebrew Cask: https://github.com/Homebrew/homebrew-cask/blob/main/USAGE.md
- SteamCMD: https://developer.valvesoftware.com/wiki/SteamCMD
