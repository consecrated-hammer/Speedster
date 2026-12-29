-- Retail: what only its client does. Mounts go by where they can travel, there
-- can be a thousand of them, and each class has its own movement spells.
local S = dofile("tests/support.lua")
local wow, eq, contains = S.wow, S.equal, S.contains
local TOC = "Speedster.toc"

local state, summoned, MOUNTS, timers

local function load(class, options)
    options = options or {}
    state = { flyable = false, submerged = false, swimming = false, form = 0, usable = {} }
    summoned, timers = {}, {}
    -- id = { name, type, owned, favourite, faction, hidden from this character }
    MOUNTS = options.mounts or {
        [6] = { "Brown Horse", 230, true }, [230] = { "Big Battle Bear", 230, true },
        [129] = { "Golden Gryphon", 424, true }, [130] = { "Ebon Gryphon", 424, true },
        [420] = { "Subdued Seahorse", 254, true }, [125] = { "Riding Turtle", 231, false },
        [363] = { "Invincible", 424, false }, [1578] = { "Whirling Surge", 402, true },
    }
    IsSubmerged = function() return state.submerged end
    IsFlyableArea = function() return state.flyable end
    IsAdvancedFlyableArea = function() return false end
    IsFlying = function() return state.flying or false end
    C_MountJournal = {
        GetMountIDs = function()
            local ids = {}
            for id in pairs(MOUNTS) do ids[#ids + 1] = id end
            table.sort(ids)
            return ids
        end,
        GetMountInfoByID = function(id)
            local m = MOUNTS[id]
            return m[1], id * 100, 1, state.active == id, true, 2, m[4] or false, m[5] ~= nil, m[5], m[6] or false, m[3], id, false
        end,
        GetMountInfoExtraByID = function(id)
            return id + 5000, "Fond of apples.", id == 363 and
                "|cFFFFD200Drop: |rThe Lich King|n|cFFFFD200Zone: |rIcecrown Citadel" or
                "|cFFFFD200Vendor: |rMei Francis|n|cFFFFD200Zone: |rDalaran|n|cFFFFD200Cost: |r2000|TINTERFACE\\MONEYFRAME\\UI-GOLDICON.BLP:0|t",
                false, MOUNTS[id][2], 1
        end,
        GetMountUsabilityByID = function(id)
            state.asked = (state.asked or 0) + 1
            if state.form > 0 or state.usable[id] == false then return false end
            return MOUNTS[id][2] ~= 254 or state.submerged or state.swimming
        end,
        SummonByID = function(id) summoned[#summoned + 1] = id end,
        Dismiss = function() state.dismissed = true end,
    }
    C_Map = {
        GetBestMapForUnit = function() return 2248 end,
        GetMapInfo = function(id)
            return ({ [2248] = { name = "Isle of Dorn", mapType = 3, parentMapID = 2274 },
                [2274] = { name = "Khaz Algar", mapType = 2, parentMapID = 0 } })[id]
        end,
        GetMapChildrenInfo = function() return { { mapID = 2248, name = "Isle of Dorn", mapType = 3 } } end,
    }
    UnitFactionGroup = function() return "Alliance" end
    UnitRace = function() return "Human", "Human", 1 end
    UnitLevel = function() return 80 end
    strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
    IsPlayerMoving = function() return state.moving or false end
    IsSwimming = function() return state.swimming end
    IsInGroup = function() return false end
    IsResting = function() return false end
    GetGameTime = function() return 12, 0 end
    GetShapeshiftForm = function() return state.form end
    UnitIsDeadOrGhost = function() return false end
    local ns, HC, world = S.load({ toc = TOC, class = class or "PALADIN", known = options.known or { [90265] = true }, saved = options.saved })
    IsMounted = function() return state.mounted or false end
    C_Timer.After = function(seconds, fn) timers[#timers + 1] = fn end
    UIParent:SetSize(1920, 1080)
    return ns, HC, world, ns.Mounts
end

local function tap(world)
    if world then world.clock = world.clock + 10 end
    local button, macro = S.primary(), nil
    button.scripts.PreClick(button, "LeftButton", true)
    if button.scripts.PostClick then button.scripts.PostClick(button, "LeftButton", true) end
    button.scripts.PreClick(button, "LeftButton", false)
    macro = button:GetAttribute("macrotext")
    if button.scripts.PostClick then button.scripts.PostClick(button, "LeftButton", false) end
    return macro
end
local function ids(list)
    local out = {}
    for _, mount in ipairs(list) do out[#out + 1] = mount.id end
    table.sort(out)
    return table.concat(out, " ")
end

-- The right mount for the place ------------------------------------------
local ns, HC, world, M = load()
local function at(where)
    state.flyable, state.submerged, state.swimming = where == "sky", where == "sea", where == "sea"
    world.clock = world.clock + 1
end
eq(ids(M.Collected()), "6 129 130 230 420", "owned mounts, without the skyriding abilities")
eq(ids(M.Usable()), "6 129 130 230", "on land, anything but a seahorse")
at("sky"); eq(ids(M.Usable()), "129 130", "where you can fly, mounts that fly")
M.cfg().fly = false; eq(ids(M.Usable()), "6 129 130 230", "unless that's turned off"); M.cfg().fly = true
at("land"); M.cfg().ground_only = true; eq(ids(M.Usable()), "6 230", "ground mounts where you can't, if you like"); M.cfg().ground_only = false
at("sea"); eq(ids(M.Usable()), "420", "under water, one that swims")
eq(M.Diving(), true, "and that's a place of its own")
M.cfg().water = false; world.clock = world.clock + 1
eq(M.Diving(), false, "unless that's turned off"); M.cfg().water = true
world.clock = world.clock + 1
M.SetHidden(M.Find(420), true); eq(M.Diving(), false, "nothing to swim with, so nothing changes")
M.SetHidden(M.Find(420), false); world.clock = world.clock + 1
eq(M.HereName(), "Under water", "the wheel says where you are")
eq(M.ScopeKey("zone"), "water", "and choices go to the water")
eq(M.ScopeText("water"), "under water", "in words")
at("sky")
MOUNTS[129][3], MOUNTS[130][3] = false, false; M.Forget()
eq(ids(M.Usable()), "6 230", "with nothing that flies, the key still rides")
MOUNTS[129][3], MOUNTS[130][3] = true, true; M.Forget()

-- A mount you've named is used where you've named it, flying or not.
M.SetRule("zone:2248", 6)
eq((M.Decide(M.Usable())).id, 6, "a horse for this zone wins over flying")
M.SetRule("all", 420); M.SetRule("zone:2248", nil)
local picked = M.Decide(M.Usable())
eq(picked.id == 129 or picked.id == 130, true, "a seahorse for everywhere waits for water")
M.SetRule("all", nil)
at("sea"); M.SetRule("water", 420); eq((M.Decide(M.Usable())).id, 420, "and under water has its own choice")

-- Asked once for each mount in a frame, however many times the list is read.
state.asked = 0; world.clock = world.clock + 1
for _ = 1, 20 do M.Usable() end
eq(state.asked, 5, "the client is asked once a mount")

-- The key ------------------------------------------------------------------
at("land"); tap(world); eq(#summoned, 1, "a tap rides")
at("sea"); eq(#summoned, 1, "still one"); tap(world)
eq(summoned[2], 420, "a tap under water rides the seahorse")
M.cfg().swim = false; tap(world); eq(#summoned, 2, "Mount while swimming off leaves it to the class")
state.mounted, state.flying = true, true; at("sky"); tap(world)
eq(state.dismissed, nil, "a tap in the air doesn't drop you")
M.cfg().air_dismount = true; tap(world); eq(state.dismissed, true, "unless you ask for it")
state.dismissed, state.flying = nil, false; M.cfg().air_dismount = false
tap(world); eq(state.dismissed, true, "on the ground it dismounts")

ns, HC, world, M = load("DRUID", { known = { [783] = true, [768] = true, [90265] = true } })
eq(M.cfg().swim, false, "a Druid swims in Travel Form")
eq(ns.getMacro(), "/cast [indoors]!Spell 768;!Spell 783", "Travel Form flies by itself")
tap(world); eq(#summoned, 1, "standing on the ground, a Druid mounts")
state.form, state.flying, state.flyable = 3, true, true
local macro = tap(world)
eq(#summoned, 1, "hovering in Travel Form isn't standing")
eq(macro:find("cancelform", 1, true), nil, "and never drops the form")
state.flying = false; macro = tap(world)
eq(macro, "/cancelform", "back on the ground the form goes")
eq(#summoned, 2, "and the mount comes")

-- Each class's own spell ----------------------------------------------------
for _, case in ipairs({
    { "WARRIOR", { 6544 }, "/cast [@cursor] Spell 6544" }, { "PALADIN", { 190784 }, "/cast Spell 190784" },
    { "HUNTER", { 186257 }, "/cast Spell 186257" }, { "ROGUE", { 2983 }, "/cast Spell 2983" },
    { "PRIEST", { 121536 }, "/cast [@player] Spell 121536" }, { "DEATHKNIGHT", { 48265 }, "/cast Spell 48265" },
    { "SHAMAN", { 2645 }, "/cast !Spell 2645" }, { "MAGE", { 1953 }, "/cast Spell 1953" },
    { "MAGE", { 1953, 212653 }, "/cast Spell 212653" }, { "WARLOCK", { 111400 }, "/cast Spell 111400" },
    { "MONK", { 109132 }, "/cast Spell 109132" }, { "MONK", { 109132, 115008 }, "/cast Spell 115008" },
    { "DEMONHUNTER", { 195072 }, "/cast Spell 195072" }, { "DEMONHUNTER", { 189110 }, "/cast [@cursor] Spell 189110" },
    { "DEMONHUNTER", { 1234796 }, "/cast Spell 1234796" }, { "EVOKER", { 358267 }, "/cast Spell 358267" },
    { "WARRIOR", {}, "" },
}) do
    local known = {}
    for _, id in ipairs(case[2]) do known[id] = true end
    ns, HC = load(case[1], { known = known })
    eq(ns.getMacro(), case[3], case[1] .. " " .. (case[2][#case[2]] or "with nothing yet"))
    HC.Settings:Show("Speed")
    eq(S.pageErrors(HC), "", case[1] .. ": the Speed page builds")
    eq(wow.FindText(ns.Client.CLASS_TEXT[case[1]]) ~= nil, true, case[1] .. ": and explains the key")
end
local seen = {}
for _, spec in ipairs(ns.Client.UTILITIES) do eq(seen[spec.id], nil, spec.id .. " is listed once"); seen[spec.id] = true end

-- Settings ------------------------------------------------------------------
ns, HC, world, M = load()
HC.Settings:Show("Mounts")
eq(S.pageErrors(HC), "", "the Mounts page builds")
eq(#ns.Client.families, 15, "fifteen families")

-- Where it comes from --------------------------------------------------------
local lore = ns.MountLore.Get(ns.MountStable and M.Find(6))
eq(lore.price, "2000|TINTERFACE\\MONEYFRAME\\UI-GOLDICON.BLP:0|t", "the price keeps its coin")
contains(lore.from, "Vendor: Mei Francis", "the seller")
contains(lore.from, "Zone: Dalaran", "and the place")
eq(lore.flavour, "Fond of apples.", "in the journal's words")
for _, mount in ipairs(M.Everyone()) do
    if mount.id == 363 then
        lore = ns.MountLore.Get(mount)
        eq(lore.price, nil, "a drop has no price"); contains(lore.from, "Drop: The Lich King", "but says who drops it")
    end
    eq(mount.id ~= 1578, true, "abilities stay out of the Stable")
end

-- A big collection --------------------------------------------------------------
local many, TYPES = {}, { 230, 424, 402, 254, 407 }
for id = 1, 1200 do many[id] = { ("Mount %04d"):format(id), TYPES[id % 5 + 1], id % 2 == 0 } end
for id in pairs({ [1578] = 1 }) do many[id] = nil end
ns, HC, world, M = load("PALADIN", { mounts = many })
HC.Settings:Show("Mounts")
eq(S.pageErrors(HC), "", "a thousand mounts open")
local St = ns.MountStable
eq(#St.List(), 600, "every owned mount is listed")
local _, _, cards = St.Parts()
local built = 0
for _ in pairs(cards) do built = built + 1 end
eq(built <= 60, true, "with a handful of cards, not " .. built)
local before = #wow.frames
ns.MountWheel.Open(false)
eq(SpeedsterMountWheel:IsShown(), true, "the wheel opens")
eq(#wow.frames - before < 400, true, "without a button for every mount")

print("test_retail: ok")
