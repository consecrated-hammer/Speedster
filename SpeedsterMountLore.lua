local _, ns = ...

-- What each mount costs, what it needs and where it comes from. Forever's
-- journal has a place for this but leaves it blank for every mount. Items,
-- levels and riding skills are from the client's data. Sellers, standings and
-- map positions are from AllTheThings' WoW Forever database (MIT licence, see
-- THIRD-PARTY.md), a few of them from player guides. DEVELOPMENT.md says how to
-- update them. A mount nobody has found yet says so.
local Lore = {}
ns.MountLore = Lore

-- Each mount's item: { item, level, riding skill spell }.
local ITEMS = {
	[6] = { 5656, 40, 824 }, [7] = { 1134, 40, 825 }, [8] = { 2415, 40, 824 }, [9] = { 2411, 40, 824 },
	[11] = { 2414, 40, 824 }, [12] = { 1041, 40, 825 }, [13] = { 5663, 40, 825 }, [14] = { 1132, 40, 825 },
	[15] = { 1133, 40, 825 }, [18] = { 5655, 40, 824 }, [19] = { 5665, 40, 825 }, [20] = { 5668, 40, 825 },
	[21] = { 5864, 40, 826 }, [22] = { 5874, 40, 826 }, [24] = { 5873, 40, 826 }, [25] = { 5872, 40, 826 },
	[26] = { 8631, 40, 828 }, [27] = { 8588, 40, 10861 }, [28] = { 8583, 40, 10906 }, [31] = { 8632, 40, 828 },
	[32] = { 8630, 40, 828 }, [34] = { 8629, 40, 828 }, [35] = { 8589, 40, 10861 }, [36] = { 8591, 40, 10861 },
	[38] = { 8592, 40, 10861 }, [39] = { 8563, 40, 10907 }, [40] = { 8595, 40, 10907 }, [42] = { 13326, 60, 10907 },
	[45] = { 12303, 60, 828 }, [46] = { 12302, 60, 828 }, [50] = { 12330, 60, 825 }, [51] = { 12351, 60, 825 },
	[52] = { 12354, 60, 824 }, [53] = { 12353, 60, 824 }, [54] = { 8586, 60, 10861 }, [55] = { 13086, 60 },
	[56] = { 13317, 60, 10861 }, [57] = { 13321, 40, 10907 }, [58] = { 13322, 40, 10907 }, [62] = { 13327, 60, 10907 },
	[63] = { 13329, 60, 826 }, [64] = { 13328, 60, 826 }, [65] = { 13331, 40, 10906 }, [66] = { 13332, 40, 10906 },
	[67] = { 13333, 40, 10906 }, [68] = { 13334, 60, 10906 }, [69] = { 13335, 60, 33391 }, [70] = { 14062, 40 },
	[71] = { 15277, 40, 18995 }, [72] = { 15290, 40, 18995 }, [73] = { 15292, 60, 18995 }, [74] = { 15293, 60, 18995 },
	[75] = { 18241, 40, 824 }, [76] = { 18247, 40, 18995 }, [77] = { 18243, 40, 10907 }, [78] = { 18244, 40, 826 },
	[79] = { 18246, 40, 10861 }, [80] = { 18248, 40, 10906 }, [81] = { 18242, 40, 828 }, [82] = { 18245, 40, 825 },
	[85] = { 18767, 60, 828 }, [87] = { 18766, 60, 828 }, [88] = { 18774, 60, 10907 }, [89] = { 18773, 60, 10907 },
	[90] = { 18772, 60, 10907 }, [91] = { 18776, 60, 824 }, [92] = { 18778, 60, 824 }, [93] = { 18777, 60, 824 },
	[94] = { 18786, 60, 826 }, [95] = { 18787, 60, 826 }, [96] = { 18785, 60, 826 }, [97] = { 18788, 60, 10861 },
	[98] = { 18789, 60, 10861 }, [99] = { 18790, 60, 10861 }, [100] = { 18791, 60, 10906 }, [101] = { 18793, 60, 18995 },
	[102] = { 18795, 60, 18995 }, [103] = { 18794, 60, 18995 }, [104] = { 18796, 60, 825 }, [105] = { 18797, 60, 825 },
	[106] = { 18798, 60, 825 }, [107] = { 18902, 60, 828 }, [108] = { 19029, 60 }, [109] = { 19030, 60 },
	[110] = { 19872, 60, 33391 }, [111] = { 19902, 60, 33391 }, [117] = { 21218, 60 }, [118] = { 21321, 60 },
	[119] = { 21324, 60 }, [120] = { 21323, 60 }, [125] = { 23720, 20 }, [311] = { 46102, 60 },
	[2918] = { 265838, 60, 10906 }, [2919] = { 265839, 60, 10906 }, [2920] = { 265840, 60, 10906 }, [2952] = { 269671, 60, 1285849 },
	[2953] = { 269673, 60, 1285849 }, [2954] = { 269678, 60, 1285849 }, [2955] = { 269681, 40, 1285849 }, [2957] = { 269682, 40, 1285849 },
	[2958] = { 269683, 40, 1285849 }, [2995] = { 274706, 40, 828 }, [2996] = { 274799, 60, 10906 }, [2997] = { 274930, 40, 1285849 },
	[2998] = { 274933, 60, 1285849 }, [3037] = { 275993, 40, 18995 }, [3038] = { 276063, 40, 10906 }, [3067] = { 262766, 60, 33391 },
	[3085] = { 277718, 60, 33391 }, [3089] = { 277960, 40, 18995 }, [3111] = { 280544, 60, 33391 }, [3130] = { 280611, 40, 33388 },
	[3167] = { 286724, 60, 33391 }, [3168] = { 286727, 60, 33391 }, [3169] = { 286756, 60, 33391 },
}

