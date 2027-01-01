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

-- The wheel offers it all -------------------------------------------------------
ns, HC, world, M = load()
at("sky")
local W = ns.MountWheel
eq(ids(M.Usable()), "129 130", "the key flies where you can")
eq(ids(M.Offered()), "6 129 130 230", "but the wheel has the ground mounts too")
W.Open(false)
local found
for _, entry in ipairs(W.Entries()) do if entry.mount and entry.mount.id == 6 then found = entry end end
eq(found ~= nil, true, "a horse is on the ring in a flying zone")
W.Point(112, found.angle)
local hit
for _, frame in ipairs(wow.frames) do if frame.parent == SpeedsterMountWheel and frame.scripts.PostClick then hit = frame end end
hit.scripts.PostClick(hit, "LeftButton")
eq(summoned[#summoned], 6, "and choosing it rides it")

-- Repairs -----------------------------------------------------------------------
local worn = { 100, 80 }
GetInventoryItemDurability = function(slot) if worn[slot] then return worn[slot], 100 end end
MOUNTS[280] = { "Traveler's Tundra Mammoth", 230, true, nil, 1 }
MOUNTS[460] = { "Grand Expedition Yak", 230, true }
M.Forget(); at("land")
eq(M.Durability(), 80, "the most worn item counts")
eq(M.cfg().repair, false, "off until you ask")
worn[2] = 20; eq(M.Repair(), nil, "so worn gear changes nothing")
M.cfg().repair, M.cfg().repair_mount = true, 460
local mender, why = M.Repair()
eq(mender.id, 460, "the one you chose"); contains(why, "20% left", "and says why")
local before = #summoned
tap(world); eq(summoned[before + 1], 460, "a tap calls it")
eq(SpeedsterMountCard.title:GetText(), "Grand Expedition Yak", "the card says what came")
contains(SpeedsterMountCard.sub:GetText(), "20% left", "and why")
eq(SpeedsterMountCard.keep:IsShown(), false, "with nothing to answer")
eq(M.data().rules["zone:2248"], 6, "without changing the zone's mount")
state.usable[460] = false; world.clock = world.clock + 5
eq((M.Repair() or {}).id ~= 460, true, "one you can't ride here is passed over")
state.usable[460] = nil; worn[2] = 31; world.clock = world.clock + 5
eq(M.Repair(), nil, "above the mark, it's your usual mount")
M.cfg().repair_at = 35; eq(M.Repair().id, 460, "and the mark is yours to set")
worn = {}; eq(M.Repair(), nil, "with nothing that wears, nothing to mend")

-- Right-clicking the floating button --------------------------------------------
W.Close()
local opened
HC.Settings.Show = function(_, page, tab) opened = (page or "") .. "/" .. (tab or "") end
local function right()
    opened = nil
    local button = S.floating()
    button.scripts.PreClick(button, "RightButton", true); button.scripts.PostClick(button, "RightButton", true)
    button.scripts.PreClick(button, "RightButton", false); button.scripts.PostClick(button, "RightButton", false)
end
ns.db.floating_right_click = "STABLE"; right()
eq(opened, "Mounts/Stable", "right-click can open the Stable")
eq(W.IsOpen(), false, "instead of the wheel")
ns.db.floating_right_click = "MENU"; right()
eq(HC.Menu.frame:IsShown(), true, "or a menu"); HC.Menu.frame:Hide()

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

-- Owned by the account, but not for this character ------------------------------
local shared = { [6] = { "Brown Horse", 230, true }, [83] = { "Dreadsteed", 230, true },
    [931] = { "Netherlord's Accursed Wrathsteed", 424, false }, [205] = { "Flying Machine", 424, true } }
LOCALIZED_CLASS_NAMES_MALE = { WARLOCK = "Warlock" }
local trades = {}
GetProfessions = function() return trades[1] and 1, trades[2] and 2 end
GetProfessionInfo = function(index) return "Trade", 1, 1, 1, 0, 0, trades[index] end
local function inStable(id) for _, mount in ipairs(M.Everyone()) do if mount.id == id then return mount end end end
ns, HC, world, M = load("DRUID", { mounts = shared })
eq(M.Find(83), nil, "a warlock's mount isn't a druid's"); eq(M.Find(6) ~= nil, true, "a plain horse is")
for _, mount in ipairs(M.Usable(true, true)) do eq(mount.id ~= 83, true, "so it's never picked") end
local steed = inStable(83)
eq(steed.unreachable and steed.missing, true, "it's out of reach")
eq(select(2, ns.MountLore.Why(steed)), "Owned, Warlock only", "and says who it's for"); eq(select(3, ns.MountLore.Why(steed)), true, "with a lock")
eq(ns.MountLore.Why(inStable(931)), "Warlock only", "one nobody has earned only says that")
local flyer = M.Find(205)
eq(ns.MountLore.Get(flyer).short, "Needs Engineering", "an engineer's mount says what it needs"); eq(ns.MountLore.Get(M.Find(6)).short, nil, "a horse needs nothing")
trades = { 202 }; eq(ns.MountLore.Get(flyer).short, nil, "an engineer is fine"); trades = { 197, 202 }; eq(ns.MountLore.Get(flyer).short, nil, "second trade too")
trades = {}
local said
HC.Print = function(text) said = text end
state.usable[205] = false; eq(M.Ride(flyer), false, "Ride now stops"); contains(said, "can't ride that one", "and says so")
C_MountJournal.GetMountUsabilityByID = function() return false, "Requires Engineering (1)" end
M.Ride(flyer); eq(said, "Requires Engineering (1)", "in the game's words when it has some"); eq(#summoned, 0, "nothing is summoned")
HC.Settings:Show("Mounts", "Stable"); eq(S.pageErrors(HC), "", "the Stable builds"); ns.MountStable.SetFilter("owned", "unreachable")
eq(S.pageErrors(HC), "", "and shows what's out of reach"); eq(#ns.MountStable.List(), 2, "both warlock mounts")
ns, HC, world, M = load("WARLOCK", { mounts = shared })
eq(M.Find(83) ~= nil, true, "a warlock keeps theirs"); eq(inStable(931).unreachable, nil, "and can still earn the rest")

-- A big collection --------------------------------------------------------------
local many, TYPES = {}, { 230, 424, 402, 254, 407 }
-- Numbered past the real ones, so none of them is a class mount.
for id = 1, 1200 do many[id + 20000] = { ("Mount %04d"):format(id), TYPES[id % 5 + 1], id % 2 == 0 } end
ns, HC, world, M = load("PALADIN", { mounts = many })
HC.Settings:Show("Mounts")
eq(S.pageErrors(HC), "", "a thousand mounts open")
local St = ns.MountStable
eq(#St.List(), 600, "every owned mount is listed")
local function parts() return select(3, St.Parts()) end
local function count(list) local n = 0; for _ in pairs(list) do n = n + 1 end; return n end
local tiles = parts()
eq(count(tiles) <= 260, true, "with a few rows of icons, not " .. count(tiles))
eq(tiles[1].x < tiles[2].x and tiles[12].x + 52 <= HC.UI.PAD + HC.UI.CONTENT_WIDTH, true, "a full row fits")
eq(tiles[13].x, tiles[1].x, "twelve across")

-- Pointing at an icon previews it; clicking picks it.
tiles[1].scripts.OnClick(tiles[1])
local function chosen() return (select(5, St.Parts())) end
local first, second = tiles[1].mount, tiles[2].mount
eq(chosen(), first, "a click picks")
tiles[2].scripts.OnEnter(tiles[2])
eq(chosen(), second, "pointing shows it on the stage")
timers = {}
tiles[2].scripts.OnLeave(tiles[2])
for _, fn in ipairs(timers) do fn() end
eq(chosen(), first, "and moving off brings yours back")
tiles[2].scripts.OnEnter(tiles[2]); tiles[2].scripts.OnClick(tiles[2]); timers = {}
tiles[2].scripts.OnLeave(tiles[2]); for _, fn in ipairs(timers) do fn() end
eq(chosen(), second, "unless you clicked it")

-- Folding the stage, and swapping to cards and back.
local stage = St.Parts()
St.SetFolded(true)
eq(stage:GetHeight(), 44, "folded to a strip"); eq(stage.model:IsShown(), false, "without the model")
eq(stage.favourite:IsShown(), true, "with its star")
St.SetFolded(false)
eq(stage:GetHeight(), 276, "and back"); eq(stage.model:IsShown(), true, "model and all")
St.SetView("CARDS")
eq(parts() ~= tiles, true, "cards are their own"); eq(tiles[1]:IsShown(), false, "and the icons go")
eq(count(parts()) <= 60, true, "with a handful of cards")
eq(parts()[1].name ~= nil, true, "cards have names")
St.SetView("GRID"); eq(parts(), tiles, "the icons come back")
eq(S.pageErrors(HC), "", "without an error")
local before = #wow.frames
ns.MountWheel.Open(false)
eq(SpeedsterMountWheel:IsShown(), true, "the wheel opens")
eq(#wow.frames - before < 400, true, "without a button for every mount")

-- A family with both kinds has ground mounts inside and flying ones outside.
local wheel, both = ns.MountWheel
for _, entry in ipairs(wheel.Entries()) do if entry.near and entry.near > 0 and entry.near < #entry.mounts then both = entry; break end end
eq(both ~= nil, true, "a family with two rows")
wheel.Point(112, both.angle)
wheel.Point(206, both.angle); local near = wheel.Selected().mount
wheel.Point(256, both.angle); local far = wheel.Selected().mount
eq(ns.Client.Able(near.type).fly or false, false, "the inner row stays on the ground")
eq(ns.Client.Able(far.type).fly, true, "the outer row flies")
eq(SpeedsterMountWheel:GetWidth() >= 2 * 282, true, "and clicks reach it")
local heads = {}
for _, band in ipairs(wheel.Bands()) do if band:IsShown() then heads[#heads + 1] = band.kind .. "=" .. tostring(band.text:GetText()) end end
table.sort(heads)
eq(#heads, 2, "both rows have a band: " .. table.concat(heads, ", "))
contains(heads[1]:lower(), "fly", "one says flying"); contains(heads[2]:lower(), "ground", "one says ground")
M.cfg().wheel_rows = false; wheel.Open(false)
for _, entry in ipairs(wheel.Entries()) do eq(entry.near, nil, "one row when the setting's off") end

-- Right-click, drag and links in the Stable ------------------------------------
ns, HC, world, M = load("PALADIN", { mounts = {
    [6] = { "Brown Horse", 230, true }, [230] = { "Big Battle Bear", 230, true }, [363] = { "Invincible", 424, false } } })
HC.Settings:Show("Mounts", "Stable")
St = ns.MountStable
local menu, link, taken
HC.Menu.Open = function(_, items) menu = {}; for _, item in ipairs(items) do if item.text then menu[item.text] = item end end end
HC.Dialog.Link = function(_, spec) link = spec end
C_Spell.PickupSpell = function(id) taken = id end
local function tileFor(id)
    for _, tile in ipairs(parts()) do if tile:IsShown() and tile.mount.id == id then return tile end end
end
local horse = tileFor(6)
horse.scripts.OnClick(horse, "RightButton")
summoned = {}
menu["Ride now"].func(); eq(summoned[1], 6, "Ride now rides it")
eq(next(M.data().rules), nil, "and remembers nothing")
summoned = {}; state.moving = true; menu["Ride now"].func(); eq(#summoned, 0, "not on the move"); state.moving = false
InCombatLockdown = function() return true end
menu["Ride now"].func(); eq(#summoned, 0, "nor in combat")
horse.scripts.OnDragStart(horse); eq(taken, nil, "no dragging in combat")
InCombatLockdown = function() return false end
horse.scripts.OnDragStart(horse); eq(taken, 600, "a drag picks up the mount's spell")
menu.Favourite.func(); eq(M.IsFavourite(M.Find(6)), true, "the menu stars it"); menu.Favourite.func()
eq(M.IsFavourite(M.Find(6)), false, "and unstars it")
menu["Wowhead link"].func(); eq(link.url, "https://www.wowhead.com/spell=600", "the Retail link")
eq(menu["Blizzard's mount journal"], nil, "no way back needed yet")
St.SetFilter("owned", "MISSING")
for _, mount in ipairs(M.Everyone()) do
    if mount.id == 363 then
        taken = nil
        horse.scripts.OnDragStart({ mount = mount }); eq(taken, nil, "one you don't own stays put")
        horse.scripts.OnClick({ mount = mount }, "RightButton")
        eq(menu["Ride now"], nil, "nor can it be ridden"); eq(menu["Wowhead link"] ~= nil, true, "but has its link")
    end
end
St.ClearFilters()
local searchBar = select(2, St.Parts()).search
searchBar:SetText("bear"); searchBar.scripts.OnTextChanged(searchBar, true)
eq(#St.List(), 1, "a search narrows the list"); eq(searchBar.clear:IsShown(), true, "and shows its x")
searchBar.clear.scripts.OnClick(searchBar.clear); searchBar.scripts.OnTextChanged(searchBar, true)
eq(searchBar:GetText(), "", "the x empties the box"); eq(#St.List(), 2, "and the list comes back")

-- Blizzard's mount journal --------------------------------------------------------
local function later() local due = timers; timers = {}; for _, fn in ipairs(due) do fn() end end
CollectionsJournal = CreateFrame("Frame"); CollectionsJournal:Hide()
MountJournal = CreateFrame("Frame", nil, CollectionsJournal)
MountJournal.MountButton = CreateFrame("Button", nil, MountJournal)
HideUIPanel = function(frame) frame:Hide() end
SetCollectionsJournalShown = function() CollectionsJournal:Show(); MountJournal:Hide(); MountJournal:Show() end
local Journal = ns.MountJournalLink
Journal.watcher.scripts.OnEvent(Journal.watcher, "ADDON_LOADED", "Blizzard_Collections")
eq(Journal.button ~= nil, true, "the journal gets a button")
HC.Settings:Hide(); SetCollectionsJournalShown(true, 1); later()
eq(CollectionsJournal:IsShown(), true, "by default Blizzard's journal opens as ever")
eq(Journal.button:IsShown(), true, "with the button")
Journal.button.scripts.OnClick(Journal.button)
eq(CollectionsJournal:IsShown(), false, "which swaps it"); eq(HC.Settings:IsShown(), true, "for the Stable")
HC.Settings:Hide(); M.cfg().journal = "STABLE"; St.Relayout()
eq(St.Parts().journal:IsShown(), true, "standing in, the Stable shows the way back")
SetCollectionsJournalShown(true, 1); later()
eq(CollectionsJournal:IsShown(), false, "the Stable can stand in"); eq(HC.Settings:IsShown(), true, "and opens instead")
SetCollectionsJournalShown(true, 1); later()
eq(HC.Settings:IsShown(), false, "the same key closes it again"); eq(CollectionsJournal:IsShown(), false, "and nothing's left open")
HC.Settings:Show("Mounts", "Stable"); Journal.Back(); later()
eq(CollectionsJournal:IsShown(), true, "Back opens Blizzard's"); eq(HC.Settings:IsShown(), false, "and puts the Stable away")
CollectionsJournal:Hide(); CollectionsJournal.scripts.OnHide(CollectionsJournal)
SetCollectionsJournalShown(true, 1); later()
eq(HC.Settings:IsShown(), true, "just the once"); HC.Settings:Hide()
InCombatLockdown = function() return true end
SetCollectionsJournalShown(true, 1); later()
eq(CollectionsJournal:IsShown(), true, "in combat it's left alone"); InCombatLockdown = function() return false end
CollectionsJournal:Hide(); M.cfg().journal = "NONE"; SetCollectionsJournalShown(true, 1); later()
eq(Journal.button:IsShown(), false, "turned off, the button goes"); eq(CollectionsJournal:IsShown(), true, "and Blizzard's stays")
CollectionsJournal, MountJournal = nil, nil

print("test_retail: ok")
