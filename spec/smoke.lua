-- Smoke test: loads the addon with a stubbed WoW API and runs import,
-- preview, apply, spec switch, undo and spell export.
-- Run from the repo root: lua5.1 spec/smoke.lua
local failures = 0
local function check(cond, msg)
	if not cond then
		failures = failures + 1
		print("FAIL: " .. msg)
	end
end

-- Stub API --------------------------------------------------------------
local bindings = { ["1"] = "ACTIONBUTTON1", ["SHIFT-1"] = "" }
local saved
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
	GetSpellInfo = function(name) local id = spells[name]; return id and { spellID = id } end,
	GetSpellName = function(id) return "Spell" .. id end,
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
_G.SetBindingSpell = function(key, v) bindings[key] = "SPELL " .. v; return true end
_G.SetBindingMacro = function(key, v) bindings[key] = "MACRO " .. v; return true end
_G.SetBindingItem = function(key, v) bindings[key] = "ITEM " .. v; return true end
_G.SetBindingClick = function(key, b, m) bindings[key] = "CLICK " .. b .. ":" .. m; return true end
_G.SaveBindings = function(set) saved = set end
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
for _, file in ipairs({ "Core.lua", "Specs.lua", "Codec.lua", "Bindings.lua", "Spells.lua", "UI.lua" }) do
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
BindForgeCharDB.backup, BindForgeCharDB.applied, BindForgeCharDB.casts = {}, {}, {}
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
			{ key = "4", type = "click", value = "GPTotemsCall" },
			{ key = "", type = "spell", value = "x" },
		} },
		["paladin-holy"] = { className = "Paladin", specName = "Holy", binds = {
			{ key = "1", type = "spell", value = "Word of Glory" },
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
check(plan[1].status == "replace" and plan[1].current == "ACTIONBUTTON1", "plan replace")
check(plan[2].status == "new", "plan new")
check(plan[3].problem == "error", "unknown spell is an error")
check(plan[5].command == "CLICK GPTotemsCall:LeftButton", "click gets LeftButton")

ns.ApplyCurrentSpec(true)
check(bindings["1"] == "SPELL Judgment", "applied 1")
check(bindings["3"] == "MACRO Mount", "applied macro")
check(bindings["2"] == nil, "skipped unknown spell")
check(saved == 2, "saved as character bindings")
check(ns.char.backup["1"] == "ACTIONBUTTON1", "backup kept")

-- Switch to Holy: 1 is rebound, ret-only keys go back to how they were.
specIndex = 1
ns.UpdateSpec()
ns.AutoApply("spec")
check(bindings["1"] == "SPELL Word of Glory", "holy applied")
check(bindings["SHIFT-1"] == "", "ret-only key restored")
check(ns.char.backup["1"] == "ACTIONBUTTON1", "original backup survives spec switch")

-- Login with nothing changed doesn't re-apply.
bindings["1"] = "SPELL Hand-set"
ns.AutoApply("login")
check(bindings["1"] == "SPELL Hand-set", "login with same profile is a no-op")

-- Undo leaves hand-made changes alone and restores the rest.
ns.Undo(true)
check(bindings["1"] == "SPELL Hand-set", "undo keeps a hand-made bind")
check(next(ns.char.applied) == nil, "undo clears state")

-- Combat queues.
_G.InCombatLockdown = function() return true end
specIndex = 3
ns.UpdateSpec()
ns.ApplyCurrentSpec(true)
check(bindings["SHIFT-1"] == "", "nothing applied in combat")
_G.InCombatLockdown = function() return false end
ns.RunPending()
check(bindings["SHIFT-1"] == "SPELL Crusader Strike", "applied after combat")

-- Spell export.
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