-- Blizzard's own words, by the mounts they describe.
local FLAVOUR = {}
for text, ids in pairs({
	["A favorite among Stormwind's guards thanks to its patience and stamina."] = { 6 },
	["This breed of wolf prefers hunting in the fog, relying on its smoky hide to camouflage it from unsuspecting prey."] = { 7 },
	["The powerful and unyielding white stallion features heavily in the myths of ancient human tribes."] = { 8, 53 },
	["Rumored to be favored by SI:7 for night missions due to its dark coat."] = { 9 },
	["Its calm temperament makes it ideal to train young children in horseback riding."] = { 11 },
	["Can howl loudly enough to be heard for miles."] = { 12, 14, 20 },
	["Almost none remain in the whole of Azeroth; only the most experienced will have seen one."] = { 13, 50 },
	["Ancient furbolg legends claim that wolves born with a white coat are blessed by Azeroth's two moons."] = { 15 },
	["Corrupted by demonic power and once forced to serve the Shadow Council."] = { 17 },
	["Sturdy and steady; \"the horse that built Stormwind.\""] = { 18 },
	["Once thought to be extinct except in the far north. Highly sought by those preparing for winter."] = { 19 },
	["Male rams will often smash their thick skulls against each other for hours to impress a female. In that way, they're very similar to dwarves."] = { 21, 24, 25 },
	["I've not seen this breed in ages, but when they're ram tough they stick around. -Veron Amberstill"] = { 22, 63, 64 },
	["This hearty mount's ferocious appetite earned it the nickname \"Dragon Belly\" in the night elf language."] = { 26, 31 },
	["Bred from the fiercest stock anywhere and guaranteed not to bite (much)."] = { 27, 35, 36, 38, 54, 56 },
	["Like most undead creatures, it did not choose its fate."] = { 28 },
	["Considered one of Azeroth's perfect predators, these agile beasts can sprint through dense forests without making a sound."] = { 34, 45 },
	["\"The terradynamic exo-plotters are conjoined by hydraulic imaging to the equilibrium enhancers...\" -Binjy Featherwhistle"] = { 39, 40, 43, 57, 58 },
	["Trained to stand firm in righteous combat."] = { 41 },
	["Forced to recall the model after numerous complaints of an \"uncontrollable throttle\", Gnomish engineers now refer to a proto-type blunder as a \"model B\"."] = { 42 },
	["The lack of spots or stripes marks this beast as a descendant of the most ancient frostsaber line."] = { 46 },
	["Once thought to be nearly extinct, this wolf can still occasionally be seen in the company of a few Horde veterans"] = { 51 },
	["Human nobles have long favored this majestic breed for its beautiful golden coat and flowing white mane."] = { 52 },
	["Taming this savage breed requires patience, strength, and a large supply of fake mice and twine."] = { 55 },
	["This historic piece of gnomish engineering was forced into retirement due to its extremely \"touchy\" gyroscometer."] = { 62 },
	["The Forsaken believe that without a purpose, even beasts of burden suffer in undeath."] = { 65, 66, 67 },
	["When fallen heroes are raised into undeath, so too are their horses."] = { 68, 80, 100 },
	["When Baron Rivendare became a champion of the Scourge, he condemned his favorite horse to join him in undeath."] = { 69 },
	["\"The kodo is the backbone of our people. Wherever the Horde goes - in trade, settlement, or war - there you will find the mighty kodo.\" - Harb Clawhoof"] = { 70, 71, 72, 74 },
	["An alpha member of the herd, this kodo is a prime example of the mighty creatures which thunder through Desolace."] = { 73, 102 },
	["Trained to withstand brutal hand-to-hand combat in the fiercest battlefields."] = { 75 },
	["Bred for their aggressive, unpredictable demeanor by the Kor'kron stablemasters, the Black War Kodos' trumpeting call signifies that blood will soon be shed."] = { 76 },
	["A properly accelerated gnome in battle is a thing of terrible beauty. - High Tinker Mekkatorque"] = { 77 },
	["The dwarves value their ram companions for their fearlessness charging into battle."] = { 78 },
	["Bred from the same vicious line of raptors which sired Ohgan and brought victory to the Gurubashi Empire."] = { 79 },
	["Like their distant nightsaber cousins, tigers are renowned for their razor-sharp claws, incredible agility, and love of being scratched behind the ears."] = { 81 },
	["Prized by Orgrimmar guards for their keen sense of smell."] = { 82 },
	["WARNING: It craves only fel energy. Not apples. It hates the seeds."] = { 83 },
	["Redeemed by the Light. Devoted to your cause."] = { 84 },
	["Some historians claim that this breed's misty grey coat is the result of ancient Highborne experiments conducted on nightsabers."] = { 85 },
	["Night elves raise frostsaber cubs from infancy, forging lifelong bonds of trust between rider and beast."] = { 87 },
	["We have made a lot of improvements, but they are still based on the Mekkatorque designs. -Milli Featherwhistle"] = { 88, 89, 90 },
	["Prized by horse breeders for their discipline and steadfastness."] = { 91 },
	["The Barak Tor'ol ram's thick bony skull and massive horns make it the ideal mount for charging through groups of armored enemies."] = { 94, 95, 96 },
	["Longtime allies of the trolls, these jungle hunters form a special bond with their masters. They become steed, guardian, and friend."] = { 97 },
	["Longtime allies of the trolls, these jungle hunters form a special bond with their masters. They become mount, guardian, and friend."] = { 98, 99 },
	["A rare albino of the species first spotted in Desolace. The centaur claim that a white kodo is a harbinger of doom."] = { 101 },
	["The wolves of the Horde are befriended, not domesticated."] = { 104, 105, 106 },
	["Rumor has it that this breed was named after the renowned archdruid Malfurion Stormrage."] = { 107 },
	["Raised in the Alterac Mountains by the Frostwolf Clan."] = { 108 },
	["The Stormpike clan's mount trainers have a tradition of etching their names onto the left horn of every battle ram they raise."] = { 109 },
	["This (relatively) domesticated silithid is at home only in the desert sands of Ahn'Qiraj."] = { 117, 118, 119, 120 },
	["Slow and steady might not always win you the race but it'll get you there... eventually."] = { 125 },
	["You raised this thing from a scaly pup - Mor'vek would be so proud. But he'd still make you clean up the mess it made in the corner."] = { 311 },
}) do
	for _, id in ipairs(ids) do FLAVOUR[id] = text end
