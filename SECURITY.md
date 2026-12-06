# Security

MacWin starts programs on your Mac, so security reports matter.

## Reporting a problem

Please report security issues privately through [GitHub's private vulnerability reporting](https://github.com/Framor81/MacWin/security/advisories/new), not in a public issue. You should get a reply within a week. Include the version (shown in MacWin's About page), what an attacker could do, and how to reproduce it.

## What MacWin promises

- It never asks for, stores or sees your Steam password. You sign in in Steam's own window.
- It goes online only to download Sikarugir's template and Wine engine from Sikarugir's GitHub releases and Steam's installer from Valve during setup, and to check GitHub's latest MacWin release when you click Check for Updates. Every download is checked: Sikarugir's files and MacWin updates against GitHub's SHA-256, Steam's installer as a Windows installer, updates also as a validly signed MacWin.
- It never removes macOS quarantine or disables Gatekeeper.
- It changes game files only through a profile's fixes, after backing them up, and each fix can be undone.

A way around any of these is a security issue.

## Supported versions

Only the [latest release](https://github.com/Framor81/MacWin/releases/latest) gets fixes.
