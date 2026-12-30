local _, ns = ...

-- What's particular to Retail: how each class moves, its mount families, and
-- which mounts fly or swim.
-- SpeedsterClient_Forever.lua is the same for WoW Forever, and only one loads.
local D = { retail = true }
ns.Client = D

D.families = {
	{ id = "horse", name = "Horses", emblem = 1 },
	{ id = "wolf", name = "Wolves and hounds", emblem = 2 },
	{ id = "cat", name = "Cats", emblem = 3 },
	{ id = "bear", name = "Bears", emblem = 17 },
	{ id = "ram", name = "Stags, rams and goats", emblem = 4 },
	{ id = "kodo", name = "Big beasts", emblem = 6 },
	{ id = "raptor", name = "Reptiles", emblem = 5 },
	{ id = "dragon", name = "Dragons", emblem = 18 },
	{ id = "gryphon", name = "Gryphons and wyverns", emblem = 19 },
	{ id = "strider", name = "Birds", emblem = 9 },
	{ id = "sea", name = "Sea creatures", emblem = 20 },
	{ id = "qiraji", name = "Crawlers", emblem = 10 },
	{ id = "mech", name = "Machines", emblem = 7 },
	{ id = "magic", name = "Magic and spirits", emblem = 21 },
	{ id = "other", name = "Rare breeds", emblem = 11 },
}

-- The client has no family for a mount, so tools/retail_mounts.py sorts them by
-- model. One it hasn't met yet, from a newer patch, is a rare breed until then.
local familyOf = {}
for family, ids in pairs(ns.MountFamilies) do
	for id in ids:gmatch("%d+") do familyOf[tonumber(id)] = family end
end
ns.MountFamilies = nil

function D.Family(id) return familyOf[id] or "other" end

-- What each mountTypeID can do, from the client's mount capabilities. Anything
-- new is taken to fly, as nearly every mount added since Dragonflight does.
local GROUND, WATER, BOTH = { ground = true }, { water = true }, { fly = true, water = true }
local AMPHIBIOUS, FLYING = { ground = true, water = true }, { fly = true }
local ABLE = {
	[230] = GROUND, [241] = GROUND, [284] = GROUND, [291] = GROUND, [408] = GROUND,
	[231] = AMPHIBIOUS, [412] = AMPHIBIOUS, [232] = WATER, [254] = WATER, [407] = BOTH, [436] = BOTH,
}
function D.Able(typeID) return ABLE[typeID] or FLYING end

-- The mounts with someone aboard who repairs. A new one needs adding here.
D.REPAIRS = {
	[280] = true, [284] = true, -- Traveler's Tundra Mammoth, Alliance and Horde
	[460] = true,  -- Grand Expedition Yak
	[1039] = true, -- Mighty Caravan Brutosaur
	[2237] = true, -- Grizzly Hills Packmaster
	[2982] = true, -- Hearthkeeper's Wandering Caravan
	[3137] = true, -- Sporebearer Fungal Strider
}

D.RIDING_SPELLS = { 33388, 33391, 34090, 90265 }
D.WORLD = 946 -- the cosmic map: every world

-- What the speed key casts for each class: the first one the character knows, as
-- talents and specs swap them. Druids and Shamans shift instead. The ones that
-- ask where to land go to the cursor, and a feather drops at your own feet.
D.MOVES = {
	WARRIOR = { { 6544, target = "@cursor" } },
	PALADIN = { { 190784 } },
	HUNTER = { { 186257 } },
	ROGUE = { { 2983 } },
	PRIEST = { { 121536, target = "@player" } },
	DEATHKNIGHT = { { 48265 } },
	MAGE = { { 212653 }, { 1953 } },
	WARLOCK = { { 111400 } },
	MONK = { { 115008 }, { 109132 } },
	DEMONHUNTER = { { 195072 }, { 189110, target = "@cursor" }, { 1234796 } },
	EVOKER = { { 358267 } },
}
D.DASH = { 252216, 1850 } -- Tiger Dash replaces Dash

