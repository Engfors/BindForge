-- Codec: the strings Bind Forge and BindForge pass between them.
--   BFW1:  web app -> addon, keybind profile (decoded here)
--   BFS1:  addon -> web app, spell snapshot (encoded here)
-- Both are JSON, zlib-compressed, then base64. Retail reads and writes this
-- with C_EncodingUtil, so no libraries are needed.
local _, ns = ...

ns.WOW_PREFIX = "BFW1:"
ns.SPELLS_PREFIX = "BFS1:"
ns.WEB_PREFIX = "BF1:"

-- Highest profile version this addon understands.
ns.PROFILE_VERSION = 1

local ACTION_TYPES = { spell = true, macro = true, item = true, click = true, command = true }

local function Call(fn, ...)
	local ok, result = pcall(fn, ...)
	if ok then return result end
	return nil
end

local function Zlib()
	return Enum.CompressionMethod and Enum.CompressionMethod.Zlib or 1
end

function ns.Encode(prefix, value)
	local json = Call(C_EncodingUtil.SerializeJSON, value)
	if not json then return nil, "Could not serialize the data." end
	local packed = Call(C_EncodingUtil.CompressString, json, Zlib())
	if not packed then return nil, "Could not compress the data." end
	local text = Call(C_EncodingUtil.EncodeBase64, packed)
	if not text then return nil, "Could not encode the data." end
	return prefix .. text
end

local function Decode(body)
	local packed = Call(C_EncodingUtil.DecodeBase64, body)
	if not packed or packed == "" then return nil end
	local json = Call(C_EncodingUtil.DecompressString, packed, Zlib())
	if not json then return nil end
	return Call(C_EncodingUtil.DeserializeJSON, json)
end

local function IsString(v)
	return type(v) == "string" and v ~= ""
end

-- Decode and check an "Export for WoW" string. Returns the profile, or nil
-- and a message for the user. Binds that don't make sense are dropped and
-- counted in profile.skipped.
function ns.DecodeProfile(text)
	text = (text or ""):gsub("%s+", "")
	if text == "" then return nil, "Paste the string from Bind Forge's Export for WoW tab first." end
	if text:sub(1, #ns.WEB_PREFIX) == ns.WEB_PREFIX then
		return nil, "That is a web profile string. In Bind Forge, use the Export for WoW tab instead."
	end
	if text:sub(1, #ns.SPELLS_PREFIX) == ns.SPELLS_PREFIX then
		return nil, "That is a spell snapshot. Paste it into the Bind Forge web app instead."
	end
	if text:sub(1, #ns.WOW_PREFIX) ~= ns.WOW_PREFIX then
		return nil, "This is not a BindForge string. It should start with " .. ns.WOW_PREFIX
	end

	local data = Decode(text:sub(#ns.WOW_PREFIX + 1))
	if type(data) ~= "table" or data.format ~= "bindforge-wow" or type(data.specs) ~= "table" then
		return nil, "The string could not be read. Make sure you copied all of it."
	end
	if type(data.version) ~= "number" then
		return nil, "The string has no version. Export it again from Bind Forge."
	end
	if data.version > ns.PROFILE_VERSION then
		return nil, "This string is from a newer Bind Forge. Update the BindForge addon."
	end
	if data.game and data.game ~= "retail" then
		return nil, ("This string is for %s, and this addon is for retail."):format(tostring(data.game))
	end

	local profile = { version = data.version, createdAt = data.createdAt, specs = {}, skipped = 0 }
	for specKey, spec in pairs(data.specs) do
		if type(spec) == "table" then
			local out = {
				key = specKey,
				className = spec.className,
				specName = spec.specName,
				specID = ns.ResolveSpecID(spec.className, spec.specName),
				binds = {},
			}
			for _, bind in ipairs(type(spec.binds) == "table" and spec.binds or {}) do
				if type(bind) == "table" and IsString(bind.key) and IsString(bind.value)
					and ACTION_TYPES[bind.type or "spell"] then
					out.binds[#out.binds + 1] = { key = bind.key:upper(), type = bind.type or "spell", value = bind.value }
				else
					profile.skipped = profile.skipped + 1
				end
			end
			profile.specs[#profile.specs + 1] = out
		end
	end
	table.sort(profile.specs, function(a, b)
		return (a.className or "") .. (a.specName or "") < (b.className or "") .. (b.specName or "")
	end)
	return profile
end

-- The imported spec for a spec ID, or nil.
function ns.ProfileSpec(specID)
	local profile = ns.db and ns.db.profile
	if not profile or not specID then return nil end
	for _, spec in ipairs(profile.specs) do
		if spec.specID == specID then return spec end
	end
	return nil
end
