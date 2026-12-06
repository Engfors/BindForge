-- Spells: snapshot of the current spec's spells for the Bind Forge web app
-- (BFS1 string), plus per-spec cast counts to help order priorities.
local _, ns = ...

local SNAPSHOT_VERSION = 1

local function Try(fn, ...)
	if not fn then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
	return nil
end

local function IsoNow()
	return date("!%Y-%m-%dT%H:%M:%SZ")
end

local function Secret(v)
	return issecretvalue and issecretvalue(v)
end

-- Spellbook: general line, class line, active spec line. Off-spec, guild and
-- hidden lines are left out; flyouts are opened up into their known spells.
local function AddSpellbook(add)
	local lines = Try(C_SpellBook.GetNumSpellBookSkillLines) or 0
	local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
	local SPELL = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
	local FLYOUT = Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout or 4
	for line = 1, lines do
		local info = Try(C_SpellBook.GetSpellBookSkillLineInfo, line)
		if info and not info.isGuild and not info.shouldHide and not info.offSpecID then
			local source = info.specID and "spec" or (line == 1 and "general" or "class")
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = Try(C_SpellBook.GetSpellBookItemInfo, slot, bank)
				if item and item.itemType == SPELL and item.spellID then
					add(item.spellID, source, item.isPassive, item.name)
				elseif item and item.itemType == FLYOUT and GetFlyoutInfo then
					local _, _, numSlots, known = GetFlyoutInfo(item.actionID)
					if known then
						for i = 1, numSlots or 0 do
							local spellID, _, isKnown, name = GetFlyoutSlotInfo(item.actionID, i)
							if spellID and isKnown then add(spellID, source, nil, name) end
						end
					end
				end
			end
		end
	end
end

-- Talents and the active hero tree. Returns the hero tree's name.
local function AddTalents(add)
	if not C_ClassTalents or not C_Traits then return nil end
	local configID = Try(C_ClassTalents.GetActiveConfigID)
	if not configID then return nil end
	local config = Try(C_Traits.GetConfigInfo, configID)
	if not config or not config.treeIDs then return nil end

	local heroTree
	local heroID = Try(C_ClassTalents.GetActiveHeroTalentSpec)
	if heroID then
		local sub = Try(C_Traits.GetSubTreeInfo, configID, heroID)
		heroTree = sub and sub.name
	end

	for _, treeID in ipairs(config.treeIDs) do
		for _, nodeID in ipairs(Try(C_Traits.GetTreeNodes, treeID) or {}) do
			local node = Try(C_Traits.GetNodeInfo, configID, nodeID)
			local inTree = node and (not node.subTreeID or node.subTreeID == heroID)
			if inTree and (node.activeRank or 0) > 0 and node.activeEntry and node.activeEntry.entryID then
				local entry = Try(C_Traits.GetEntryInfo, configID, node.activeEntry.entryID)
				local def = entry and entry.definitionID and Try(C_Traits.GetDefinitionInfo, entry.definitionID)
				if def and def.spellID then
					add(def.spellID, node.subTreeID and "hero" or "talent")
				end
			end
		end
	end
	return heroTree
end

local CDM_CATEGORIES = {
	{ "essential", "Essential", 0 },
	{ "utility", "Utility", 1 },
	{ "trackedBuff", "TrackedBuff", 2 },
	{ "trackedBar", "TrackedBar", 3 },
}

local function CooldownManager()
	local out = {}
	for _, cat in ipairs(CDM_CATEGORIES) do
		local list = {}
		if C_CooldownViewer then
			local enum = Enum.CooldownViewerCategory and Enum.CooldownViewerCategory[cat[2]] or cat[3]
			for _, cooldownID in ipairs(Try(C_CooldownViewer.GetCooldownViewerCategorySet, enum) or {}) do
				local info = Try(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
				local spellID = info and (info.overrideSpellID or info.spellID)
				if spellID and not Secret(spellID) then list[#list + 1] = spellID end
			end
		end
		out[cat[1]] = list
	end
	return out
end

local function Assisted()
	local list = {}
	if C_AssistedCombat and C_AssistedCombat.GetRotationSpells then
		for _, spellID in ipairs(Try(C_AssistedCombat.GetRotationSpells) or {}) do
			if not Secret(spellID) then list[#list + 1] = spellID end
		end
	end
	return list
end

function ns.BuildSpellSnapshot()
	local spec = ns.UpdateSpec()
	local spells, seen = {}, {}
	local function add(spellID, source, passive, name)
		if not spellID or seen[spellID] or Secret(spellID) then return end
		seen[spellID] = true
		if passive == nil then passive = Try(C_Spell.IsSpellPassive, spellID) end
		spells[#spells + 1] = {
			id = spellID,
			name = name or Try(C_Spell.GetSpellName, spellID) or "",
			passive = passive and true or false,
			source = source,
		}
	end

	AddSpellbook(add)
	local heroTree = AddTalents(add)

	local snapshot = {
		format = "bindforge-spells",
		version = SNAPSHOT_VERSION,
		game = "retail",
		build = (GetBuildInfo()),
		createdAt = IsoNow(),
		classFile = spec.classFile,
		className = spec.className,
		specId = spec.id,
		specName = spec.name,
		heroTree = heroTree,
		spells = spells,
		assisted = Assisted(),
		cooldownManager = CooldownManager(),
	}

	local casts = spec.id and ns.char.casts[spec.id]
	if casts and next(casts.counts) then
		snapshot.casts = casts.counts
		snapshot.castsSince = casts.since
	end
	return snapshot
end

-- Returns the BFS1 string, or nil and a message.
function ns.ExportSpells()
	if InCombatLockdown() then
		return nil, "Leave combat first: some spell data can't be read in combat."
	end
	return ns.Encode(ns.SPELLS_PREFIX, ns.BuildSpellSnapshot())
end

-- Cast counts per spec, keyed by spell ID as a string (JSON object keys).
function ns.StartCastTracking()
	local frame = CreateFrame("Frame")
	frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	frame:SetScript("OnEvent", function(_, _, _, _, spellID)
		if not spellID or Secret(spellID) then return end
		local specID = ns.CurrentSpecID()
		if not specID then return end
		local casts = ns.char.casts[specID]
		if not casts then
			casts = { since = IsoNow(), counts = {} }
			ns.char.casts[specID] = casts
		end
		local key = tostring(spellID)
		casts.counts[key] = (casts.counts[key] or 0) + 1
	end)
end

function ns.ResetCasts()
	local specID = ns.CurrentSpecID()
	if specID then ns.char.casts[specID] = nil end
	ns.Print("Cast counts cleared for %s.", (ns.spec and ns.spec.name) or "this spec")
end
