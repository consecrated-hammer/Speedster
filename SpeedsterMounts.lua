local _, ns = ...

-- Mounts on the speed key: which mounts can be ridden, which one a press
-- rides, and what Speedster remembers. Tap rides, hold opens the wheel
-- (SpeedsterMountWheel.lua). Nothing here touches a protected frame; the core
-- asks Payload() what its secure buttons should run during a press.
local M = {}
ns.Mounts = M
local D = ns.Client -- what's particular to this client

local RANDOM, FAVOURITE = "random", "favourite"
M.RANDOM, M.FAVOURITE = RANDOM, FAVOURITE

local DEFAULTS = {
	enabled = true, dismount = true, fastest = true, new_place = "LEARNED",
	hold = 0.25, card = false, card_seconds = 8, learn_after = 3, learn_own = true,
	scope = "zone", copy = true, wheel_scale = 1, wheel_at = "CURSOR", details = true,
	stable_sort = "FAVOURITE", stable_turn = false, stable_scene = "FAMILY", stable_view = D.retail and "GRID" or "CARDS", stable_folded = false, stable_riding = true, stable_minimap = true,
	journal = "STABLE",
}
if D.retail then
	for key, value in pairs({ fly = true, water = true, ground_only = false, air_dismount = false, wheel_most = 12, wheel_rows = true,
		repair = false, repair_at = 30, repair_mount = 0 }) do DEFAULTS[key] = value end
end
local NEW_PLACE = { LEARNED = true, FAVOURITE = true, RANDOM = true, WHEEL = true }
local STABLE_SORT = { FAVOURITE = true, RIDDEN = true, FASTEST = true, KIND = true, NAME = true }
local STABLE_SCENE = { STABLE = true, FAMILY = true, NONE = true }
local JOURNAL = { BUTTON = true, STABLE = true, NONE = true }
local STABLE_VIEW = { CARDS = true, GRID = true }
local SCOPES = { once = true, zone = true, group = true, all = true }
local LISTS = { "rules", "origins", "counts", "streaks", "favourites", "hidden", "ridden", "chances", "answered" }

M.families = D.families

local collected, everyone -- cached journal rows, dropped when the collection changes
local practice        -- session-only sandbox: sample mounts, nothing summoned or saved
local press           -- the speed-key press in progress
local sawDown         -- its key-down has been handled
local waiting         -- a summon whose mount hasn't appeared yet
local UNKNOWN = -1    -- already mounted after a loading screen, on what we can't tell yet
local riding          -- the mount being ridden, by id
local rechecking
local lastRandom

local function secret(value) return issecretvalue and issecretvalue(value) or false end

-- A client yes/no, or `unknown` when it's missing or unreadable.
local function ask(fn, unknown, ...)
	if type(fn) ~= "function" then return unknown end
	local value = fn(...)
	if secret(value) then return unknown end
	return value and true or false
end

function M.cfg() return ns.db and ns.db.mounts end
local function data() return practice or M.cfg() end
M.data = data

function M.InitDB(db)
	if type(db.mounts) ~= "table" then db.mounts = {} end
	local cfg = db.mounts
	-- 2.2.1 opens the Stable from Mounts and leaves the card off. Earlier
	-- versions saved their defaults, so everyone moves over once. A journal left
	-- alone was a choice, and stays.
	if not cfg.stable_first then
		cfg.stable_first = true
		if cfg.journal == "BUTTON" then cfg.journal = "STABLE" end
		cfg.card = false
	end
	for key, value in pairs(DEFAULTS) do
		if type(cfg[key]) ~= type(value) then cfg[key] = value end
	end
	for _, key in ipairs(LISTS) do
		if type(cfg[key]) ~= "table" then cfg[key] = {} end
	end
	if D.retail then
		-- Druids swim in Travel Form, so theirs starts off.
		if type(cfg.swim) ~= "boolean" then cfg.swim = select(2, UnitClass("player")) ~= "DRUID" end
		cfg.wheel_most = math.max(6, math.min(24, cfg.wheel_most))
		cfg.repair_at = math.max(5, math.min(95, cfg.repair_at))
	end
	if not NEW_PLACE[cfg.new_place] then cfg.new_place = DEFAULTS.new_place end
	if not SCOPES[cfg.scope] then cfg.scope = DEFAULTS.scope end
	if not STABLE_SORT[cfg.stable_sort] then cfg.stable_sort = DEFAULTS.stable_sort end
	if not STABLE_SCENE[cfg.stable_scene] then cfg.stable_scene = DEFAULTS.stable_scene end
	if not STABLE_VIEW[cfg.stable_view] then cfg.stable_view = DEFAULTS.stable_view end
	if not JOURNAL[cfg.journal] then cfg.journal = DEFAULTS.journal end
	cfg.practice_mounts = nil -- a setting in early dev builds
	if cfg.wheel_at ~= "SCREEN" then cfg.wheel_at = "CURSOR" end
	cfg.hold = math.max(0.15, math.min(0.6, cfg.hold))
	cfg.card_seconds = math.max(3, math.min(20, cfg.card_seconds))
	cfg.wheel_scale = math.max(0.7, math.min(1.4, cfg.wheel_scale))
end

-- Mounts ---------------------------------------------------------------