end

local SKILLS = {
	[824] = "Horse Riding", [825] = "Wolf Riding", [826] = "Ram Riding", [828] = "Tiger Riding",
	[10861] = "Raptor Riding", [10906] = "Undead Horsemanship", [10907] = "Mechanostrider Piloting",
	[18995] = "Kodo Riding", [1285849] = "Galestrider Riding", [33388] = "Apprentice Riding", [33391] = "Journeyman Riding",
}

local SOURCES = {}
local function add(ids, source)
	for _, id in ipairs(ids) do SOURCES[id] = source end
end

-- Racial stables. The race itself gets its first mount of each speed free from
-- a quest, and everyone else needs to be Exalted. `at` is a map and the
-- seller's place on it.
local function stable(side, race, faction, name, first, from, at, slow, fast)
	add(slow, { side = side, race = race, faction = faction, standing = name, gold = 20, discount = true, quest = first, from = from, at = at })
	add(fast, { side = side, race = race, faction = faction, standing = name, gold = 200, discount = true, quest = "An Epic Ride", from = from, at = at })
end
stable("Alliance", "Human", 72, "Stormwind", "Your First Horse",
	"Katie Hunter, Eastvale in Elwynn Forest", { 1429, 84.0, 65.4 }, { 6, 11, 18 }, { 91, 92, 93 })
