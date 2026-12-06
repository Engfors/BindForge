-- ActionBars: put each imported spell, macro or item on the action button
-- its key already presses. Keybindings are never changed: the key in a
-- Bind Forge profile only says which button the action belongs on.
local _, ns = ...

-- First action slot of each MULTIACTIONBAR<n> binding (n = 1..7).
-- MULTIACTIONBAR1 is Action Bar 2 (bottom left), and so on.
local MULTIBAR_BASE = { 61, 49, 25, 37, 145, 157, 169 }
local MAX_SLOT = 180

local PickupSpell = C_Spell.PickupSpell
local PickupItem = C_Item and C_Item.PickupItem

local function ButtonSlot(button)
	if not button then return nil end
	local slot = button.action
	if not slot and button.GetAttribute then slot = button:GetAttribute("action") end
	return tonumber(slot)
end

-- The action slot a key presses, a label for it, or nil and why not.
function ns.SlotForKey(key)
	local action = GetBindingAction(key) or ""
	local bar, button = action:match("^MULTIACTIONBAR(%d)BUTTON(%d+)$")
	local slot, label
	if bar and MULTIBAR_BASE[tonumber(bar)] then
		slot = MULTIBAR_BASE[tonumber(bar)] + tonumber(button) - 1
		label = ("Bar %d #%s"):format(tonumber(bar) + 1, button)
	else
		button = action:match("^ACTIONBUTTON(%d+)$")
		if button then
			-- The main bar pages (stances, forms), so ask the button which
			-- slot it shows right now.
			slot = ButtonSlot(_G["ActionButton" .. button]) or tonumber(button)
			label = "Bar 1 #" .. button
		else
			local frameName = action:match("^CLICK ([^:]+)")
			slot = frameName and ButtonSlot(_G[frameName])
			label = frameName
		end
	end
	if slot and slot >= 1 and slot <= MAX_SLOT then return slot, label end
	if action == "" then return nil, "key is not bound to an action button" end
	return nil, ("key is bound to %s, not an action button"):format(action)
end

-- What should go in the slot: { type, id, name }, or nil, problem, message.
local function Resolve(bind)
	local t, v = bind.type, bind.value
	if t == "spell" then
		local info = C_Spell.GetSpellInfo(v)
		if not info then return nil, "error", "no spell with this name" end
		local want = { type = "spell", id = info.spellID, name = info.name or v }
		local known = IsPlayerSpell(info.spellID)
			or (C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(info.spellID))
		if not known then return want, "warning", "spell not known in this spec" end
		return want
	elseif t == "macro" then
		local index = GetMacroIndexByName(v)
		if index == 0 then return nil, "error", "no macro with this name" end
		return { type = "macro", id = index, name = v }
	elseif t == "item" then
		local itemID = C_Item.GetItemInfoInstant(v)
		if not itemID then return nil, "error", "item not found (is it in your bags?)" end
		return { type = "item", id = itemID, name = v }
	end
	return nil, "error", "a " .. t .. " can't go on an action bar"
end

local function Current(slot)
	local actionType, id = GetActionInfo(slot)
	return { type = actionType or "", id = id }
end

local function Describe(action)
	if not action or action.type == "" then return "empty" end
	if action.type == "spell" then return C_Spell.GetSpellName(action.id) or ("spell " .. tostring(action.id)) end
	if action.type == "macro" then return "macro " .. (GetMacroInfo(action.id) or tostring(action.id)) end
	if action.type == "item" then return C_Item.GetItemNameByID(action.id) or ("item " .. tostring(action.id)) end
	return action.type
end
ns.DescribeAction = Describe

local function Same(have, want)
	if have.type ~= want.type then return false end
	if have.id == want.id then return true end
	-- Spells can sit on a bar as their base or override ID.
	return want.type == "spell" and (C_Spell.GetSpellName(have.id) or "") == want.name
end

