# BindForge

Retail World of Warcraft companion addon for the [Bind Forge](https://github.com/Engfors/bind-forge-hero) keybind planner.

- **Web app → game:** paste the string from Bind Forge's *Export for WoW* tab, check the preview, and BindForge puts each spell, macro or item on the action button its key already presses. Your keybindings are never changed: the key in Bind Forge (a keyboard key or an Azeron key) just says which button the spell belongs on.
- **Game → web app:** *Export spells* gives a string with your current spec's spells, talents, Assisted Combat rotation and Cooldown Manager groups, plus how often you've cast each spell, so the web app can show what changed.

## Use

1. In Bind Forge, open **Share → Export for WoW** and copy the string (it starts with `BFW1:`).
2. In game, type `/bindforge` (or click BindForge in the addon compartment), paste, and press **Import**.
3. The preview shows, for each key, which action button it presses and what will happen: empty slot, already there, or what it replaces. Spells that don't exist, missing macros and items, and keys that aren't bound to an action button are skipped. Spells your spec doesn't know yet are placed with a warning. Use `<` and `>` to look at other specs.
4. Press **Apply to current spec**. The game keeps action bars per spec, so do this once in each spec. After that, with **Keep applied specs up to date** on, a newer import is applied to those specs automatically on login or spec change.
5. **Undo** puts the buttons BindForge changed in your current spec back the way they were.

| Command | What it does |
| --- | --- |
| `/bindforge` | Open or close the window |
| `/bindforge apply` | Fill the action buttons for your current spec |
| `/bindforge undo` | Put back the buttons BindForge changed in this spec |
| `/bindforge spells` | Show the spell snapshot string (`/bindforge export` works too) |
| `/bindforge auto on\|off` | Keep applied specs up to date with a new import |
| `/bindforge status` | What is imported and applied |
| `/bindforge resetcasts` | Clear cast counts for your current spec |

## How actions are placed

- For each key, BindForge reads what the key is bound to. `MULTIACTIONBAR1BUTTON9` is Action Bar 2 button 9, `ACTIONBUTTON4` is the main bar button 4 (on the page it shows right now, so stances and forms count), and a `CLICK` binding to an action button uses that button's slot. That slot gets the spell, macro or item.
- Keys bound to something else (a radial, `INTERACTTARGET`, nothing) are skipped and listed in the preview. Bind the key to an action button in the game's Key Bindings first.
- `click` and `command` actions from Bind Forge can't go on an action bar and are skipped.
- Only out of combat. If you're in combat, BindForge waits until combat ends.
- The first BindForge version rebound keys instead. If it did that on a character, those keys are put back once at login.
- Specs are matched by class and spec name (English, as Bind Forge writes them), so it works on any client language.

## Strings

Both strings are JSON, zlib-compressed, then base64, read and written with `C_EncodingUtil` (no libraries).

- `BFW1:` profile from the web app: `{ format = "bindforge-wow", version = 1, game = "retail", createdAt, specs = { [id] = { className, specName, binds = { { key, type, value } } } } }`. `type` is `spell`, `macro`, `item`, `click` or `command`; `key` is a WoW binding string such as `ALT-CTRL-SHIFT-X`.
- `BFS1:` spell snapshot for the web app: `{ format = "bindforge-spells", version = 1, game, build, createdAt, classFile, className, specId, specName, heroTree, spells = { { id, name, passive, source } }, assisted = { spellID }, cooldownManager = { essential, utility, trackedBuff, trackedBar }, casts = { ["spellID"] = n }, castsSince }`. `source` is `general`, `class`, `spec`, `talent` or `hero`.

## Development

- `luacheck .` lints the addon (`.luacheckrc` lists the WoW globals it uses).
- `lua5.1 spec/smoke.lua` loads the addon against a stubbed WoW API and runs import, placing actions, auto-update, undo and spell export.
- Tags (`v*` or numeric) build a release with the BigWigs packager. The `.toc` version comes from the tag.

## License

MIT
