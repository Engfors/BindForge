-- luacheck config for BindForge (retail WoW, Lua 5.1)
std = "lua51"
max_line_length = false
exclude_files = { ".luacheckrc", ".github/**", "spec/**" }

-- Globals this addon defines.
globals = {
	"BindForgeDB",
	"BindForgeCharDB",
	"BindForge_OnCompartmentClick",
	"BindForge_OnCompartmentEnter",
	"BindForge_OnCompartmentLeave",
	"SLASH_BINDFORGE1",
	"SLASH_BINDFORGE2",
	"SlashCmdList",
	"UISpecialFrames",
}

-- WoW API and FrameXML globals this addon reads.
read_globals = {
	-- Lua extensions in the WoW client
	"date", "strsplit", "strtrim", "tinsert", "wipe",

	-- Namespaces
	"C_AssistedCombat", "C_ClassTalents", "C_CooldownViewer", "C_EncodingUtil", "C_Item",
	"C_Spell", "C_SpellBook", "C_Timer", "C_Traits", "Enum",

	-- Functions
	"ClearCursor", "CreateFrame", "GetActionInfo", "GetBindingAction", "GetCurrentBindingSet",
	"GetCursorInfo", "GetMacroInfo", "GetBuildInfo", "GetClassInfo",
	"GetFlyoutInfo", "GetFlyoutSlotInfo", "GetMacroIndexByName", "GetNumClasses",
	"GetNumSpecializationsForClassID", "GetSpecialization", "GetSpecializationInfo",
	"GetSpecializationInfoForClassID", "InCombatLockdown", "IsPlayerSpell",
	"PickupAction", "PickupMacro", "PlaceAction", "SaveBindings", "SetBinding", "UnitClass", "issecretvalue", "time",

	-- Frames and fonts
	"ChatFontSmall", "GameTooltip", "UIParent",

	-- Constants
	
}