stable("Alliance", "Human", 72, "Stormwind", "Your First Horse",
	"Unger Statforth, Menethil Harbor in Wetlands", { 1437, 8.6, 54.4 }, { 9 }, {})
stable("Alliance", "Dwarf", 47, "Ironforge", "Your First Riding Ram",
	"Veron Amberstill, Amberstill Ranch in Dun Morogh", { 1426, 63.4, 50.6 }, { 21, 24, 25 }, { 94, 95, 96 })
stable("Alliance", "Gnome", 54, "Gnomeregan Exiles", "Your First Mechanostrider",
	"Milli Featherwhistle, Steelgrill's Depot in Dun Morogh", { 1426, 49.0, 48.0 }, { 39, 40, 57, 58 }, { 88, 89, 90 })
stable("Alliance", "NightElf", 69, "Darnassus", "Your First Feline Friend",
	"Lelanai, Cenarion Enclave in Darnassus", { 1457, 38.3, 15.3 }, { 26, 31, 34, 2995 }, { 85, 87, 107 })
stable("Horde", "Orc", 76, "Orgrimmar", "Your First Riding Wolf",
	"Ogunaro Wolfrunner, Valley of Honor in Orgrimmar", { 1454, 69.4, 12.4 }, { 12, 14, 19, 20 }, { 104, 105, 106 })
stable("Horde", "Troll", 530, "Darkspear Trolls", "Your First Riding Raptor",
	"Zjolnir, Sen'jin Village in Durotar", { 1411, 55.2, 75.6 }, { 27, 36, 38 }, { 97, 98, 99 })
stable("Horde", "Tauren", 81, "Thunder Bluff", "Your First Riding Kodo",
	"Harb Clawhoof, Bloodhoof Village in Mulgore", { 1412, 47.6, 58.4 }, { 71, 72, 3037 }, { 101, 102, 103 })
stable("Horde", "Tauren", 81, "Thunder Bluff", "Your First Riding Kodo",
	"Tylana Clawhoof, Stonetalon Mountains", { 1442, 46.2, 59.8 }, { 3089 }, {})
stable("Horde", "Scourge", 68, "Undercity", "A Steed in Death as They Were in Life",
	"Zachariah Post, Brill in Tirisfal Glades", { 1420, 59.8, 52.6 }, { 65, 66, 67, 3038 }, { 68, 100, 2996 })
