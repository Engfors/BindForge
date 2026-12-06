-- Smoke test: loads the addon with a stubbed WoW API and runs import,
-- preview, placing actions, auto-update, undo, legacy binding cleanup and
-- spell export.
-- Run from the repo root: lua5.1 spec/smoke.lua
local failures = 0
local function check(cond, msg)
	if not cond then
		failures = failures + 1
		print("FAIL: " .. msg)
	end
end

-- Stub API --------------------------------------------------------------
local bindings = {
	["1"] = "MULTIACTIONBAR1BUTTON9", ["SHIFT-1"] = "MULTIACTIONBAR1BUTTON5", ["2"] = "MULTIACTIONBAR1BUTTON10",
	["3"] = "MULTIACTIONBAR4BUTTON9", ["4"] = "ACTIONBUTTON4", ["5"] = "", ["6"] = "CLICK MyBarButton:LeftButton",
	["7"] = "TOGGLEAUTORUN", ["8"] = "MULTIACTIONBAR2BUTTON1",
}
local saved
local slots = { [69] = { "spell", 1 }, [4] = { "macro", 9 } } -- action bar contents, per test spec
local cursor
_G.MyBarButton = { action = 150 }
local blobs = {} -- C_EncodingUtil stand-in: strings are handles to tables
local specIndex = 3
local spells = { ["Judgment"] = 20271, ["Crusader Strike"] = 35395, ["Word of Glory"] = 85673 }

local function frame()
	local f = {}
	setmetatable(f, { __index = function() return function() return f end end })
	return f
end

_G.Enum = { CompressionMethod = { Zlib = 1 }, SpellBookSpellBank = { Player = 0 },
	SpellBookItemType = { Spell = 1, Flyout = 4 }, CooldownViewerCategory = { Essential = 0, Utility = 1, TrackedBuff = 2, TrackedBar = 3 } }