-- Spells that can have a key of their own.
D.UTILITIES = {
	{ id = "druidDash", label = "Dash", spellIDs = { 252216, 1850 } },
	{ id = "druidRoar", label = "Stampeding Roar", spellIDs = { 106898 } },
	{ id = "druidCharge", label = "Wild Charge", spellIDs = { 102401 } },
	{ id = "hunterCheetah", label = "Aspect of the Cheetah", spellIDs = { 186257 } },
	{ id = "hunterDisengage", label = "Disengage", spellIDs = { 781 } },
	{ id = "shamanGust", label = "Gust of Wind", spellIDs = { 192063 } },
	{ id = "shamanSpiritWalk", label = "Spirit Walk", spellIDs = { 58875 } },
	{ id = "shamanGrace", label = "Spiritwalker's Grace", spellIDs = { 79206 } },
	{ id = "shamanWaterWalking", label = "Water Walking", spellIDs = { 546 }, target = "@player" },
	{ id = "rogueSprint", label = "Sprint", spellIDs = { 2983 } },
	{ id = "rogueShadowstep", label = "Shadowstep", spellIDs = { 36554 } },
	{ id = "rogueHook", label = "Grappling Hook", spellIDs = { 195457 }, target = "@cursor" },
	{ id = "mageBlink", label = "Blink", spellIDs = { 212653, 1953 } },
	{ id = "mageSlowFall", label = "Slow Fall", spellIDs = { 130 }, target = "@player" },
	{ id = "priestFeather", label = "Angelic Feather", spellIDs = { 121536 }, target = "@player" },
	{ id = "priestLevitate", label = "Levitate", spellIDs = { 1706 }, target = "@player" },
	{ id = "priestLeap", label = "Leap of Faith", spellIDs = { 73325 } },
	{ id = "paladinSteed", label = "Divine Steed", spellIDs = { 190784 } },
	{ id = "paladinFreedom", label = "Blessing of Freedom", spellIDs = { 1044 }, target = "@player" },
	{ id = "monkRoll", label = "Roll", spellIDs = { 115008, 109132 } },
	{ id = "monkLust", label = "Tiger's Lust", spellIDs = { 116841 }, target = "@player" },
	{ id = "monkKick", label = "Flying Serpent Kick", spellIDs = { 101545 } },
	{ id = "demonRush", label = "Fel Rush", spellIDs = { 195072 } },
	{ id = "demonStrike", label = "Infernal Strike", spellIDs = { 189110 }, target = "@cursor" },
	{ id = "demonShift", label = "Shift", spellIDs = { 1234796 } },
	{ id = "demonGlide", label = "Glide (Demon Hunter)", spellIDs = { 131347 } },
	{ id = "evokerHover", label = "Hover", spellIDs = { 358267 } },
	{ id = "evokerRescue", label = "Rescue", spellIDs = { 370665 } },
	{ id = "evokerSpiral", label = "Time Spiral", spellIDs = { 374968 } },
	{ id = "evokerSoar", label = "Soar", spellIDs = { 369536 } },
	{ id = "evokerGlide", label = "Glide (Evoker)", spellIDs = { 358733 } },
	{ id = "deathAdvance", label = "Death's Advance", spellIDs = { 48265 } },
	{ id = "deathWraith", label = "Wraith Walk", spellIDs = { 212552 } },
	{ id = "deathCharge", label = "Death Charge", spellIDs = { 444347 } },
	{ id = "warlockRush", label = "Burning Rush", spellIDs = { 111400 } },
	{ id = "warlockCircle", label = "Demonic Circle: Teleport", spellIDs = { 48020 } },
	{ id = "warriorLeap", label = "Heroic Leap", spellIDs = { 6544 }, target = "@cursor" },
	{ id = "warriorCharge", label = "Charge", spellIDs = { 100 } },
	{ id = "warriorIntervene", label = "Intervene", spellIDs = { 3411 } },
	{ id = "gnomeEscapeArtist", label = "Escape Artist", spellIDs = { 20589 } },
	{ id = "worgenDarkflight", label = "Darkflight", spellIDs = { 68992 } },
	{ id = "worgenRunningWild", label = "Running Wild", spellIDs = { 87840 } },
	{ id = "goblinRocketJump", label = "Rocket Jump", spellIDs = { 69070 } },
	{ id = "taurenBullRush", label = "Bull Rush", spellIDs = { 255654 } },
}

-- The Speed page: a class's picture and what its speed key does.
D.CLASS_ICON = { DRUID = 783, SHAMAN = 2645 } -- the rest show the spell they use
D.CLASS_TEXT = {
	WARRIOR = "Your speed key uses Heroic Leap to where you're pointing.",
	PALADIN = "Your speed key uses Divine Steed.",
	HUNTER = "Your speed key uses Aspect of the Cheetah. Disengage has its own optional key.",
	ROGUE = "Your speed key uses Sprint. Shadowstep and Grappling Hook have their own optional keys.",
	PRIEST = "Your speed key drops an Angelic Feather at your feet. Levitate has its own optional key.",
	DEATHKNIGHT = "Your speed key uses Death's Advance. Wraith Walk has its own optional key.",
	SHAMAN = "Your speed key uses Ghost Wolf. Gust of Wind and Spirit Walk have their own optional keys.",
	MAGE = "Your speed key uses Blink, or Shimmer if you have it. Slow Fall has its own optional key.",
	WARLOCK = "Your speed key turns Burning Rush on and off.",
	MONK = "Your speed key uses Roll, or Chi Torpedo if you have it. Tiger's Lust has its own optional key.",
	DRUID = "Travel Form outdoors, in water and in the air, and Cat Form indoors. In Cat Form outdoors: Dash once, then your next press takes Travel Form. Outside combat, an unavailable Dash is skipped.",
	DEMONHUNTER = "Your speed key uses Fel Rush, Infernal Strike or Shift, depending on your spec.",
	EVOKER = "Your speed key uses Hover.",
}