local GENN, ZEPHRAS = "Genn Fairweather, Zephras Isle", { 2521, 53.8, 81.2 }
-- The discount there is for standing with the High Order or the Windshapers.
local function galestriders(ids, gold, free)
	local function seller(faction) return { gold = gold, discount = true, faction = faction, free = free, from = GENN, at = ZEPHRAS } end
	add(ids, { Alliance = seller(2779), Horde = seller(2778) })
end
galestriders({ 2955, 2958, 2997 }, 20, "free for Skyborne with Your First Riding Galestrider")
galestriders({ 2952, 2954, 2998 }, 200, "free for Skyborne with An Epic Ride")

add({ 75, 77, 78, 81 }, { side = "Alliance", gold = 100, rank = "Commander (PvP rank 11)",
	from = "Lieutenant Karter, Champions' Hall in Stormwind", at = { 1453, 74.6, 67.6 } })
add({ 76, 79, 80, 82 }, { side = "Horde", gold = 100, rank = "Lieutenant General (PvP rank 11)",
	from = "Raider Bork, Hall of Legends in Orgrimmar" })

add({ 55 }, { side = "Alliance", gold = 200, faction = 589, standing = "Wintersaber Trainers",
	from = "Rivern Frostwind, Frostsaber Rock in Winterspring", at = { 1452, 49.8, 9.8 } })
add({ 109 }, { side = "Alliance", gold = 200, faction = 730, standing = "Stormpike Guard",
	from = "Thanthaldis Snowgleam, Alterac Mountains", at = { 1416, 39.6, 81.6 } })
add({ 108 }, { side = "Horde", gold = 200, faction = 729, standing = "Frostwolf Clan",
	from = "Jekyll Flandring, Alterac Mountains", at = { 1416, 62.8, 59.4 } })
add({ 311 }, { side = "Horde", gold = 200, faction = 630, standing = "Ravasaur Trainers",
	from = "Mor'vek, Un'Goro Crater", at = { 1449, 71.4, 73.8 } })
add({ 3117 }, { gold = 200, faction = 2819, standing = "The Watchers", level = 60, skill = 33391,
	from = "Nelanna Keeneye, by the Barrow Deeps in Winterspring", at = { 1452, 52.8, 40.4 } })
add({ 3067 }, {
	Alliance = { cost = "6,000 Merchant's Favor", faction = 2586, standing = "Azeroth Commerce Authority",
		from = "Huey Sunnydale, Three Corners in Redridge Mountains", at = { 1433, 8.4, 72.0 } },
	Horde = { cost = "6,000 Merchant's Favor", faction = 2587, standing = "Durotar Supply and Logistics",
		from = "Okamache, west of the Crossroads in the Barrens", at = { 1413, 49.6, 28.8 } },
})
add({ 3085 }, { cost = "55 Legacy Points", from = "The Legacy reward track" })
add({ 125 }, { cost = "The winning bid, from 3,000 gold", from = "Black Market Auction House, Powderfuse Port in Riverglades" })

local LUCK = "A lucky drop"
add({ 69 }, { cost = LUCK, from = "Baron Rivendare in Stratholme" })
add({ 110 }, { cost = LUCK, from = "Bloodlord Mandokir in Zul'Gurub" })
add({ 111 }, { cost = LUCK, from = "High Priest Thekal in Zul'Gurub" })
add({ 117, 118, 119, 120 }, { cost = LUCK, from = "The Temple of Ahn'Qiraj, and only rides there" })
add({ 3129 }, { cost = LUCK, level = 60, skill = 33391, from = "The Wild King in Hyjal Summit" })

add({ 3111 }, { cost = "A Forever upgrade, Skyborne Heroic Pack or higher", from = "Battle.net Shop" })
add({ 3130 }, { cost = "A Forever upgrade, Skyborne Epic Pack or higher", from = "Battle.net Shop" })