-- `any` reads the ones this character can't have too, for looking through.
local function readMount(id, sample, any)
	local name, spell, icon, _, usable, origin, _, _, faction, hide, owned = C_MountJournal.GetMountInfoByID(id)
	if secret(name) or secret(owned) or not name then return end
	if not any and (hide or name:find("[PH]", 1, true)) then return end
	local unfinished = name:find("[PH]", 1, true) and true or nil -- Blizzard's placeholder tag
	name = name:gsub("%s*%[PH%]%s*", " "):match("^%s*(.-)%s*$")
	if not sample and not owned then return end
	local side = UnitFactionGroup and UnitFactionGroup("player")
	if not any and faction ~= nil and ((faction == 0 and side == "Alliance") or (faction == 1 and side == "Horde")) then return end
	local display, description, source, _, typeID, scene = C_MountJournal.GetMountInfoExtraByID(id)
	if not display and C_MountJournal.GetMountAllCreatureDisplayInfoByID then
		local all = C_MountJournal.GetMountAllCreatureDisplayInfoByID(id)
		display = all and all[1] and all[1].creatureDisplayID
	end
	-- Forever leaves these blank so far.
	local function words(text) return not secret(text) and type(text) == "string" and text:find("%S") and text or nil end
	return { id = id, name = name, icon = icon, spell = not secret(spell) and spell or nil, missing = not owned or nil, unfinished = unfinished,
		description = words(description), source = words(source), side = faction == 0 and "Horde" or faction == 1 and "Alliance" or nil, usable = not secret(usable) and usable or false,
		display = display, scene = scene, type = typeID,
		origin = not secret(origin) and origin or nil, family = D.Family(id, typeID) }
end

local function byName(a, b)
	if a.name ~= b.name then return a.name < b.name end
	return a.id < b.id
end

function M.DevBuild() return tostring(ns.HammerCore.VERSION_TEXT):find("-dev", 1, true) ~= nil end
-- Practising with just the mounts this character owns shows the wheel as it
-- will be: /speedster practice mine.
function M.PracticeOwn() return practice ~= nil and practice.own end

