# Changelog

All notable changes to BindForge are listed here. Versions follow the git tags that the release workflow builds from.

## [Unreleased]

### Added
- Import the `BFW1:` string from Bind Forge's Export for WoW tab, with a per-spec preview of which action button each key presses and what goes there.
- Apply puts each spell, macro or item on the action button its key is bound to, out of combat (queued until combat ends). Keybindings are never changed.
- Keep applied specs up to date: a newer import is applied on login or spec change to specs you have applied by hand (can be turned off).
- Undo puts back the action buttons BindForge changed in your current spec.
- Export a `BFS1:` spell snapshot for the web app (`/bindforge spells`): known spells, talents, hero tree, Assisted Combat rotation spells, Cooldown Manager categories and cast counts.
- `/bindforge` (or `/bforge`) slash command and an addon compartment entry.
- luacheck and a smoke test in CI, and BigWigs packager release workflow.

### Changed
- The first merged version rebound keys instead of filling action bars. Keys it rebound are put back once at login.