_G.C_EncodingUtil = {
	SerializeJSON = function(t) blobs[#blobs + 1] = t; return "json" .. #blobs end,
	CompressString = function(s) return s end,
	EncodeBase64 = function(s) return s end,
	DecodeBase64 = function(s) return s end,
	DecompressString = function(s) return s end,
	DeserializeJSON = function(s)
		local t = blobs[tonumber(s:match("^json(%d+)$") or "")]
		if not t then error("bad json") end
		return t
	end,
}
_G.C_Spell = {
	GetSpellInfo = function(name) local id = spells[name]; return id and { spellID = id, name = name } end,
	GetSpellName = function(id)
		for name, sid in pairs(spells) do if sid == id then return name end end
		return "Spell" .. id
	end,
	IsSpellPassive = function() return false end,
}
_G.C_SpellBook = {
	GetNumSpellBookSkillLines = function() return 2 end,
	GetSpellBookSkillLineInfo = function(i)
		return { itemIndexOffset = (i - 1) * 2, numSpellBookItems = 2, specID = i == 2 and 70 or nil }
	end,
	GetSpellBookItemInfo = function(slot) return { itemType = 1, spellID = 1000 + slot, name = "S" .. slot, isPassive = slot == 4 } end,
}
_G.C_AssistedCombat = { GetRotationSpells = function() return { 20271, 35395 } end }
_G.C_CooldownViewer = {
	GetCooldownViewerCategorySet = function(cat) return cat == 0 and { 7 } or {} end,
	GetCooldownViewerCooldownInfo = function() return { spellID = 31884 } end,
}
_G.C_Timer = { After = function(_, fn) fn() end }
_G.IsPlayerSpell = function(id) return id ~= 85673 end
_G.GetMacroIndexByName = function(name) return name == "Mount" and 1 or 0 end
_G.GetBindingAction = function(key) return bindings[key] or "" end
_G.SetBinding = function(key, action) bindings[key] = action or ""; return true end
_G.SaveBindings = function(set) saved = set end
_G.GetCurrentBindingSet = function() return 2 end
_G.GetActionInfo = function(slot) local a = slots[slot]; if a then return a[1], a[2] end end
_G.C_Spell.PickupSpell = function(id) cursor = { "spell", id } end
_G.C_Item = {
	PickupItem = function(id) cursor = { "item", id } end,
	GetItemInfoInstant = function(name) return name == "Hearthstone" and 6948 or nil end,
	GetItemNameByID = function() return "Hearthstone" end,
}
_G.PickupMacro = function(i) cursor = { "macro", i } end
_G.PickupAction = function(slot) cursor = slots[slot]; slots[slot] = nil end
_G.PlaceAction = function(slot) local old = slots[slot]; slots[slot] = cursor; cursor = old end
_G.ClearCursor = function() cursor = nil end
_G.GetCursorInfo = function() return cursor and cursor[1] end
_G.GetMacroInfo = function(i) return "Macro" .. i end
_G.InCombatLockdown = function() return false end
_G.GetSpecialization = function() return specIndex end
_G.GetSpecializationInfo = function(i) return ({ [1] = 65, [3] = 70 })[i], ({ [1] = "Holy", [3] = "Retribution" })[i] end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.GetNumClasses = function() return 0 end
_G.GetBuildInfo = function() return "12.0.7" end
_G.CreateFrame = frame
_G.strsplit = function(sep, s, n)
	local out, start = {}, 1
	while true do
		if n and #out == n - 1 then out[#out + 1] = s:sub(start); break end
		local i = s:find(sep, start, true)
		if not i then out[#out + 1] = s:sub(start); break end
		out[#out + 1] = s:sub(start, i - 1)
		start = i + 1
	end
	return unpack(out)
end
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.time = os.time
_G.date = os.date
_G.SlashCmdList = {}
_G.UISpecialFrames = {}
local printed = {}
_G.print = function(s) printed[#printed + 1] = s end

-- Load ------------------------------------------------------------------
local ns = {}
for _, file in ipairs({ "Core.lua", "Specs.lua", "Codec.lua", "ActionBars.lua", "Spells.lua", "UI.lua" }) do
	assert(loadfile(file))("BindForge", ns)
end
BindForgeDB, BindForgeCharDB = nil, nil
-- ADDON_LOADED / PLAYER_LOGIN equivalents
ns.db, ns.char = nil, nil
do
	BindForgeDB = {}
	BindForgeCharDB = {}
end
-- InitDB is local to Core; reproduce its defaults through the slash-free path.
BindForgeDB.autoApply = true
BindForgeCharDB.slots, BindForgeCharDB.appliedProfile, BindForgeCharDB.casts = {}, {}, {}
ns.db, ns.char = BindForgeDB, BindForgeCharDB
ns.UpdateSpec()

-- Tests -----------------------------------------------------------------
local payload = {
	format = "bindforge-wow", version = 1, game = "retail", createdAt = "2026-12-06T20:00:00Z",
	specs = {
		["paladin-ret"] = { className = "Paladin", specName = "Retribution", binds = {
			{ key = "1", type = "spell", value = "Judgment" },
			{ key = "SHIFT-1", type = "spell", value = "Crusader Strike" },
			{ key = "2", type = "spell", value = "Not A Spell" },
			{ key = "3", type = "macro", value = "Mount" },
			{ key = "4", type = "item", value = "Hearthstone" },
			{ key = "5", type = "spell", value = "Judgment" },
			{ key = "6", type = "spell", value = "Crusader Strike" },
			{ key = "7", type = "spell", value = "Judgment" },
			{ key = "8", type = "click", value = "GPTotemsCall" },
			{ key = "", type = "spell", value = "x" },
		} },
		["paladin-holy"] = { className = "Paladin", specName = "Holy", binds = {
			{ key = "1", type = "spell", value = "Word of Glory" },
			{ key = "3", type = "spell", value = "Judgment" },
		} },
		["nobody-x"] = { className = "Nobody", specName = "X", binds = {} },
	},
}
local str = assert(ns.Encode(ns.WOW_PREFIX, payload))
check(str:sub(1, 5) == "BFW1:", "encode prefix")

check(select(2, ns.DecodeProfile("BF1:abc")):find("web profile"), "rejects web string")
check(select(2, ns.DecodeProfile("hello")):find("not a BindForge"), "rejects junk")
check(select(2, ns.DecodeProfile("BFW1:zzz")):find("could not be read"), "rejects bad body")
payload.version = 2
local newer = assert(ns.Encode(ns.WOW_PREFIX, payload))
check(select(2, ns.DecodeProfile(newer)):find("newer"), "rejects newer version")
payload.version = 1

local profile = assert(ns.DecodeProfile("  " .. str .. "\n"))
check(#profile.specs == 3, "three specs")
check(profile.skipped == 1, "one bad bind skipped")
ns.db.profile = profile
check(ns.ProfileSpec(70) and ns.ProfileSpec(70).specName == "Retribution", "ret resolves to 70")
check(ns.ProfileSpec(65) ~= nil, "holy resolves to 65")

local plan = ns.Plan(ns.ProfileSpec(70))
check(plan[1].slot == 69 and plan[1].status == "replace", "1 -> bar 2 #9 (slot 69), replaces")
check(plan[2].slot == 65 and plan[2].status == "new", "SHIFT-1 -> slot 65, empty")
check(plan[3].problem == "error", "unknown spell is an error")
check(plan[4].slot == 45 and plan[4].want.type == "macro", "3 -> bar 5 #9 (slot 45), macro")
check(plan[5].slot == 4 and plan[5].want.id == 6948 and plan[5].status == "replace", "4 -> main bar slot 4, item")
check(plan[6].problem == "error" and plan[6].message:find("not bound"), "unbound key is skipped")
check(plan[7].slot == 150, "CLICK binding uses the button's action slot")
check(plan[8].problem == "error" and plan[8].message:find("TOGGLEAUTORUN"), "non-button binding is skipped")
check(plan[9].problem == "error", "click action can't go on a bar")

local before = {}
for k, v in pairs(bindings) do before[k] = v end
ns.ApplyCurrentSpec(true)
check(slots[69][1] == "spell" and slots[69][2] == 20271, "Judgment placed in slot 69")
check(slots[65][2] == 35395, "Crusader Strike placed in slot 65")
check(slots[45][1] == "macro", "macro placed")
check(slots[4][1] == "item" and slots[4][2] == 6948, "item placed")
check(slots[150][2] == 35395, "placed via CLICK button")
check(cursor == nil, "cursor left empty")
local same = true
for k, v in pairs(before) do if bindings[k] ~= v then same = false end end
check(same and saved == nil, "keybindings untouched")
check(ns.char.slots[70][69].id == 1 and ns.char.slots[70][65].type == "", "backup of old slots")

-- Re-plan: everything placed is now "same".
check(ns.Plan(ns.ProfileSpec(70))[1].status == "same", "same after apply")

-- Holy was never applied by hand, so a spec switch doesn't touch it.
specIndex = 1
ns.UpdateSpec()
slots = {}
ns.AutoApply()
check(next(slots) == nil, "unapplied spec is left alone")
ns.ApplyCurrentSpec(true)
check(slots[69][2] == 85673, "holy applied by hand")

-- A newer import updates applied specs on the next spec change or login.
payload.createdAt = "2026-12-07T10:00:00Z"
payload.specs["paladin-holy"].binds[1].value = "Judgment"
ns.db.profile = assert(ns.DecodeProfile(assert(ns.Encode(ns.WOW_PREFIX, payload))))
ns.AutoApply()
check(slots[69][2] == 20271, "newer import re-applied")
slots[69] = { "spell", 1 }
ns.AutoApply()
check(slots[69][2] == 1, "same import isn't re-applied")

-- Undo restores this spec's slots, including emptying ones that were empty.
ns.Undo(true)
check(slots[69] == nil and slots[45] == nil, "undo empties slots that were empty")
check(ns.char.slots[65] == nil and not ns.CanUndo(), "undo clears this spec's state")

-- Combat queues.
_G.InCombatLockdown = function() return true end
ns.ApplyCurrentSpec(true)
check(slots[69] == nil, "nothing placed in combat")
_G.InCombatLockdown = function() return false end
ns.RunPending()
check(slots[69][2] == 20271, "placed after combat")

-- Keys rebound by the first version are put back once.
bindings["F"] = "SPELL Judgment"
ns.char.applied = { F = "SPELL Judgment", G = "SPELL Gone" }
ns.char.backup = { F = "MULTIACTIONBAR4BUTTON12", G = "" }
ns.UndoLegacyBindings()
check(bindings["F"] == "MULTIACTIONBAR4BUTTON12", "legacy rebind restored")
check(ns.char.applied == nil, "legacy state cleared")

-- Spell export.
specIndex = 3
ns.UpdateSpec()
local spellStr = assert(ns.ExportSpells())
check(spellStr:sub(1, 5) == "BFS1:", "spell prefix")
local snap = blobs[#blobs]
check(snap.format == "bindforge-spells" and snap.specId == 70 and snap.classFile == "PALADIN", "snapshot header")
check(#snap.spells == 4 and snap.spells[3].source == "spec" and snap.spells[1].source == "general", "spellbook sources")
check(snap.spells[4].passive == true, "passive flag")
check(#snap.assisted == 2 and snap.cooldownManager.essential[1] == 31884, "assisted and cooldown manager")

if failures > 0 then
	for _, line in ipairs(printed) do io.stderr:write(line, "\n") end
	os.exit(1)
end
print = io.write
io.write("smoke: all checks passed\n")
