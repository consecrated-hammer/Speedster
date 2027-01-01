local _, ns = ...

-- Where a mount comes from on Retail. The journal already has the words, so
-- this only sorts them into a price, a source and a quote. It answers the same
-- questions as SpeedsterMountLore_Forever.lua does for WoW Forever.
local Lore = {}
ns.MountLore = Lore

-- Skyriding abilities and test entries the journal lists as mounts.
Lore.NOT_A_MOUNT = { [1578] = true, [1605] = true, [1608] = true, [1952] = true, [2115] = true }

-- The account shares every mount, but some only answer to one class or trade.
local function byMount(lists)
	local found = {}
	for key, ids in pairs(lists) do
		for id in ids:gmatch("%d+") do found[tonumber(id)] = key end
	end
	return found
end
local CLASS, SKILL = byMount(ns.MountClasses), byMount(ns.MountSkills)
local SKILL_NAMES = { [165] = "Leatherworking", [197] = "Tailoring", [202] = "Engineering" }
ns.MountClasses, ns.MountSkills = nil, nil

local function otherClass(id)
	return CLASS[id] and CLASS[id] ~= select(2, UnitClass("player")) and CLASS[id] or nil
end

-- The trade a mount needs, when this character hasn't learned it.
local function missingSkill(id)
	local skill = SKILL[id]
	if not skill or not (GetProfessions and GetProfessionInfo) then return end
	local first, second = GetProfessions()
	for _, index in pairs({ first or 0, second or 0 }) do
		if index ~= 0 and select(7, GetProfessionInfo(index)) == skill then return end
	end
	return SKILL_NAMES[skill] or "a profession"
end

local function plain(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
		:gsub("|H.-|h", ""):gsub("|h", ""):gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

-- The journal's source is one fact to a line, and the price is the line with
-- a coin or currency icon in it.
local function sourceOf(text)
	local where, price = {}, nil
	for line in (text:gsub("|n", "\n") .. "\n"):gmatch("(.-)\n") do
		local fact = plain(line)
		if fact:find("|T", 1, true) and not price then price = fact:gsub("^[^:|]*:%s*", "")
		elseif fact ~= "" then where[#where + 1] = fact end
	end
	return #where > 0 and table.concat(where, "  \194\183  ") or nil, price
end

-- Riding comes with levels on Retail, so there's never training to save for.
function Lore.Riding() end

function Lore.Get(mount)
	local lore = { flavour = mount.description, side = mount.side }
	if mount.source then lore.from, lore.price = sourceOf(mount.source) end
	local origin = mount.origin and _G["BATTLE_PET_SOURCE_" .. mount.origin]
	lore.simple = type(origin) == "string" and origin or lore.from and lore.from:match("^[^\194]+") or "Not collected"
	local skill = missingSkill(mount.id)
	if skill then lore.needs = "Needs " .. skill; lore.short = lore.needs end
	return lore
end

-- The journal hides most of what this character can't have, and Speedster asks
-- it. It still lists other classes' mounts, as if you could ride them.
function Lore.Obtainable(id) return not otherClass(id) end

function Lore.Why(mount)
	if mount.unfinished then return "Still a work in progress", "Unfinished" end
	local side = UnitFactionGroup and UnitFactionGroup("player")
	if mount.side and mount.side ~= side then return mount.side .. " only", mount.side .. " only", true end
	local class = otherClass(mount.id)
	if class then
		local who = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or "Another class") .. " only"
		if mount.owned then who = "Owned, " .. who end
		return who, who, true
	end
	return "Not available to this character", "Not available"
end
