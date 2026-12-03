# Contributing

Keep the core project lightweight and understandable.

## Code Style

- Prefer the Python standard library until an external dependency clearly pays for itself.
- Keep modules small and named after their responsibility.
- Add tests for profile parsing, launch planning, diagnostics, and command generation.
- Use concise comments only when the code would otherwise be hard to reason about.

## Compatibility Notes

- Treat each game as its own profile.
- Record confirmed behavior separately from guesses.
- Keep legal boundaries explicit.
- Never commit user account data, local Steam credentials, game binaries, or generated prefixes.

## Documentation

When adding a behavior, update the closest relevant doc:

- `README.md` for user-facing commands.
- `docs/architecture.md` for system design.
- `docs/profile-schema.md` for profile fields.
- `docs/roadmap.md` for planned work.
