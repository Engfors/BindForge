-- Bindings: turn an imported spec into key bindings, apply them out of
-- combat, and put back what was there before.
local _, ns = ...

local CHAR_SET = CHARACTER_BINDINGS or 2

-- The binding action string WoW reports for a bind (GetBindingAction format).
local function Command(bind)
	local t, v = bind.type, bind.value
	if t == "spell" then return "SPELL " .. v end
	if t == "macro" then return "MACRO " .. v end
	if t == "item" then return "ITEM " .. v end
	if t == "click" then
		if not v:find(":", 1, true) then v = v .. ":LeftButton" end
		return "CLICK " .. v
	end
	return v -- binding command, e.g. MOVEFORWARD
end

local function Set(bind)
	local t, v, key = bind.type, bind.value, bind.key
	if t == "spell" then return SetBindingSpell(key, v) end
	if t == "macro" then return SetBindingMacro(key, v) end
	if t == "item" then return SetBindingItem(key, v) end
	if t == "click" then
		local button, mouse = strsplit(":", v, 2)
		return SetBindingClick(key, button, mouse or "LeftButton")
	end
	return SetBinding(key, v)
end

-- Problems we can see before binding. Errors are skipped, warnings applied.
local function Check(bind)
	if bind.type == "spell" then
		local info = C_Spell.GetSpellInfo(bind.value)
		if not info then return "error", "no spell with this name" end
		local known = IsPlayerSpell(info.spellID)
			or (C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(info.spellID))
		if not known then
			return "warning", "spell not known in this spec"
		end
	elseif bind.type == "macro" then
		if GetMacroIndexByName(bind.value) == 0 then return "error", "no macro with this name" end
	elseif bind.type == "click" then
		local button = strsplit(":", bind.value, 2)
		if not _G[button] then return "warning", "button not loaded (is its addon enabled?)" end
	end
	return nil
end

-- What applying a spec would do, one row per bind:
-- { bind, command, current, status = "same"|"new"|"replace", problem, message }
function ns.Plan(spec)
	local rows = {}
	for _, bind in ipairs(spec and spec.binds or {}) do
		local command = Command(bind)
		local current = GetBindingAction(bind.key) or ""
		local status = current == command and "same" or (current == "" and "new" or "replace")
		local problem, message = Check(bind)
		rows[#rows + 1] = {
			bind = bind, command = command, current = current,
			status = status, problem = problem, message = message,
		}
	end
	return rows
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

-- Put a key back to its pre-BindForge binding, if BindForge's bind is still
-- there (the player may have rebound it by hand since).
local function Restore(key)
	local char = ns.char
	if GetBindingAction(key) == char.applied[key] then
		local old = char.backup[key]
		if old and old ~= "" then SetBinding(key, old) else SetBinding(key) end
	end
	char.applied[key] = nil
	char.backup[key] = nil
end

-- Apply a spec's binds. Returns applied, skipped, failed counts.
function ns.Apply(spec, quiet)
	if not OutOfCombat(function() ns.Apply(spec, quiet) end, "apply your binds") then return end
	local char = ns.char
	local rows = ns.Plan(spec)

	-- Keys BindForge bound for another spec that this one doesn't use.
	local wanted = {}
	for _, row in ipairs(rows) do wanted[row.bind.key] = true end
	for key in pairs(char.applied) do
		if not wanted[key] then Restore(key) end
	end

	local applied, skipped, failed = 0, 0, {}
	for _, row in ipairs(rows) do
		local key = row.bind.key
		if row.problem == "error" then
			skipped = skipped + 1
		elseif row.status == "same" then
			if char.applied[key] == nil and char.backup[key] == nil then
				-- Already bound this way before BindForge: nothing to undo.
				char.backup[key] = row.current
			end
			char.applied[key] = row.command
			applied = applied + 1
		else
			if char.backup[key] == nil then char.backup[key] = row.current end
			if Set(row.bind) then
				char.applied[key] = row.command
				applied = applied + 1
			else
				failed[#failed + 1] = key
			end
		end
	end

	SaveBindings(CHAR_SET)
	char.appliedSpecID = spec.specID
	char.appliedAt = time()
	char.appliedProfile = ns.db.profile and ns.db.profile.createdAt

	if not quiet or skipped > 0 or #failed > 0 then
		ns.Print("%s %s: %d binds applied%s%s.", spec.specName or "?", spec.className or "",
			applied,
			skipped > 0 and (", %d skipped (see the window)"):format(skipped) or "",
			#failed > 0 and (", failed: %s"):format(table.concat(failed, ", ")) or "")
	end
	ns.RefreshWindow()
	return applied, skipped, #failed
end

function ns.ApplyCurrentSpec(verbose)
	if not ns.db.profile then
		if verbose then ns.Print("Nothing imported yet. Open /bindforge and paste your Export for WoW string.") end
		return
	end
	local spec = ns.ProfileSpec(ns.CurrentSpecID())
	if not spec then
		if verbose then ns.Print("Your profile has no binds for %s.", (ns.spec and ns.spec.name) or "this spec") end
		return
	end
	ns.Apply(spec, not verbose)
end

-- Apply after login or a spec change, when the option is on and something
-- changed since the last apply on this character.
function ns.AutoApply(reason)
	local db, char = ns.db, ns.char
	if not db or not db.autoApply or not db.profile then return end
	local specID = ns.CurrentSpecID()
	if not ns.ProfileSpec(specID) then return end
	if reason == "login" and char.appliedSpecID == specID and char.appliedProfile == db.profile.createdAt then
		return
	end
	ns.ApplyCurrentSpec(false)
end

function ns.Undo(verbose)
	if not OutOfCombat(function() ns.Undo(verbose) end, "undo your binds") then return end
	local count = 0
	for key in pairs(ns.char.applied) do
		Restore(key)
		count = count + 1
	end
	wipe(ns.char.backup)
	ns.char.appliedSpecID = nil
	ns.char.appliedProfile = nil
	SaveBindings(CHAR_SET)
	if verbose then ns.Print("Put back %d keys as they were before BindForge.", count) end
	ns.RefreshWindow()
end

function ns.PrintStatus()
	local db, char = ns.db, ns.char
	if not db.profile then
		ns.Print("Nothing imported yet.")
	else
		ns.Print("Imported profile from %s with %d specs.", tostring(db.profile.createdAt or "?"), #db.profile.specs)
	end
	local n = 0
	for _ in pairs(char.applied) do n = n + 1 end
	ns.Print("%d keys bound by BindForge on this character. Apply on spec change is %s.",
		n, db.autoApply and "on" or "off")
end