-- Every mount this character owns, by name. In practice, every mount its
-- faction could own, unless it was asked for just these.
function M.Collected()
	if not (C_MountJournal and C_MountJournal.GetMountIDs) then return {} end
	if collected then return collected end
	local list = {}
	for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
		local listed = not D.retail or not ns.MountLore.NOT_A_MOUNT[id] and ns.MountLore.Obtainable(id)
		local mount = listed and readMount(id, practice ~= nil and not M.PracticeOwn())
		if mount then
			mount.missing, mount.borrowed = nil, mount.missing -- practice lends you the ones you don't own
			list[#list + 1] = mount
		end
	end
	table.sort(list, byName)
	-- The journal can be empty for a moment after login; don't remember that.
	if #list > 0 then collected = list end
	return list
end

-- For the Stable: the same, then every other mount. Those are marked `missing`,
-- and `unreachable` too when this character can't get one. Neither ever reaches
-- the wheel, a pick or learning.
function M.Everyone()
	if everyone then return everyone end
	local list, have = {}, {}
	for index, mount in ipairs(M.Collected()) do list[index], have[mount.id] = mount, true end
	if ns.MountLore and C_MountJournal and C_MountJournal.GetMountIDs and not (practice and not M.PracticeOwn()) then
		for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
			if not have[id] and not ns.MountLore.NOT_A_MOUNT[id] then
				local mount = ns.MountLore.Obtainable(id) and readMount(id, true)
				if not mount then
					mount = readMount(id, true, true)
					if mount then
						mount.unreachable = true
						-- The account has it, but it's another class's to ride.
						if D.retail and not mount.missing and not ns.MountLore.Obtainable(id) then mount.missing, mount.owned = true, true end
					end
				end
				if mount and mount.missing then list[#list + 1] = mount end
			end
		end
		table.sort(list, byName)
	end
	if #list > 0 then everyone = list end
	return list
end

local rideable -- Retail's answers for this frame: it can have a thousand mounts to ask about
function M.Forget() collected, everyone, rideable = nil, nil, nil end

function M.Find(id)
	for _, mount in ipairs(M.Collected()) do
		if mount.id == id then return mount end
	end
end

-- A mount by ID, even one this character doesn't have any more. The second
-- value is whether it's theirs to ride.
function M.Known(id)
	local mount = M.Find(id)
	if mount then return mount, true end
	return C_MountJournal and C_MountJournal.GetMountInfoByID and readMount(id, true, true) or nil, false
end

function M.IsFavourite(mount)
	local own = data().favourites[mount.id]
	if own ~= nil then return own end
	-- Asked every time, since a star can change in the journal at any moment.
	local starred = select(7, C_MountJournal.GetMountInfoByID(mount.id))
	return not secret(starred) and starred and true or false
end

function M.SetFavourite(mount, value) data().favourites[mount.id] = value and true or false end
function M.SetHidden(mount, value) data().hidden[mount.id] = value and true or nil end
function M.IsHidden(mount) return data().hidden[mount.id] == true end

-- How many times likelier than the rest a random pick makes this mount.
M.CHANCES = { 1, 2, 3, 5 }
function M.Chance(mount)
	local chance = data().chances[mount.id]
	for _, known in ipairs(M.CHANCES) do if chance == known then return chance end end
	return 1
end
function M.SetChance(mount, chance) data().chances[mount.id] = chance ~= 1 and chance or nil end

-- The two classes whose movement forms stop them mounting.
local function shifter()
	local _, class = UnitClass("player")
	return class == "DRUID" or class == "SHAMAN"
end

local function inForm()
	if not shifter() then return false end
	if type(GetShapeshiftForm) ~= "function" then return false end
	local form = GetShapeshiftForm()
	return not secret(form) and type(form) == "number" and form > 0
end

local function askRide(mount)
	local usable
	if C_MountJournal.GetMountUsabilityByID then usable = C_MountJournal.GetMountUsabilityByID(mount.id, true)
	else usable = select(5, C_MountJournal.GetMountInfoByID(mount.id)) end
	if secret(usable) then return false end
	local ridden = M.cfg().ridden
	if usable then ridden[mount.id] = true; return true end
	-- A form makes every mount unusable until the press cancels it, so go by
	-- what this character could ride before shifting.
	return inForm() and ridden[mount.id] == true
end

local function canRide(mount)
	if practice then return true end
	if not D.retail then return askRide(mount) end
	local now = GetTime()
	if not rideable or rideable.at ~= now then rideable = { at = now } end
	if rideable[mount.id] == nil then rideable[mount.id] = askRide(mount) end
	return rideable[mount.id]
end

local function speedOf(mount, best) return D.Speed(mount.type, best) end
M.Speed = not D.retail and function(mount) return speedOf(mount) end or nil

-- Retail mounts differ in where they go, not how fast: "fly", "ground" or
-- "water" for the ones made for it.
M.KIND_NAMES = { fly = "Flying", ground = "Ground", water = "Aquatic" }
function M.Kind(mount)
	local able = D.Able(mount.type)
	return able.fly and "fly" or able.ground and "ground" or "water"
end
function M.KindText(mount)
	local able, kind = D.Able(mount.type), M.Kind(mount)
	return M.KIND_NAMES[kind] .. (kind ~= "water" and able.water and " and swimming" or "")
end

-- Whether this character has learned to ride, mount or no mount.
local RIDING_SKILL, RIDING_SPELLS = 762, D.RIDING_SPELLS
-- 75 rides the slower mounts and 150 every mount.
function M.RidingRank()
	local best = 0
	for index, spell in ipairs(RIDING_SPELLS) do
		if ns.isSpellKnownSafe(spell) then best = index * 75 end
	end
	local info = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(RIDING_SKILL)
	local rank = info and info.rank
	if type(rank) == "number" and not secret(rank) then best = math.max(best, rank) end
	return best
end
function M.CanRide() return M.RidingRank() > 0 end

-- Every ride counts as in town, out of it or under water.
function M.Rides(mount)
	local counts = data().counts
	return (counts.town and counts.town[mount.id] or 0) + (counts.wild and counts.wild[mount.id] or 0)
		+ (counts.water and counts.water[mount.id] or 0)
end

-- Retail: the mounts made for where you are. Without one it's all of them, so
-- the key always has something to ride.
local function submerged() return D.retail and M.cfg().water and ask(IsSubmerged, false) end
local function flyable() return ask(IsFlyableArea, false) or ask(IsAdvancedFlyableArea, false) end
local function suited(list)
	local cfg, wet = M.cfg(), submerged()
	local fly = not wet and flyable()
	local function keep(from, test)
		local out = {}
		for _, mount in ipairs(from) do if test(D.Able(mount.type)) then out[#out + 1] = mount end end
		return #out > 0 and out or from
	end
	if wet then return keep(list, function(able) return able.water end) end
	list = keep(list, function(able) return able.ground or able.fly end)
	if fly and cfg.fly then return keep(list, function(able) return able.fly end) end
	if not fly and cfg.ground_only then return keep(list, function(able) return not able.fly end) end
	return list
end

-- Under water with something to ride there. It counts as a place of its own,
-- so a seahorse never takes over from the mount you ride on land.
function M.Diving()
	if not submerged() then return false end
	for _, mount in ipairs(M.Collected()) do
		if D.Able(mount.type).water and not M.IsHidden(mount) and canRide(mount) then return true end
	end
	return false
end

-- What can be ridden right now. `all` includes slower mounts, and `anywhere`
-- what could be ridden if you weren't indoors, say.
function M.Usable(all, anywhere)
	local list, best = {}, nil
	for _, mount in ipairs(M.Collected()) do
		if not M.IsHidden(mount) and (canRide(mount) or anywhere and M.cfg().ridden[mount.id]) then
			list[#list + 1] = mount
			if not D.retail and mount.type ~= D.MATCHES_RIDING then best = math.max(best or 0, speedOf(mount)) end
		end
	end
	if D.retail then return (all or anywhere) and list or suited(list) end
	if all or not M.cfg().fastest or not best then return list end
	local fast = {}
	for _, mount in ipairs(list) do
		if speedOf(mount, best) == best then fast[#fast + 1] = mount end
	end
	return fast
end

-- What you can choose for yourself here. Retail's automatic picks keep to the
-- mounts made for the place, but you may want your saber where you could fly.
-- Seahorses still wait for water, and under water there's nothing else.
function M.Offered()
	if not D.retail or M.Diving() then return M.Usable() end
	local list = {}
	for _, mount in ipairs(M.Usable(true)) do
		local able = D.Able(mount.type)
		if able.ground or able.fly then list[#list + 1] = mount end
	end
	return #list > 0 and list or M.Usable()
end

-- Repairs ----------------------------------------------------------------

-- The repair mounts this character owns, by name.
function M.Repairers()
	local list = {}
	for _, mount in ipairs(M.Collected()) do
		if D.REPAIRS and D.REPAIRS[mount.id] then list[#list + 1] = mount end
	end
	return list
end

-- How much is left of your most worn item, from 0 to 100, or nil with nothing
-- on that wears.
function M.Durability()
	local worst
	for slot = 1, 19 do
		local left, most = GetInventoryItemDurability(slot)
		if not secret(left) and not secret(most) and left and most and most > 0 then
			worst = math.min(worst or 100, left / most * 100)
		end
	end
	return worst
end

-- The repair mount, once your gear is worn enough to want it. The one you
-- chose, or any of them if it can't be ridden here.
function M.Repair()
	local cfg = M.cfg()
	if not D.REPAIRS or not cfg.repair or M.Diving() then return end
	local worn = M.Durability()
	if not worn or worn > cfg.repair_at then return end
	local first
	for _, mount in ipairs(M.Repairers()) do
		if canRide(mount) then
			if mount.id == cfg.repair_mount then first = mount; break end
			first = first or mount
		end
	end
	if first then return first, ("Time for repairs, %d%% left"):format(math.floor(worn)) end
end

-- Places ---------------------------------------------------------------

-- The zone the player would name: buildings, caves and floors belong to the
-- zone around them.
function M.Zone()
	if not (C_Map and C_Map.GetBestMapForUnit) then return end
	local start = C_Map.GetBestMapForUnit("player")
	if secret(start) or not start then return end
	local id, zone, continent = start, nil, nil
	for _ = 1, 8 do
		local info = C_Map.GetMapInfo(id)
		if not info then break end
		if info.mapType == 3 and not zone then zone = id end
		if info.mapType == 2 then continent = id; break end
		if not info.parentMapID or info.parentMapID == 0 then break end
		id = info.parentMapID
	end
	return zone or start, continent
end

function M.ZoneName(id)
	local info = id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
	return info and info.name or "this zone"
end

-- Every zone in the world by name, for choosing one you aren't in. Zones you
-- already have something set for are always there.
local ZONE = 3
function M.Zones()
	local seen, list = {}, {}
	local function add(id)
		if not id or seen[id] then return end
		seen[id] = true
		list[#list + 1] = { id = id, name = M.ZoneName(id) }
	end
	local all = C_Map and C_Map.GetMapChildrenInfo and C_Map.GetMapChildrenInfo(D.WORLD, ZONE, true)
	for _, info in ipairs(all or {}) do add(info.mapID) end
	for _, source in ipairs({ data().rules, data().counts }) do
		for key in pairs(source) do add(tonumber(key:match("^zone:(%d+)$"))) end
	end
	add((M.Zone()))
	-- Two zones can share a name, like both Nagrands.
	local named = {}
	for _, zone in ipairs(list) do named[zone.name] = (named[zone.name] or 0) + 1 end
	for _, zone in ipairs(list) do
		if named[zone.name] > 1 then
			local info = C_Map.GetMapInfo(zone.id)
			local parent = info and info.parentMapID and C_Map.GetMapInfo(info.parentMapID)
			if parent and parent.name then zone.name = ("%s (%s)"):format(zone.name, parent.name) end
		end
	end
	table.sort(list, function(a, b)
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	return list
end

-- How many places a mount is set for.
function M.Places(mount)
	local n = 0
	for _, choice in pairs(data().rules) do if choice == mount.id then n = n + 1 end end
	return n
end

local function grouped() return ask(IsInGroup, false) end

-- The place a mount can be remembered for where you're standing.
local function placeKey()
	if M.Diving() then return "water" end
	local zone = M.Zone()
	return zone and "zone:" .. zone or nil
end

local function contexts()
	local zone, continent = M.Zone()
	local list, key = {}, placeKey()
	if key == "water" then return { { key, 6 } }, key end
	if zone then list[#list + 1] = { "zone:" .. zone, 6 } end
	if continent then list[#list + 1] = { "land:" .. continent, 1 } end
	if grouped() then list[#list + 1] = { "group", 2 } end
	list[#list + 1] = { ask(IsResting, false) and "town" or "wild", 1 }
	if GetGameTime then
		local hour = GetGameTime()
		if not secret(hour) and type(hour) == "number" then
			list[#list + 1] = { (hour >= 6 and hour < 18) and "day" or "night", 1 }
		end
	end
	return list, key
end

-- Learning ---------------------------------------------------------------

-- Likeliest first. Rides here count most, then the same kind of mount here,
-- then company, time and place. Counts level off, so an old habit never
-- drowns out a new place.
function M.Rank(list)
	local counts, where, key = data().counts, contexts()
	local kin, scores = {}, {}
	local here = key and counts[key] or {}
	for _, mount in ipairs(M.Collected()) do
		if here[mount.id] then kin[mount.family] = (kin[mount.family] or 0) + here[mount.id] end
	end
	for _, mount in ipairs(list) do
		local score = M.IsFavourite(mount) and 1 or 0
		for _, context in ipairs(where) do
			local n = counts[context[1]] and counts[context[1]][mount.id] or 0
			score = score + context[2] * n / (n + 3)
		end
		local n = kin[mount.family] or 0
		scores[mount] = score + 2 * n / (n + 3)
	end
	local ranked = {}
	for index, mount in ipairs(list) do ranked[index] = mount end
	table.sort(ranked, function(a, b)
		if scores[a] ~= scores[b] then return scores[a] > scores[b] end
		return byName(a, b)
	end)
	return ranked, scores
end

-- Your history with a mount: its rides and how many were here, the places it's
-- remembered for, and how many more rides in a row would add this zone.
function M.Usage(mount)
	local rules, counts, key, places = data().rules, data().counts, placeKey(), {}
	for scope, choice in pairs(rules) do
		if choice == mount.id then places[#places + 1] = M.ScopeText(scope) end
	end
	table.sort(places)
	if #places > 3 then places = { places[1], places[2], (#places - 2) .. " more places" } end
	local total, here = M.Rides(mount), key and counts[key] and counts[key][mount.id] or 0
	local use = { total = total, here = here }
	if total > 0 then use.rides = ("Ridden %d time%s, %d here"):format(total, total == 1 and "" or "s", here) end
	if #places > 0 then use.places = "Your mount " .. table.concat(places, ", ") end
	local streak, after = key and data().streaks[key], M.cfg().learn_after
	if streak and streak.id == mount.id and not rules[key] and M.cfg().new_place == "LEARNED" and streak.n < after then
		local left = after - streak.n
		use.learning = ("%d more ride%s in a row to remember it here"):format(left, left == 1 and "" or "s")
	end
	return use
end

-- What Speedster knows about a mount, for the wheel: a line under
-- its name, then a list.
function M.Details(mount)
	local sub = D.retail and M.KindText(mount) or mount.type == D.MATCHES_RIDING and "Speed follows your riding skill" or ("+%d%% speed"):format(speedOf(mount))
	local lines, use = {}, M.Usage(mount)
	if M.IsFavourite(mount) then lines[1] = "Favourite" end
	lines[#lines + 1] = use.places
	lines[#lines + 1] = use.rides or "Not ridden yet"
	lines[#lines + 1] = use.learning
	return sub, lines
end

local function pickRandom(list, favourites)
	local pool = {}
	for _, mount in ipairs(list) do
		if not favourites or M.IsFavourite(mount) then pool[#pool + 1] = mount end
	end
	if #pool == 0 then pool = list end
	-- Never the same one twice running, unless you've asked to see more of it.
	if #pool > 1 then
		for index, mount in ipairs(pool) do
			if mount.id == lastRandom and M.Chance(mount) == 1 then
				local rest = {}
				for i, other in ipairs(pool) do if i ~= index then rest[#rest + 1] = other end end
				pool = rest
				break
			end
		end
	end
	local total = 0
	for _, mount in ipairs(pool) do total = total + M.Chance(mount) end
	if total == 0 then return end
	local roll = math.random(total)
	for _, mount in ipairs(pool) do
		roll = roll - M.Chance(mount)
		if roll <= 0 then lastRandom = mount.id; return mount end
	end
end

-- The share of random picks a mount gets over time, from 0 to 1, or nil when
-- random can't pick it. An ordinary mount sits out the pick after its own,
-- which leaves the boosted ones a little more.
function M.Odds(mount, favourites)
	local total, boosted, plain, found = 0, 0, 0, false
	local list = M.Usable(false, true)
	for _, other in ipairs(D.retail and suited(list) or list) do
		if not favourites or M.IsFavourite(other) then
			local chance = M.Chance(other)
			total = total + chance
			if chance > 1 then boosted = boosted + chance else plain = plain + 1 end
			found = found or other.id == mount.id
		end
	end
	if not found then return end
	if total == 1 then return 1 end
	local after = boosted / (total - 1) -- a boosted pick straight after an ordinary one
	local share = plain == 0 and 1 or after / (1 - boosted / total + after)
	if M.Chance(mount) == 1 then return (1 - share) / plain end
	return share * M.Chance(mount) / boosted
end

-- A rule or wheel choice turned into a mount: an ID, "random" or "favourite".
-- A remembered mount outside the list (unusable, hidden, or slower once
-- there's a faster one) gives way to the next rule.
function M.Resolve(choice, list)
	list = list or M.Usable()
	if #list == 0 then return end
	if choice == RANDOM or choice == FAVOURITE then return pickRandom(list, choice == FAVOURITE) end
	for _, mount in ipairs(list) do
		if mount.id == choice then return mount end
	end
end

-- The mount the targeted player is riding: its id, name, family and the
-- player's name. Nothing when there's no such player or the client won't say.
local function targetMount()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and C_MountJournal and C_MountJournal.GetMountFromSpell) then return end
	if not ask(UnitIsPlayer, false, "target") or ask(UnitIsUnit, true, "target", "player") then return end
	for index = 1, 60 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", index, "HELPFUL")
		if not ok or secret(aura) or not aura then return end
		local spell = aura.spellId
		local id = not secret(spell) and spell and C_MountJournal.GetMountFromSpell(spell)
		if id and not secret(id) then
			local name = C_MountJournal.GetMountInfoByID(id)
			local _, _, _, _, typeID = C_MountJournal.GetMountInfoExtraByID(id)
			local rider = UnitName("target")
			if secret(name) or not name then return end
			return id, name, D.Family(id, typeID), not secret(rider) and rider or "your target"
		end
	end
end

-- Ride what the target rides: the same mount, or your likeliest from its
-- family. Rare breeds have nothing in common, so those only match exactly.
-- Nothing close means nil, and the tap picks as it always does.
function M.Copy()
	if not M.cfg().copy then return end
	local id, name, family, rider = targetMount()
	if not id then return end
	local all, twin = M.Usable(true), nil
	for _, mount in ipairs(all) do
		if mount.id == id then return mount, "Same as " .. rider end
		-- The slow and fast versions of one mount can share a name.
		if mount.name == name then twin = twin or mount end
	end
	if twin then return twin, "Same as " .. rider end
	if family == "other" then return end
	for _, list in ipairs({ M.Usable(), all }) do
		for _, mount in ipairs((M.Rank(list))) do
			if mount.family == family then return mount, "Closest to " .. rider .. "'s mount" end
		end
	end
end

-- What a tap does here. Returns the mount and why: "group", "zone" or "all"
-- (remembered), "only", "new" (picked for you) or "ask" (open the wheel).
-- With peek, a policy that would roll says which kind of roll (fourth value)
-- instead of making it, and a remembered one comes back without a mount.
function M.Decide(list, peek)
	local rules, place = data().rules, placeKey()
	local diving = place == "water"
	local order = { place or false, "all" }
	if grouped() then table.insert(order, diving and 2 or 1, "group") end
	-- On Retail a mount you've named is ridden where you've named it, whether or
	-- not it flies. Seahorses still wait for water.
	local named = D.retail and not diving and M.Offered() or list
	for _, key in ipairs(order) do
		local rule = key and rules[key]
		if peek and #list > 0 and (rule == RANDOM or rule == FAVOURITE) then return nil, key:match("^%a+"), rule end
		local mount = rule and M.Resolve(rule, type(rule) == "number" and named or list)
		if mount then return mount, key:match("^%a+"), rules[key] end
	end
	if #list == 1 then return list[1], "only" end
	local mode = M.cfg().new_place
	if mode == "WHEEL" then return nil, "ask" end
	if mode ~= "LEARNED" then
		if peek then return nil, "new", nil, mode == "FAVOURITE" and FAVOURITE or RANDOM end
		return pickRandom(list, mode == "FAVOURITE"), "new"
	end
	local ranked, scores = M.Rank(list)
	if scores[ranked[1]] > 0 then return ranked[1], "new" end
	if peek then return nil, "new", nil, RANDOM end
	return pickRandom(list), "new"
end

local function describe(choice)
	if choice == RANDOM then return "Random mount" end
	if choice == FAVOURITE then return "Random favourite" end
	local mount = M.Known(choice)
	return mount and mount.name or "A mount you don't have"
end
M.Describe = describe

-- Why a remembered mount is being passed over, wherever you are: "missing",
-- "benched" or "slower" than what you can ride now. Nothing when it's fine.
function M.PassedOver(choice)
	if type(choice) ~= "number" then return end
	local mount = M.Find(choice)
	if not mount then return "missing" end
	if M.IsHidden(mount) then return "benched" end
	local function has(list)
		for _, other in ipairs(list) do if other.id == choice then return true end end
	end
	if has(M.Usable(true, true)) and not has(M.Usable(false, true)) then return "slower" end
end

function M.ScopeKey(scope)
	if scope == "zone" then return placeKey() end
	return (scope == "group" or scope == "all") and scope or nil
end

-- Where you are, for the wheel and the card.
function M.HereName() return M.Diving() and "Under water" or M.ZoneName((M.Zone())) end
function M.ScopeText(key)
	if not key then return "here" end
	if key == "group" then return "in a group" end
	if key == "all" then return "everywhere else" end
	if key == "water" then return "under water" end
	return "in " .. M.ZoneName(tonumber(key:match("%d+")))
end

-- `origin` says who chose it: "LEARNED", or "MANUAL" when it isn't given.
-- Pass false for a choice from before that was kept.
function M.SetRule(key, choice, origin)
	if origin == nil then origin = "MANUAL" end
	data().rules[key] = choice
	data().origins[key] = choice and origin or nil
	data().streaks[key] = nil
	if not choice then data().answered[key] = nil end -- a fresh start, so the card may ask again
	if ns.refreshOptions then ns.refreshOptions() end
end

-- Whether the card's question has had its answer for a place: a remembered
-- mount, or a no. Either way it isn't asked there again.
function M.Answered(key) return data().rules[key] ~= nil or data().answered[key] == true end
function M.Answer(key) if key then data().answered[key] = true end end

-- Everything a reset clears. Favourites, benched mounts and chances aren't
-- history, so they stay.
local HISTORY = { "rules", "origins", "counts", "streaks", "answered" }
function M.HasHistory()
	for _, key in ipairs(HISTORY) do if next(data()[key]) ~= nil then return true end end
	return false
end
function M.ResetHistory()
	for _, key in ipairs(HISTORY) do data()[key] = {} end
	if ns.refreshOptions then ns.refreshOptions() end
end

-- A mount appeared. Every ride teaches the order; the same unremembered
-- mount several rides running becomes the zone's mount, and says so. A copied
-- mount was somebody else's taste, and a repair mount an errand, so neither
-- teaches anything.
local function learn(mount, source)
	if source == "copy" or source == "repair" then return end
	local where, key = contexts()
	local counts = data().counts
	for _, context in ipairs(where) do
		local place = context[1]
		counts[place] = counts[place] or {}
		counts[place][mount.id] = (counts[place][mount.id] or 0) + 1
	end
	local random = source == "random" or (source == "new" and M.cfg().new_place ~= "LEARNED")
	if not key or random or source == "only" or source == "group" or data().rules[key] then return end
	local streaks, after = data().streaks, M.cfg().learn_after
	local streak = streaks[key]
	if not streak or streak.id ~= mount.id then streak = { id = mount.id, n = 0 }; streaks[key] = streak end
	streak.n = streak.n + 1
	if after > 0 and streak.n >= after and source ~= "all" then
		M.SetRule(key, mount.id, "LEARNED")
		ns.HammerCore.Print(("%s is now your mount %s. Hold the speed key to change it."):format(mount.name, M.ScopeText(key)))
		if ns.MountCard then ns.MountCard.Hide() end
	end
end

local function activeMount()
	for _, mount in ipairs(M.Collected()) do
		local _, _, _, active = C_MountJournal.GetMountInfoByID(mount.id)
		if not secret(active) and active then return mount end
	end
end

-- Which mount is being ridden, however it was called: the speed key, an
-- action bar, a macro or the journal. Swapping mounts without getting off is
-- a new ride. The journal can lag behind the event, so when it has nothing
-- new to say it's asked once more, half a second later.
local function notice(again)
	if not ask(IsMounted, false) then riding = nil; return end
	local summon, active = waiting, activeMount()
	if summon and GetTime() - summon.at >= 10 then summon, waiting = nil, nil end
	-- Only once the journal has had its second chance: the cast may have been
	-- cut short, and this could be some other mount.
	if again and not active and not riding and summon then active = summon.mount end
	if not active or active.id == riding then
		if not again and not rechecking then
			rechecking = true
			C_Timer.After(0.5, function() rechecking = false; notice(true) end)
		end
		return
	end
	local known = riding ~= UNKNOWN
	riding, waiting = active.id, nil
	if not known then return end
	-- A cast cut short may be followed by another mount, so what turned up
	-- has to match what was asked for.
	if summon and active.id == summon.mount.id then
		learn(summon.mount, summon.source)
		if ns.MountCard then ns.MountCard.Mounted() end
		return
	end
	if summon and ns.MountCard then ns.MountCard.Hide() end
	if M.cfg().learn_own and M.cfg().enabled and not practice then learn(active, "own") end
end
function M.OnMountChanged() notice(false) end

-- Riding ---------------------------------------------------------------

local function flying() return D.retail and ask(IsFlying, false) end
-- In the air counts: summoning a mount up there would drop you off this one.
local function moving() return ask(IsPlayerMoving, true) or flying() end
M.Moving = moving

function M.Summon(mount, source)
	if practice then
		ns.HammerCore.Print(("practice: you'd ride %s."):format(mount.name))
		learn(mount, source)
		return true
	end
	if InCombatLockdown() or not C_MountJournal then return false end
	waiting = { mount = mount, source = source, at = GetTime() }
	C_MountJournal.SummonByID(mount.id)
	return true
end

-- Straight from the Stable: just this once, wherever it's usually remembered.
function M.Ride(mount)
	local why
	if not practice then
		if InCombatLockdown() then why = "you can mount after combat."
		elseif moving() then why = "stand still to mount."
		elseif inForm() then why = "leave your form first, then mount."
		elseif C_MountJournal.GetMountUsabilityByID then
			local usable, reason = C_MountJournal.GetMountUsabilityByID(mount.id, true)
			if not secret(usable) and not usable then
				why = not secret(reason) and type(reason) == "string" and reason ~= "" and reason or "you can't ride that one right now."
			end
		end
	end
	if why then ns.HammerCore.Print(why); return false end
	return M.Summon(mount, "once")
end

-- A choice from the wheel: remember it for the chosen scope, then ride it.
-- On the move it's only remembered, so nobody gets stopped in their tracks.
function M.Choose(choice, scope)
	local key = M.ScopeKey(scope)
	local mount = M.Resolve(choice, type(choice) == "number" and M.Offered() or nil)
	if not mount then return false end
	if key then
		M.SetRule(key, choice)
		ns.HammerCore.Print(("%s %s from now on. Hold the speed key to change it."):format(describe(choice), M.ScopeText(key)))
	end
	if not practice and moving() then
		if not key then ns.HammerCore.Print("stand still to mount.") end
		return true
	end
	return M.Summon(mount, (choice == RANDOM or choice == FAVOURITE) and "random" or key and key:match("^%a+") or "once")
end

-- Presses ---------------------------------------------------------------

local function standing()
	if ask(IsSwimming, false) and not (D.retail and M.cfg().swim) then return false end
	return not moving() and not ask(IsFalling, false) and ask(IsOutdoors, true)
end

-- What comes before your usual pick: repairs, then your target's mount.
local function special()
	local mount, note = M.Repair()
	if mount then return { action = "ride", mount = mount, why = "repair", note = note } end
	mount, note = M.Copy()
	if mount then return { action = "ride", mount = mount, why = "copy", note = note } end
end

-- What this press will do, or nil to leave it to class movement.
local function plan(floating, button)
	local cfg = M.cfg()
	if not cfg or not ns.db.enabled or InCombatLockdown() then return end
	local open = floating and button == "RightButton" and ns.db.floating_right_click
	if open and open ~= "WHEEL" and not (ns.MountWheel and ns.MountWheel.IsOpen()) then return { action = "open", open = open } end
	if not cfg.enabled then return end
	-- For testing, practice in a dev build works anywhere: on a flight, on the
	-- move or as a ghost. In a release the key keeps its usual rules.
	local anywhere = practice and M.DevBuild()
	if not anywhere and (ask(UnitOnTaxi, false, "player") or ask(UnitIsDeadOrGhost, false, "player")) then return end
	if floating and button == "LeftButton" and ask(IsShiftKeyDown, false) then return end
	if ns.MountWheel and ns.MountWheel.IsOpen() then return { action = "wheel" } end
	if practice then
		local list = M.Usable()
		if #list == 0 or (moving() and not anywhere and button ~= "RightButton") then return end
		if button == "RightButton" then return { action = "ask" } end
		local first = special()
		if first then return first end
		local mount, why = M.Decide(list)
		return { action = mount and "ride" or "ask", mount = mount, why = why }
	end
	if button == "RightButton" then return #M.Usable() > 0 and { action = "ask" } or nil end
	if ask(IsMounted, false) then
		if flying() and not cfg.air_dismount then return { action = "stay" } end
		return cfg.dismount and { action = "dismount" } or nil
	end
	if not standing() then return end
	local list = M.Usable()
	if #list == 0 then return end
	-- Pressed again while the cast runs: same mount, not another roll.
	if waiting and GetTime() - waiting.at < 4 then
		return { action = "ride", mount = waiting.mount, why = waiting.source, note = waiting.note }
	end
	local first = special()
	if first then return first end
	local mount, why, rule = M.Decide(list)
	if rule == RANDOM or rule == FAVOURITE then why = "random" end
	return { action = mount and "ride" or "ask", mount = mount, why = why }
end
M.Plan = plan

-- Key down, or key up when no down came first (a /click macro).
function M.Begin(floating, button, down)
	-- What the press does was settled on the way down, even if that was
	-- class movement: stopping before letting go mustn't start a mount.
	if not down and sawDown then sawDown = false; return end
	sawDown = down and true or false
	press = plan(floating, button)
	if press then press.quiet = button == "RightButton" end
	if not press or not down or floating or not C_Timer or press.action == "wheel" then return end
	local mine = press
	C_Timer.After(M.cfg().hold, function()
		if press ~= mine or InCombatLockdown() or #M.Usable() == 0 then return end
		mine.held = true
		ns.MountWheel.Open(true)
	end)
end

-- What the secure button runs during this press; nil means class movement.
function M.Payload()
	if not press then return end
	if press.action == "dismount" or press.action == "stay" or press.quiet or practice then return "" end
	return shifter() and "/cancelform" or ""
end

-- Key up, after the secure button ran.
function M.Finish()
	local done = press
	press = nil
	if not done or InCombatLockdown() then return end
	if done.held or done.action == "wheel" then ns.MountWheel.Release(done.held)
	elseif done.action == "open" then ns.openFromButton(done.open)
	elseif done.action == "ask" then ns.MountWheel.Open(false)
	elseif done.action == "stay" then return
	elseif done.action == "dismount" then
		if C_MountJournal and C_MountJournal.Dismiss then C_MountJournal.Dismiss() else Dismount() end
	elseif practice or not moving() then
		if not done.mount or not M.Summon(done.mount, done.why) then return end
		if waiting then waiting.note = done.note end
		if done.note and M.cfg().card then ns.MountCard.Show(done.mount, done.note, done.why == "repair")
		elseif done.why == "new" and M.cfg().card then
			local key = M.ScopeKey("zone")
			-- The ride that settles the zone has said so in chat already.
			if not (key and M.Answered(key)) then ns.MountCard.Show(done.mount) end
		end
	end
end

-- Practice ---------------------------------------------------------------

function M.InPractice() return practice ~= nil end

-- What the wheel remembers a pick for. Practice has its own.
function M.Scope() return data().scope end
function M.SetScope(scope) data().scope = scope end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for key, item in pairs(value) do out[key] = copy(item) end
	return out
end

-- Only /speedster practice turns this on.
function M.SetPractice(on, own)
	press, sawDown, waiting, lastRandom = nil, nil, nil, nil
	M.Forget()
	practice = nil
	if on then
		practice = { scope = M.cfg().scope, own = own or false }
		-- Your own mounts come with copies of your favourites and what's learned.
		for _, key in ipairs(LISTS) do practice[key] = own and copy(M.cfg()[key]) or {} end
	end
	if ns.MountWheel then ns.MountWheel.Close() end
	if ns.MountCard then ns.MountCard.Hide() end
	if ns.refreshSpeedButton then ns.refreshSpeedButton() end
end

-- Plain words for /speedster mount and the diagnostic report.
function M.Explain()
	local cfg = M.cfg()
	if not cfg or not cfg.enabled then return "mounts on the speed key are off" end
	local list = M.Usable()
	if #list == 0 then return "no mount you can ride here; the speed key uses class movement" end
	local first = special()
	if first then return ("the speed key rides %s (%s)"):format(first.mount.name, first.note:sub(1, 1):lower() .. first.note:sub(2)) end
	-- Explaining mustn't use up a random pick, or name one the tap won't make.
	local mount, why, rule, rolled = M.Decide(list, true)
	if rolled then return "the speed key rides a " .. describe(rolled):lower() .. " here (nothing remembered here yet)" end
	if why == "ask" then return "the speed key opens the mount wheel here" end
	if rule == RANDOM or rule == FAVOURITE then return "the speed key rides a " .. describe(rule):lower() .. " here" end
	local reasons = { zone = "remembered for this zone", group = "remembered for groups", all = "remembered for everywhere else",
		only = "the only one you can ride", new = "nothing remembered here yet" }
	return ("the speed key rides %s here (%s)"):format(mount.name, reasons[why])
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "NEW_MOUNT_ADDED", "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_REGEN_DISABLED" }) do
	pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
	if not M.cfg() then return end
	if event == "PLAYER_MOUNT_DISPLAY_CHANGED" then M.OnMountChanged()
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- Fires just before lockdown: the last chance to put class movement
		-- back on the secure buttons and hide the protected wheel.
		press, sawDown = nil, nil
		if ns.MountWheel then ns.MountWheel.Close() end
		if ns.MountCard then ns.MountCard.Hide() end
		ns.refreshPrimaryMacro()
	else
		M.Forget()
		-- A ride carried through a loading screen has been counted already.
		local active = ask(IsMounted, false) and (activeMount() or { id = UNKNOWN })
		riding = active and active.id or nil
	end
end)
M.events = events
