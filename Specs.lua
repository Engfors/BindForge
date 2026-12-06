-- Specs: match the class and spec names in a Bind Forge profile to WoW spec IDs.
local _, ns = ...

-- English names, so a profile resolves the same on any client language.
local SPEC_IDS = {
	DEATHKNIGHT = { blood = 250, frost = 251, unholy = 252 },
	DEMONHUNTER = { havoc = 577, vengeance = 581, devourer = 1480 },
	DRUID = { balance = 102, feral = 103, guardian = 104, restoration = 105 },
	EVOKER = { devastation = 1467, preservation = 1468, augmentation = 1473 },
	HUNTER = { ["beast mastery"] = 253, marksmanship = 254, survival = 255 },
	MAGE = { arcane = 62, fire = 63, frost = 64 },
	MONK = { brewmaster = 268, windwalker = 269, mistweaver = 270 },
	PALADIN = { holy = 65, protection = 66, retribution = 70 },
	PRIEST = { discipline = 256, holy = 257, shadow = 258 },
	ROGUE = { assassination = 259, outlaw = 260, subtlety = 261 },
	SHAMAN = { elemental = 262, enhancement = 263, restoration = 264 },
	WARLOCK = { affliction = 265, demonology = 266, destruction = 267 },
	WARRIOR = { arms = 71, fury = 72, protection = 73 },
}

local function ClassToken(className)
	return (className or ""):upper():gsub("[%s_%-]", ""), nil
end

-- Spec ID for a class and spec name, or nil. Falls back to the client's own
-- (localized) spec names for specs added after this table was written.
function ns.ResolveSpecID(className, specName)
	local token = ClassToken(className)
	local spec = strtrim(specName or ""):lower()
	local byClass = SPEC_IDS[token]
	if byClass and byClass[spec] then return byClass[spec] end

	for classID = 1, GetNumClasses() do
		local _, classFile = GetClassInfo(classID)
		if classFile == token then
			for i = 1, GetNumSpecializationsForClassID(classID) do
				local id, name = GetSpecializationInfoForClassID(classID, i)
				if name and name:lower() == spec then return id end
			end
		end
	end
	return nil
end

-- The player's current spec: specID, spec name, class name, class file.
function ns.UpdateSpec()
	local index = GetSpecialization()
	local specID, specName
	if index then specID, specName = GetSpecializationInfo(index) end
	local className, classFile = UnitClass("player")
	ns.spec = { id = specID, name = specName, className = className, classFile = classFile }
	return ns.spec
end

function ns.CurrentSpecID()
	return (ns.spec or ns.UpdateSpec()).id
end
