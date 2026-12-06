# BindForge

Retail World of Warcraft companion addon for the [Bind Forge](https://github.com/Engfors/bind-forge-hero) keybind planner.

- **Web app → game:** paste the string from Bind Forge's *Export for WoW* tab, check the preview, and apply your binds for the spec you're in. BindForge re-applies them when you change spec.
- **Game → web app:** *Export spells* gives a string with your current spec's spells, talents, Assisted Combat rotation and Cooldown Manager groups, plus how often you've cast each spell, so the web app can show what changed.

## Use

1. In Bind Forge, open **Share → Export for WoW** and copy the string (it starts with `BFW1:`).
2. In game, type `/bindforge` (or click BindForge in the addon compartment), paste, and press **Import**.
3. The preview shows every key for a spec: new, already bound, or what it replaces. Spells that don't exist and macros you don't have are skipped; spells your spec doesn't know yet are applied with a warning. Use `<` and `>` to look at other specs.
4. Press **Apply to current spec**. With **Apply automatically when I change spec** on, switching spec applies that spec's binds.
5. **Undo** puts every key back the way it was before BindForge touched it, except keys you've rebound by hand since.

| Command | What it does |
| --- | --- |
| `/bindforge` | Open or close the window |
| `/bindforge apply` | Apply binds for your current spec |
| `/bindforge undo` | Put back what BindForge replaced |
| `/bindforge spells` | Show the spell snapshot string (`/bindforge export` works too) |
| `/bindforge auto on\|off` | Apply on spec change |
| `/bindforge status` | What is imported and applied |
| `/bindforge resetcasts` | Clear cast counts for your current spec |

## How binds are applied

- Spells, macros and items are bound directly to the key (`SPELL Judgment`, `MACRO Mount`), not through an action bar button. If a key was bound to an action bar slot before, that slot no longer shows the key.
- Binds are saved as **character-specific keybindings**, so your account-wide binds stay as they are.
- Binding only happens out of combat. If you're in combat, BindForge waits until combat ends.
- Specs are matched by class and spec name (English, as Bind Forge writes them), so it works on any client language.

## Strings

Both strings are JSON, zlib-compressed, then base64, read and written with `C_EncodingUtil` (no libraries).

- `BFW1:` profile from the web app: `{ format = "bindforge-wow", version = 1, game = "retail", createdAt, specs = { [id] = { className, specName, binds = { { key, type, value } } } } }`. `type` is `spell`, `macro`, `item`, `click` or `command`; `key` is a WoW binding string such as `ALT-CTRL-SHIFT-X`.
- `BFS1:` spell snapshot for the web app: `{ format = "bindforge-spells", version = 1, game, build, createdAt, classFile, className, specId, specName, heroTree, spells = { { id, name, passive, source } }, assisted = { spellID }, cooldownManager = { essential, utility, trackedBuff, trackedBar }, casts = { ["spellID"] = n }, castsSince }`. `source` is `general`, `class`, `spec`, `talent` or `hero`.

## Development

- `luacheck .` lints the addon (`.luacheckrc` lists the WoW globals it uses).
- `lua5.1 spec/smoke.lua` loads the addon against a stubbed WoW API and runs import, apply, spec switch, undo and spell export.
- Tags (`v*` or numeric) build a release with the BigWigs packager. The `.toc` version comes from the tag.

## License

MIT