-- One row per bind: { bind, slot, label, current, want, status, problem, message }.
-- status: "same", "new" (slot empty), "replace", or nil when nothing can be placed.
function ns.Plan(spec)
	local rows = {}
	for _, bind in ipairs(spec and spec.binds or {}) do
		local row = { bind = bind }
		local slot, labelOrWhy = ns.SlotForKey(bind.key)
		local want, problem, message = Resolve(bind)
		row.want, row.problem, row.message = want, problem, message
		if not slot then
			if problem ~= "error" then
				row.problem, row.message = "error", labelOrWhy
			end
		else
			row.slot, row.label = slot, labelOrWhy
			row.current = Current(slot)
			if want then
				if Same(row.current, want) then
					row.status = "same"
				else
					row.status = row.current.type == "" and "new" or "replace"
				end
			end
		end
		rows[#rows + 1] = row
	end
	return rows
end

local function Pickup(action)
	ClearCursor()
	if action.type == "spell" then
		PickupSpell(action.id)
	elseif action.type == "macro" then
		PickupMacro(action.id)
	elseif action.type == "item" then
		PickupItem(action.id)
	end
	return GetCursorInfo() ~= nil
end

local function Place(slot, action)
	if action.type == "" then
		PickupAction(slot)
		ClearCursor()
		return true
	end
	if not Pickup(action) then
		ClearCursor()
		return false
	end
	PlaceAction(slot)
	ClearCursor() -- drops whatever was in the slot before
	return true
end

local pending

function ns.RunPending()
	if pending then
		local run = pending
		pending = nil
		run()
	end
end

local function OutOfCombat(fn, what)
	if InCombatLockdown() then
		pending = fn
		ns.Print("In combat: will %s when combat ends.", what)
		return false
	end
	return true
end

local function SpecSlots(specID)
	local slots = ns.char.slots[specID]
	if not slots then
		slots = {}
		ns.char.slots[specID] = slots
	end
	return slots
end

-- Place a spec's actions. Action bars are saved per spec by the game, so
-- this only ever touches the spec you are in.
function ns.Apply(spec, quiet)
	if not OutOfCombat(function() ns.Apply(spec, quiet) end, "update your action bars") then return end
	local specID = ns.CurrentSpecID()
	if not spec or spec.specID ~= specID then return end
	local backup = SpecSlots(specID)

	local placed, skipped, failed = 0, 0, {}
	for _, row in ipairs(ns.Plan(spec)) do
		if row.problem == "error" or not row.status then
			skipped = skipped + 1
		elseif row.status ~= "same" then
			if backup[row.slot] == nil then backup[row.slot] = row.current end
			if Place(row.slot, row.want) then
				placed = placed + 1
			else
				failed[#failed + 1] = row.bind.key
			end
		end
	end

	ns.char.appliedProfile[specID] = ns.db.profile and ns.db.profile.createdAt or true

	if not quiet or skipped > 0 or #failed > 0 then
		ns.Print("%s %s: %d buttons updated%s%s.", spec.specName or "?", spec.className or "",
			placed,
			skipped > 0 and (", %d skipped (see the window)"):format(skipped) or "",
			#failed > 0 and (", failed: %s"):format(table.concat(failed, ", ")) or "")
	end
	ns.RefreshWindow()
	return placed, skipped, #failed
end

function ns.ApplyCurrentSpec(verbose)
	if not ns.db.profile then
		if verbose then ns.Print("Nothing imported yet. Open /bindforge and paste your Export for WoW string.") end
		return
	end
	local spec = ns.ProfileSpec(ns.CurrentSpecID())
	if not spec then
		if verbose then ns.Print("Your profile has no actions for %s.", (ns.spec and ns.spec.name) or "this spec") end
		return
	end
	ns.Apply(spec, not verbose)
end

-- After login or a spec change: bring a spec up to date with a newer import,
-- but only a spec you have applied by hand before.
function ns.AutoApply()
	local db, char = ns.db, ns.char
	if not db or not db.autoApply or not db.profile then return end
	local specID = ns.CurrentSpecID()
	local last = specID and char.appliedProfile[specID]
	if not last or last == db.profile.createdAt then return end
	if not ns.ProfileSpec(specID) then return end
	ns.ApplyCurrentSpec(false)
end

-- Put back what was in each slot BindForge changed in the current spec.
function ns.Undo(verbose)
	if not OutOfCombat(function() ns.Undo(verbose) end, "undo your action bar changes") then return end
	local specID = ns.CurrentSpecID()
	local backup = specID and ns.char.slots[specID]
	local count, failed = 0, 0
	for slot, old in pairs(backup or {}) do
		if Place(slot, old) then count = count + 1 else failed = failed + 1 end
	end
	if specID then
		ns.char.slots[specID] = nil
		ns.char.appliedProfile[specID] = nil
	end
	if verbose then
		ns.Print("Put back %d action buttons as they were before BindForge%s.", count,
			failed > 0 and (" (%d could not be restored)"):format(failed) or "")
	end
	ns.RefreshWindow()
end

function ns.CanUndo()
	local specID = ns.CurrentSpecID()
	return specID ~= nil and ns.char.slots[specID] ~= nil and next(ns.char.slots[specID]) ~= nil
end

-- The first BindForge version rebound keys instead of filling action bars.
-- Put those keys back the way they were, once.
function ns.UndoLegacyBindings()
	local char = ns.char
	if not char.applied or not next(char.applied) then return end
	if InCombatLockdown() then
		pending = ns.UndoLegacyBindings
		return
	end
	local count = 0
	for key, command in pairs(char.applied) do
		if GetBindingAction(key) == command then
			local old = char.backup and char.backup[key]
			if old and old ~= "" then SetBinding(key, old) else SetBinding(key) end
			count = count + 1
		end
	end
	char.applied, char.backup, char.appliedSpecID, char.appliedAt = nil, nil, nil, nil
	SaveBindings(GetCurrentBindingSet())
	ns.Print("BindForge no longer changes keybindings. Put back %d keys it had rebound.", count)
end

function ns.PrintStatus()
	local db, char = ns.db, ns.char
	if not db.profile then
		ns.Print("Nothing imported yet.")
	else
		ns.Print("Imported profile from %s with %d specs.", tostring(db.profile.createdAt or "?"), #db.profile.specs)
	end
	local specID = ns.CurrentSpecID()
	local n = 0
	for _ in pairs(specID and char.slots[specID] or {}) do n = n + 1 end
	ns.Print("%d action buttons changed by BindForge in this spec. Keeping applied specs up to date is %s.",
		n, db.autoApply and "on" or "off")
end
