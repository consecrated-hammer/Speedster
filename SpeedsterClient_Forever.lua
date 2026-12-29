local _, ns = ...

-- What's particular to WoW Forever: how each class moves, its mount families and
-- how fast each mount is.
-- SpeedsterClient_Retail.lua is the same for Retail, and only one loads.
local D = { retail = false }
ns.Client = D

D.families = {
	{ id = "horse", name = "Horses", emblem = 1 },
	{ id = "wolf", name = "Wolves", emblem = 2 },
	{ id = "cat", name = "Sabers", emblem = 3 },
	{ id = "ram", name = "Rams", emblem = 4 },
	{ id = "raptor", name = "Raptors", emblem = 5 },
	{ id = "kodo", name = "Kodos", emblem = 6 },
	{ id = "mech", name = "Mechanostriders", emblem = 7 },
	{ id = "undead", name = "Skeletal horses", emblem = 8 },
	{ id = "strider", name = "Galestriders", emblem = 9 },
	{ id = "qiraji", name = "Qiraji tanks", emblem = 10 },
	{ id = "other", name = "Rare breeds", emblem = 11 },
}

-- The client's mountTypeID. The journal doesn't give a speed, and two tiers of
-- one colour share a name.
local FAST = {}
for _, id in ipairs({ 241, 454, 456, 458, 460, 462, 464, 466, 468, 470, 472, 473, 476, 487, 488 }) do FAST[id] = true end
D.MATCHES_RIDING = 485 -- follows the rider's skill

local TYPE_FAMILY = {
	[241] = "qiraji", [455] = "wolf", [456] = "wolf", [457] = "cat", [458] = "cat", [487] = "cat",
	[459] = "ram", [460] = "ram", [461] = "raptor", [462] = "raptor", [488] = "raptor", [463] = "kodo", [464] = "kodo",
	[465] = "mech", [466] = "mech", [467] = "undead", [468] = "undead", [469] = "horse", [470] = "horse",
	[471] = "horse", [472] = "horse", [473] = "strider", [474] = "strider",
}
-- One-off mounts share a catch-all type, so their family goes by mount ID.
local MOUNT_FAMILY = {
	[43] = "mech", [70] = "kodo", [3067] = "kodo", [2864] = "cat", [111] = "cat", [3111] = "cat",
	[3115] = "cat", [3116] = "cat", [3117] = "cat", [3118] = "cat", [69] = "undead", [3001] = "undead",
	[108] = "wolf", [3169] = "wolf", [109] = "ram", [110] = "raptor", [116] = "qiraji", [121] = "qiraji",
}

function D.Family(id, typeID) return MOUNT_FAMILY[id] or TYPE_FAMILY[typeID] or "other" end

-- `best` is what a mount that follows the rider's skill counts as.
function D.Speed(typeID, best)
	if typeID == D.MATCHES_RIDING then return best or 60 end
	return FAST[typeID] and 100 or 60
end

D.RIDING_SPELLS = { 33388, 33391 }
D.WORLD = 947 -- Azeroth's map

-- What the speed key casts for each class. Druids and Shamans shift instead.
D.MOVES = {
	HUNTER = { { 5118, form = true } }, ROGUE = { { 2983 } }, MAGE = { { 1953 } },
}
D.DASH = { 1850 }

-- Spells that can have a key of their own.
D.UTILITIES = {
	{ id = "druidDash", label = "Dash", spellIDs = { 1850 } },
	{ id = "hunterPack", label = "Aspect of the Pack", spellIDs = { 13159 }, warning = "Group travel only: taking damage dazes affected party members." },
	{ id = "mageSlowFall", label = "Slow Fall", spellIDs = { 130 }, warning = "Consumes a Light Feather." },
	{ id = "priestLevitate", label = "Levitate", spellIDs = { 1706 }, warning = "Consumes a Light Feather." },
	{ id = "shamanWaterWalking", label = "Water Walking", spellIDs = { 546 }, target = "@player", warning = "Consumes Fish Oil; damage cancels the effect." },
	{ id = "paladinFreedom", label = "Blessing of Freedom", spellIDs = { 1044 }, target = "@player" },
	{ id = "gnomeEscapeArtist", label = "Escape Artist", spellIDs = { 20589 } },
	{ id = "skyborneWalkOnAir", label = "Walk on Air", spellIDs = { 1259416 } },
	{ id = "skyborneSkysight", label = "Skysight", spellIDs = { 1259686 } },
}

-- The Speed page: a class's picture and what its speed key does.
D.CLASS_ICON = { DRUID = 783, SHAMAN = 2645, HUNTER = 5118, ROGUE = 2983, MAGE = 1953 }
D.CLASS_TEXT = {
	DRUID = "Aquatic Form in water, Cat Form indoors, Travel Form outdoors and Flight Form where flying is allowed. In Cat Form outdoors: Dash once, then your next press takes the outdoor form. Outside combat, an unavailable Dash is skipped. Its separate key remains available.",
	SHAMAN = "Your speed key uses Ghost Wolf. Water Walking has its own optional key.",
	HUNTER = "Your speed key uses Aspect of the Cheetah once learned. Aspect of the Pack has its own optional key.",
	ROGUE = "Your speed key uses Sprint once learned.",
	MAGE = "Your speed key uses Blink once learned. Slow Fall has its own optional key.",
}