local QUEST = "A class quest"
add({ 17 }, { class = "WARLOCK", cost = QUEST, level = 40, from = "Strahad Farsan, Ratchet" })
add({ 83 }, { class = "WARLOCK", cost = "A long class quest, with materials to buy", level = 60, from = "Mor'zul Bloodbringer, Burning Steppes", at = { 1428, 12.6, 31.6 } })
add({ 41 }, { class = "PALADIN", side = "Alliance", cost = QUEST, level = 40, from = "Duthorian Rall, Cathedral of Light in Stormwind" })
add({ 84 }, { class = "PALADIN", side = "Alliance", cost = "A long class quest, 350 gold and materials", level = 60, from = "Lord Grayson Shadowbreaker, Stormwind" })
add({ 2923 }, { class = "PALADIN", side = "Horde", cost = QUEST, level = 40, from = "Danitha Morr, Tirisfal Glades", at = { 1420, 22.0, 44.6 } })
add({ 3001 }, { class = "PALADIN", side = "Horde", cost = "A long class quest, 350 gold and materials", level = 60, from = "Danitha Morr, Tirisfal Glades", at = { 1420, 22.0, 44.6 } })

local STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local HONORED, EXALTED = 6, 8

local function secret(value) return issecretvalue and issecretvalue(value) or false end
local function unmet(text) return "|cffff6b5e" .. text .. "|r" end

local function side() return UnitFactionGroup and UnitFactionGroup("player") or nil end

local function sourceOf(id)
	local source = SOURCES[id]
	return source and (source[side() or ""] or source)
end

-- Learning to ride. Prices, levels and trainers are the same for every race;
-- Honored with your own race's faction takes 10% off.
local RIDING = { { rank = 75, name = "Apprentice", gold = 100, level = 40 }, { rank = 150, name = "Journeyman", gold = 1000, level = 60 } }
local TRAINERS = {
	Human = { 72, "Randal Hunter, Eastvale in Elwynn Forest" }, Dwarf = { 47, "Ultham Ironhorn, Amberstill Ranch in Dun Morogh" },
	Gnome = { 54, "Binjy Featherwhistle, Steelgrill's Depot in Dun Morogh" }, NightElf = { 69, "Jartsam, Cenarion Enclave in Darnassus" },
	Orc = { 76, "Kildar, Valley of Honor in Orgrimmar" }, Troll = { 530, "Xar'Ti, Sen'jin Village in Durotar" },
	Tauren = { 81, "Kar Stormsinger, Bloodhoof Village in Mulgore" }, Scourge = { 68, "Velma Warnam, Brill in Tirisfal Glades" },
}
local SKYBORNE = { Alliance = { 2779, GENN }, Horde = { 2778, GENN } }
local TAUGHT = { PALADIN = true, WARLOCK = true } -- their mount quests teach riding
local NO_SKILL = { [117] = true, [118] = true, [119] = true, [120] = true, [125] = true }

-- Your standing, or nil when the client doesn't say.
local function reaction(faction)
	local info = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(faction)
	local value = info and info.reaction
	if type(value) ~= "number" or secret(value) then return end
	return value
end

-- The race mount sellers take 10% off from Honored, and no more at Revered or
-- Exalted. A mount you must be Exalted to buy always comes at that price.
local function priceOf(source, now, exalted)
	if source.cost then return source.cost end
	if not source.discount then return source.gold .. " gold" end
	local less = source.gold * 0.9
	if exalted or (now and now >= HONORED) then return ("%d gold (%d less 10%%)"):format(less, source.gold) end
	return ("%d gold (%d at Honored)"):format(source.gold, less)
end

local function costOf(source)
	local now = source.faction and reaction(source.faction)
	if source.free then return ("%s, or %s"):format(priceOf(source, now), source.free) end
	if source.race and select(2, UnitRace("player")) == source.race then
		return ("%s, or free with %s"):format(priceOf(source, now), source.quest)
	end
	if not source.standing then return priceOf(source, now) end
	local text = "Exalted with " .. source.standing
	if now and now < EXALTED then
		text = unmet(("%s (you're %s)"):format(text, _G["FACTION_STANDING_LABEL" .. now] or STANDINGS[now] or "not there yet"))
	end
	return priceOf(source, now, true) .. " and " .. text
