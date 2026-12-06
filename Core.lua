-- BindForge: companion addon for the Bind Forge web planner (retail).
-- Core: saved variables, messages, slash command and events.
local ADDON, ns = ...

ns.name = ADDON
ns.COLOR = "ff4fc3f7"

function ns.Print(fmt, ...)
	local msg = select("#", ...) > 0 and fmt:format(...) or fmt
	print(("|c%sBindForge|r: %s"):format(ns.COLOR, msg))
end

-- Account-wide: the imported profile and options.
-- Per character: what BindForge changed, so it can be undone, and cast counts.
local function InitDB()
	BindForgeDB = BindForgeDB or {}
	local db = BindForgeDB
	if db.autoApply == nil then db.autoApply = true end
	ns.db = db

	BindForgeCharDB = BindForgeCharDB or {}
	local char = BindForgeCharDB
	char.backup = char.backup or {}   -- [key] = binding before BindForge ("" = none)
	char.applied = char.applied or {} -- [key] = binding BindForge set
	char.casts = char.casts or {}     -- [specID] = { since = iso, counts = { [spellID] = n } }
	ns.char = char
end

local HELP = {
	"/bindforge - open the window",
	"/bindforge apply - apply the imported binds for your current spec",
	"/bindforge undo - put back the binds BindForge replaced",
	"/bindforge spells - spell snapshot string for the web app (also: export)",
	"/bindforge auto on|off - apply automatically when you change spec",
	"/bindforge status - what is imported and applied",
	"/bindforge resetcasts - clear cast counts for your current spec",
}

local function Slash(msg)
	local cmd, arg = strsplit(" ", strtrim(msg or ""):lower(), 2)
	if cmd == "" then
		ns.ToggleWindow()
	elseif cmd == "apply" then
		ns.ApplyCurrentSpec(true)
	elseif cmd == "undo" then
		ns.Undo(true)
	elseif cmd == "export" or cmd == "spells" then
		ns.ShowWindow()
		ns.ShowSpellExport()
	elseif cmd == "auto" then
		if arg == "on" or arg == "off" then
			ns.db.autoApply = arg == "on"
			ns.RefreshWindow()
		end
		ns.Print("Apply on spec change is %s.", ns.db.autoApply and "on" or "off")
	elseif cmd == "status" then
		ns.PrintStatus()
	elseif cmd == "resetcasts" then
		ns.ResetCasts()
	else
		for _, line in ipairs(HELP) do ns.Print(line) end
	end
end

SLASH_BINDFORGE1 = "/bindforge"
SLASH_BINDFORGE2 = "/bforge"
SlashCmdList.BINDFORGE = Slash

function BindForge_OnCompartmentClick()
	ns.ToggleWindow()
end

function BindForge_OnCompartmentEnter(_, button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText("BindForge")
	GameTooltip:AddLine("Import keybinds from Bind Forge and export your spells.", 1, 1, 1, true)
	GameTooltip:Show()
end

function BindForge_OnCompartmentLeave()
	GameTooltip:Hide()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == ADDON then InitDB() end
	elseif event == "PLAYER_LOGIN" then
		ns.UpdateSpec()
		ns.StartCastTracking()
		-- Spell and macro data are ready a moment after login.
		C_Timer.After(2, function() ns.AutoApply("login") end)
	elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
		ns.UpdateSpec()
		-- The new spec's spells arrive just after this event.
		C_Timer.After(1, function()
			ns.AutoApply("spec")
			ns.RefreshWindow()
		end)
	elseif event == "PLAYER_REGEN_ENABLED" then
		ns.RunPending()
	end
end)
