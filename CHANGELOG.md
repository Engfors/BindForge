# Changelog

All notable changes to BindForge are listed here. Versions follow the git tags that the release workflow builds from.

## [Unreleased]

### Added
- Import the `BFW1:` string from Bind Forge's Export for WoW tab, with a per-spec preview of what each key will do.
- Apply binds for the current spec out of combat (queued until combat ends), saved as character-specific keybindings.
- Apply automatically after a spec change or when you log in with a newer import (can be turned off).
- Undo puts back what each key was bound to before BindForge, and leaves keys you rebound by hand alone.
- Export a `BFS1:` spell snapshot for the web app: known spells, talents, hero tree, Assisted Combat rotation spells, Cooldown Manager categories and cast counts.
- `/bindforge` (or `/bforge`) slash command and an addon compartment entry.
- luacheck and a smoke test in CI, and BigWigs packager release workflow.