end

-- Anything you don't have yet is in red, like an item's tooltip.
local function needsOf(source, item)
	local list = {}
	local level, skill = item and item[2] or source and source.level, item and item[3] or source and source.skill
	if level then
		local mine, text = UnitLevel("player"), "Level " .. level
		list[1] = (type(mine) == "number" and not secret(mine) and mine < level) and unmet(text) or text
	end
	if skill then
		list[#list + 1] = ns.isSpellKnownSafe(skill) and SKILLS[skill] or unmet(SKILLS[skill])
	end
	if source and source.rank then list[#list + 1] = source.rank end
	return #list > 0 and table.concat(list, ", ") or nil
end

local function gold(amount) -- 1100 as 1,100
	return (tostring(math.floor(amount)):gsub("^(%d+)(%d%d%d)$", "%1,%2"))
end

-- The riding skill a mount still needs: what it costs, how much of that you
-- have (0 to 1) and who teaches it. Nothing once you can ride it.
function Lore.Riding(mount)
	if NO_SKILL[mount.id] then return end
	local have, need = ns.Mounts.RidingRank(), ns.Mounts.Speed(mount) >= 100 and 150 or 75
	local names, levels, price = {}, {}, 0
	for _, step in ipairs(RIDING) do
		if have < step.rank and need >= step.rank then
			names[#names + 1], levels[#levels + 1], price = step.name, step.level, price + step.gold
		end
	end
	if #names == 0 then return end
	local trainer = TRAINERS[select(2, UnitRace("player")) or ""] or SKYBORNE[side() or ""]
	local now = trainer and reaction(trainer[1])
	local honored = now ~= nil and now >= HONORED
	local pay = honored and price * 0.9 or price
	local text = ("%s, %s gold"):format(table.concat(names, " and "), gold(pay))
	if not honored then text = ("%s (%s at Honored)"):format(text, gold(price * 0.9)) end
	local money = GetMoney and GetMoney()
	if type(money) ~= "number" or secret(money) then money = nil end
	local hint = ("Learn it at level %s."):format(table.concat(levels, " and "))
	if trainer then hint = hint .. "\nFrom " .. trainer[2] .. "." end
	if TAUGHT[select(2, UnitClass("player"))] then hint = hint .. "\nYour class quest can teach it for free." end
	if money then hint = ("You have %s of the %s gold.\n%s"):format(gold(money / 10000), gold(pay), hint) end
	return { text = text, part = money and math.min(1, money / 10000 / pay), hint = hint }
end

-- When a mount joined the game. Forever's own start at 2800 in the journal.
local LATER = { [125] = "Burning Crusade", [311] = "Wrath of the Lich King" }
local function era(id) return LATER[id] or id >= 2800 and "WoW Forever" or "Classic" end

-- Everything known about a mount. The journal's own words win if Blizzard
-- ever fills them in.
function Lore.Get(mount)
	local source, item = sourceOf(mount.id), ITEMS[mount.id]
	return {
		cost = source and costOf(source), needs = needsOf(source, item),
		from = source and source.from or mount.source or "Not known yet", at = source and source.at,
		flavour = mount.description or FLAVOUR[mount.id],
		item = item and item[1], side = source and source.side or mount.side,
		class = source and source.class, era = era(mount.id),
	}
end

-- Whether an unowned mount belongs in this character's Stable: not one for
-- another class or side, or one nobody has found a way to get.
function Lore.Obtainable(id)
	local source = sourceOf(id)
	if not (source and source.from) then return false end
	local _, class = UnitClass("player")
	return (not source.class or source.class == class) and (not source.side or source.side == side())
end

-- For the tests.
Lore.ITEMS, Lore.SOURCES, Lore.SKILLS, Lore.TRAINERS = ITEMS, SOURCES, SKILLS, TRAINERS
