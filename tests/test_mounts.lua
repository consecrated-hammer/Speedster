-- Mounts on the speed key: tap, hold, the wheel, what's remembered and learned.
local S = dofile("tests/support.lua")
local wow, eq, contains = S.wow, S.equal, S.contains

local state, timers, summoned, zone
local MOUNTS -- id = { name, type, owned, favourite, faction }

local function client()
    state = { moving = false, mounted = false, group = false, swimming = false, form = 0, active = nil, usable = {} }
    timers, summoned, zone = {}, {}, 1426
    MOUNTS = {
        [10] = { "Brown Horse", 469, true }, [11] = { "Pinto Horse", 469, true },
        [20] = { "Black Ram", 459, true, true }, [21] = { "White Ram", 459, true },
        [30] = { "Palomino", 470, false }, [40] = { "Black Wolf", 455, false, false, 0 },
        [50] = { "Test [PH]", 469, true },
        [81] = { "Black War Tiger", 458, false, false, 1 },
    }
end

local function load(class, saved)
    client()
    C_MountJournal = {
        GetMountIDs = function()
            local ids = {}
            for id in pairs(MOUNTS) do ids[#ids + 1] = id end
            table.sort(ids)
            return ids
        end,
        GetMountInfoByID = function(id)
            local m = MOUNTS[id]
            return m[1], id * 100, 1, state.active == id, state.usable[id] ~= false, 0, m[4] or false,
                m[5] ~= nil, m[5], false, m[3], id, false
        end,
        GetMountInfoExtraByID = function(id) return id + 5000, "", "", false, MOUNTS[id][2], 1 end,
        GetMountUsabilityByID = function(id) return state.usable[id] ~= false and state.form == 0, nil end,
        SummonByID = function(id) summoned[#summoned + 1] = id end,
        Dismiss = function() state.dismissed = true end,
    }
    C_Map = {
        GetBestMapForUnit = function() return zone end,
        GetMapInfo = function(id)
            return ({ [1426] = { name = "Dun Morogh", mapType = 3, parentMapID = 1415 },
                [1427] = { name = "Searing Gorge", mapType = 3, parentMapID = 1415 },
                [99] = { name = "Cave", mapType = 4, parentMapID = 1426 },
                [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 0 } })[id]
        end,
    }
    UnitFactionGroup = function() return "Alliance" end
    UnitRace = function() return state.race or "Dwarf", state.race or "Dwarf", 3 end
    UnitLevel = function() return state.level or 40 end
    strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
    IsPlayerMoving = function() return state.moving end
    IsSwimming = function() return state.swimming end
    IsInGroup = function() return state.group end
    IsResting = function() return false end
    GetGameTime = function() return 12, 0 end
    GetShapeshiftForm = function() return state.form end
    UnitIsDeadOrGhost = function() return false end
    local ns, HC, world = S.load({ class = class or "WARRIOR", known = class == "SHAMAN" and { [2645] = true } or {}, saved = saved })
    IsMounted = function() return state.mounted end
    IsInGroup = function() return state.group end
    C_Timer.After = function(seconds, fn) timers[#timers + 1] = { seconds = seconds, fn = fn } end
    UIParent:SetSize(1920, 1080)
    return ns, HC, world, ns.Mounts
end

local function edge(button, mouse, down)
    button.scripts.PreClick(button, mouse, down)
    local macro = button:GetAttribute("macrotext")
    if button.scripts.PostClick then button.scripts.PostClick(button, mouse, down) end
    return macro
end
local function tap(button, mouse)
    button = button or S.primary()
    edge(button, mouse or "LeftButton", true)
    return edge(button, mouse or "LeftButton", false)
end
local function mountUp(ns, id)
    state.mounted, state.active = true, id
    ns.Mounts.events.scripts.OnEvent(ns.Mounts.events, "PLAYER_MOUNT_DISPLAY_CHANGED")
end
local function getOff(ns)
    state.mounted, state.active = false, nil
    ns.Mounts.events.scripts.OnEvent(ns.Mounts.events, "PLAYER_MOUNT_DISPLAY_CHANGED")
end
local function ride(ns, world)
    tap()
    local id = summoned[#summoned]
    mountUp(ns, id); getOff(ns)
    world.clock = world.clock + 60
    return id
end

-- Reading the journal
local ns, HC, world, M = load()
eq(M.cfg().journal, "STABLE", "the Stable replaces the journal by default")
eq(M.cfg().card, false, "new places are quiet by default")
local old = { mounts = { journal = "BUTTON", card = true } }
M.InitDB(old)
eq(old.mounts.journal, "STABLE", "an existing character moves to the Stable")
eq(old.mounts.card, false, "and to quiet places")
old.mounts.journal, old.mounts.card = "BUTTON", true
M.InitDB(old)
eq(old.mounts.journal .. tostring(old.mounts.card), "BUTTONtrue", "once, so a choice after that stays")
old = { mounts = { journal = "NONE" } }; M.InitDB(old)
eq(old.mounts.journal, "NONE", "a journal left alone stays that way")
local names = {}
for _, mount in ipairs(M.Collected()) do names[#names + 1] = mount.name end
eq(table.concat(names, ","), "Black Ram,Brown Horse,Pinto Horse,White Ram", "owned mounts only, no placeholders")
eq(M.Find(20).family, "ram", "family comes from the mount type")

-- Tap rides the favourite first, then learns.
tap()
eq(ns.MountCard.IsShown(), false, "no popup on the first ride")
ns, HC, world, M = load()
M.cfg().card = true
tap()
eq(summoned[1], 20, "with nothing learned, a favourite leads")
eq(ns.MountCard.IsShown(), true, "a new place shows the card")
eq(SpeedsterMountCard.title:GetText(), "Always ride this in Dun Morogh?", "the card asks its question")
eq(SpeedsterMountCard.sub:GetText(), "Black Ram", "and names the mount")
eq(SpeedsterMountCard.keep:IsShown(), true, "with a way to keep it")
eq(SpeedsterMountCard.keep:GetText(), "Always here", "the button says what it does")
local title, measure = SpeedsterMountCard.title, SpeedsterMountCard.title.GetStringWidth
title.GetStringWidth = function() return 220 end
ns.MountCard.Show(M.Find(20))
eq(title:GetWidth() >= 220, true, "a long name gets the room it needs")
eq(SpeedsterMountCard:GetWidth() - 58 - title:GetWidth() >= 140, true, "and stops short of the buttons")
title.GetStringWidth = measure
local hinted
local add = GameTooltip.AddLine
GameTooltip.AddLine = function(self, text, ...) hinted = (hinted or "") .. tostring(text); return add(self, text, ...) end
SpeedsterMountCard.learning.scripts.OnEnter(SpeedsterMountCard.learning)
GameTooltip.AddLine = add
contains(hinted or "", "0 of 3 rides in a row. Ride Black Ram 3 more times in Dun Morogh", "the dots explain themselves")
ns.MountCard.Show(M.Find(20))
tap()
eq(summoned[2], 20, "pressing again mid-cast keeps the same mount")
mountUp(ns, 20)
eq(ns.db.mounts.counts["zone:1426"][20], 1, "a ride is learned once")
eq(ns.MountCard.IsShown(), true, "the card outlasts the cast")
world.clock = world.clock + 7.9
SpeedsterMountCard.scripts.OnUpdate(SpeedsterMountCard, 0.1)
eq(ns.MountCard.IsShown(), true, "the card is still up just before its time")
world.clock = world.clock + 0.2
SpeedsterMountCard.scripts.OnUpdate(SpeedsterMountCard, 0.1)
eq(ns.MountCard.IsShown(), false, "the card goes after its time")

-- Tap while mounted dismounts, and says nothing to the class macro.
tap()
eq(state.dismissed, true, "a tap while mounted dismounts")
eq(#summoned, 2, "and summons nothing")
getOff(ns)
world.clock = world.clock + 60

-- Three in a row makes it the zone's mount.
ride(ns, world)
local from = #wow.printed
ride(ns, world)
eq(ns.db.mounts.rules["zone:1426"], 20, "three rides in a row are remembered")
contains(S.printedSince(from), "Black Ram is now your mount in Dun Morogh", "and it says so")
tap()
eq(ns.MountCard.IsShown(), false, "a remembered zone stays quiet")
world.clock = world.clock + 60
zone = 99
eq(M.Decide(M.Usable()).id, 20, "a cave belongs to the zone around it")

-- Rules: group, then zone, then everywhere; unusable ones step aside.
zone = 1427
M.SetRule("all", 11); M.SetRule("group", 21)
eq(M.Decide(M.Usable()).id, 11, "everywhere covers a new zone")
zone = 1426
eq(M.Decide(M.Usable()).id, 20, "the zone comes before everywhere")
state.group = true
eq(M.Decide(M.Usable()).id, 21, "the group comes before the zone")
state.usable[21] = false
eq(M.Decide(M.Usable()).id, 20, "an unusable mount falls to the next rule")
state.usable[21], state.group = nil, false

-- When class movement keeps the key.
local before = #summoned
state.moving = true
edge(S.primary(), "LeftButton", true)
state.moving = false
edge(S.primary(), "LeftButton", false)
eq(#summoned, before, "stopping before letting go doesn't mount")
for _, key in ipairs({ "moving", "swimming" }) do
    state[key] = true; tap(); state[key] = false
    eq(#summoned, before, key .. " leaves the key to class movement")
end
IsOutdoors = function() return false end; tap()
IsOutdoors = function() return true end
world.falling = true; tap(); world.falling = false
world.combat = true; tap(); world.combat = false
ns.db.mounts.enabled = false; tap(); ns.db.mounts.enabled = true
eq(#summoned, before, "indoors, falling, combat and switched off all leave the key alone")
tap()
eq(#summoned, before + 1, "and the next tap rides")
world.clock = world.clock + 60

-- Combat between down and up drops the press.
edge(S.primary(), "LeftButton", true)
M.events.scripts.OnEvent(M.events, "PLAYER_REGEN_DISABLED")
world.combat = true
edge(S.primary(), "LeftButton", false)
world.combat = false
eq(#summoned, before + 1, "combat cancels a press")

-- Hold opens the wheel; pointing and letting go rides and remembers.
local W = ns.MountWheel
timers = {}
edge(S.primary(), "LeftButton", true)
eq(#timers, 1, "a press starts the hold timer")
eq(timers[1].seconds, 0.25, "at the chosen hold time")
timers[1].fn()
eq(W.IsOpen(), true, "holding opens the wheel")
eq(#W.Entries(), 5, "few mounts sit on the ring with one random pick")
local white
for _, entry in ipairs(W.Entries()) do if entry.name == "White Ram" then white = entry end end
W.Point(112, white.angle)
eq(W.Selected(), white, "pointing selects by angle")
local function noted(text) for _, region in ipairs(wow.regions) do if type(region.text) == "string" and region.text:find(text, 1, true) and region.parent:IsShown() then return true end end return false end
local function plain(text) for _, region in ipairs(wow.regions) do if region.text == text and region.parent:IsShown() then return true end end return false end
W.Describe()
eq(plain("+60% speed"), true, "the note gives a mount's speed")
eq(plain("Always in this zone"), true, "and what letting go remembers")
eq(plain("Point and let go"), false, "the prompt goes once something is picked")
eq(noted("idden"), true, "the note has the details")
ns.db.mounts.details = false
W.Point(0, 0); W.Describe()
eq(plain("Choose a mount"), true, "the middle says what it wants")
W.Open(true); W.Point(112, white.angle); W.Describe()
eq(noted("idden"), false, "details can be turned off")
eq(plain("+60% speed"), true, "and the note stays")
ns.db.mounts.details = true
for _, entry in ipairs(W.Entries()) do if entry.name == "White Ram" then white = entry end end
W.Point(112, white.angle)
do
    local mount = M.Find(21)
    local kept = M.data().counts
    M.data().counts = { wild = { [21] = 4 }, town = { [21] = 1 }, ["zone:1426"] = { [21] = 2 } }
    M.data().rules.group, M.data().rules["zone:1427"] = 21, 21
    local _, lines = M.Details(mount)
    contains(table.concat(lines, "|"), "Your mount in Searing Gorge, in a group", "details list where it's remembered")
    contains(table.concat(lines, "|"), "Ridden 5 times, 2 here", "and count rides")
    M.data().counts = {}
    M.data().rules.group, M.data().rules["zone:1427"] = nil, nil
    _, lines = M.Details(mount)
    eq(lines[#lines], "Not ridden yet", "a new mount says so")
    local rule = M.data().rules["zone:1426"]
    M.data().rules["zone:1426"] = nil
    M.data().streaks["zone:1426"] = { id = 21, n = 1 }
    _, lines = M.Details(mount)
    eq(lines[#lines], "2 more rides in a row to remember it here", "and how close it is to being learned")
    M.data().streaks["zone:1426"], M.data().counts = nil, kept
    M.data().rules["zone:1426"] = rule
end
edge(S.primary(), "LeftButton", false)
eq(summoned[#summoned], 21, "letting go rides it")
eq(W.IsOpen(), false, "and closes the wheel")
eq(ns.db.mounts.rules["zone:1426"], 21, "and remembers it for this zone")
eq(ns.MountCard.IsShown(), false, "no card after a choice")
mountUp(ns, 21); getOff(ns); world.clock = world.clock + 60

-- A quick tap never opens it, even when its timer fires late.
timers = {}
tap(); timers[1].fn()
eq(W.IsOpen(), false, "a finished press can't open the wheel")
world.clock = world.clock + 60

-- Letting go in the middle leaves it open; the next press closes it.
timers = {}
edge(S.primary(), "LeftButton", true); timers[1].fn(); W.Point(0, 0)
edge(S.primary(), "LeftButton", false)
eq(W.IsOpen(), true, "letting go in the middle leaves the wheel for the mouse")
tap()
eq(W.IsOpen(), false, "the next press closes it")

-- Right-click opens it; clicking works; on the move it only remembers.
tap(S.floating(), "RightButton")
eq(W.IsOpen(), true, "right-click on the floating button opens the wheel")
before = #summoned
ns.db.mounts.scope = "all"
state.moving = true
for _, entry in ipairs(W.Entries()) do if entry.choice == "random" then W.Point(112, entry.angle) end end
local hit
for _, frame in ipairs(wow.frames) do
    if frame.parent == SpeedsterMountWheel and frame.scripts.PostClick then hit = frame end
end
hit.scripts.PostClick(hit, "LeftButton")
state.moving = false
eq(ns.db.mounts.rules.all, "random", "random can be remembered too")
eq(#summoned, before, "choosing on the move doesn't stop you")
ns.db.mounts.scope = "zone"
tap(S.floating(), "RightButton")
SpeedsterMountWheel.scripts.OnEvent(SpeedsterMountWheel, "PLAYER_STARTED_MOVING")
eq(W.IsOpen(), false, "walking off closes the wheel")
tap(S.floating(), "RightButton")
M.events.scripts.OnEvent(M.events, "PLAYER_REGEN_DISABLED")
eq(W.IsOpen(), false, "combat closes the wheel")
IsShiftKeyDown = function() return true end
tap(S.floating())
IsShiftKeyDown = function() return false end
eq(#summoned, before, "Shift-drag still only moves the button")

-- Families fan out once there are more than eight mounts.
for id = 1060, 1070 do MOUNTS[id] = { "Horse " .. id, 469, true } end
M.Forget()
W.Open(false)
local horses, wolves
for _, entry in ipairs(W.Entries()) do if entry.kind == "family" and entry.name == "Horses" then horses = entry end end
eq(horses ~= nil and #horses.mounts, 13, "horses share one family")
W.Point(112, horses.angle)
eq(W.Selected(), horses, "the family itself can be picked")
W.Point(192, horses.angle)
eq(W.Selected().kind, "mount", "moving outwards picks one of its mounts")
eq(W.Selected().mount.family, "horse", "from the open family")
W.Update(0.016)
-- The family stays lit while the pointer is on any of its mounts, however far
-- round the fan reaches.
do
    local wheel, cursor, beam, family = SpeedsterMountWheel, GetCursorPosition, nil, nil
    wheel.pointer.SetRotation = function(_, angle) beam = -angle end
    for _, node in ipairs(wow.frames) do if rawget(node, "entry") == horses then family = node end end
    local function at(radius, angle)
        local x, y = wheel:GetCenter()
        local scale = wheel:GetEffectiveScale()
        GetCursorPosition = function() return (x + math.sin(angle) * radius) * scale, (y + math.cos(angle) * radius) * scale end
        W.Update(1)
    end
    at(112, horses.angle)
    local seen, far = {}, 0
    for step = -90, 90 do
        at(192, horses.angle + math.rad(step))
        local entry = W.Selected()
        if entry.kind ~= "mount" then at(112, horses.angle)
        else
            seen[entry.mount.id], far = true, math.max(far, math.abs(entry.angle - horses.angle))
            eq(beam, horses.angle, "the beam stays on the family")
            eq(family.grow, 1, "and so does its glow")
        end
    end
    local count = 0
    for _ in pairs(seen) do count = count + 1 end
    eq(count, 13, "for every mount in the fan")
    eq(far > math.rad(30), true, "even those beside another family")
    at(112, horses.angle + math.pi)
    eq(family.grow, 0, "it goes out when another family is picked")
    at(0, 0)
    eq(wheel.pointer:IsShown(), false, "and the middle lights nothing")
    GetCursorPosition = cursor
end
W.Point(300, 0)
eq(W.Selected(), nil, "past the edge nothing is picked")
W.Close()

-- Faster mounts replace slower ones, unless asked not to.
MOUNTS[30][3] = true; M.Forget()
eq(#M.Usable(), 1, "a fast mount hides the slower ones")
M.SetRule("all", nil)
eq(select(2, M.Decide(M.Usable())), "only", "and a remembered slow mount gives way to it")
ns.db.mounts.fastest = false
eq(#M.Usable(), 16, "all speeds when asked")
M.SetHidden(M.Find(30), true)
eq(#M.Usable(), 15, "a hidden mount is left out")
M.SetHidden(M.Find(30), false)

-- Mounting some other way still teaches; switched off it doesn't.
mountUp(ns, 30); getOff(ns)
eq(ns.db.mounts.counts["zone:1426"][30], 1, "mounting from an action bar is learned")
ns.db.mounts.learn_own = false
mountUp(ns, 30); getOff(ns)
eq(ns.db.mounts.counts["zone:1426"][30], 1, "unless that's off")

-- Practice: every mount of the faction, nothing ridden, nothing saved.
before = #summoned
local rules = ns.db.mounts.rules["zone:1426"]
M.SetPractice(true)
eq(M.Find(40), nil, "practice leaves out the other faction's mounts")
from = #wow.printed
tap()
contains(S.printedSince(from), "practice: you'd ride", "practice says what it would do")
W.Open(false); W.Point(112, W.Entries()[1].angle)
hit.scripts.PostClick(hit, "LeftButton")
eq(#summoned, before, "practice summons nothing")
eq(ns.db.mounts.rules["zone:1426"], rules, "practice saves nothing")
M.SetPractice(false)

-- In a dev build it works on a flight, on the move and in a form, and touches
-- none of them. A release leaves the key alone there.
local release = HC.VERSION_TEXT
HC.VERSION_TEXT = "2.0.0-dev1"
M.SetPractice(true)
local taxi = UnitOnTaxi
UnitOnTaxi = function() return true end
state.moving, state.mounted, state.dismissed = true, true, nil
from, before = #wow.printed, #summoned
eq(tap(), "", "practice leaves flight and form alone")
contains(S.printedSince(from), "practice: you'd ride", "and works in the air")
eq(#summoned, before, "still riding nothing"); eq(state.dismissed, nil, "or getting you off")
W.Open(false); eq(W.IsOpen(), true, "the wheel opens there too"); W.Close()
HC.VERSION_TEXT = "2.0.0"
eq(M.Plan(false, "LeftButton"), nil, "a release's practice waits until you land")
UnitOnTaxi = function() return false end
eq(M.Plan(false, "LeftButton"), nil, "and leaves class movement alone on the move")
UnitOnTaxi = function() return true end
HC.VERSION_TEXT = release
M.SetPractice(false)
eq(M.Plan(false, "LeftButton"), nil, "outside practice a flight is left alone")
UnitOnTaxi = taxi
state.moving, state.mounted = false, false

-- /speedster practice mine leaves out mounts this character doesn't own.
MOUNTS[32] = { "Grey Palomino", 470, false }
SlashCmdList.SPEEDSTER("practice")
eq(M.Find(32) ~= nil, true, "practice lends every mount")
SlashCmdList.SPEEDSTER("practice mine")
eq(M.InPractice(), true, "mine switches over rather than off")
eq(M.Find(32), nil, "and leaves out mounts you don't own")
eq(M.Find(20) ~= nil, true, "and keeps the ones you do")
eq(M.data().rules["zone:1426"], rules, "with what you've had remembered")
M.data().rules["zone:1426"] = 11
M.data().counts["zone:1426"] = nil
state.usable[20] = false
local seen; for _, mount in ipairs(M.Usable()) do seen = seen or mount.id == 20 end
eq(seen, true, "even somewhere you can't ride")
state.usable[20] = nil
eq(ns.db.mounts.rules["zone:1426"], rules, "and still saves nothing")
eq(ns.db.mounts.counts["zone:1426"] ~= nil, true, "in any list")
SlashCmdList.SPEEDSTER("practice mine")
eq(M.InPractice(), false, "the same command again turns it off")
MOUNTS[32] = nil; M.Forget()

-- Settings build with mounts, and commands answer.
HC.Settings:Show("Mounts")
eq(S.pageErrors(HC), "", "the Mounts page builds")
ns.MountStable.Open("Choices"); ns.MountStable.Open()
eq(S.pageErrors(HC), "", "every tab builds")
from = #wow.printed
SlashCmdList.SPEEDSTER("mount")
contains(S.printedSince(from), "the speed key rides", "/speedster mount explains itself")
contains(ns.BuildDiagnosticReport(), "Mount decision: ", "the report includes the decision")

-- No mounts: the key stays as it was, and the wheel says so.
ns, HC, world, M = load()
MOUNTS = {}; M.Forget()
tap()
eq(#summoned, 0, "no mounts, no summon")
eq(ns.MountWheel.Open(false), false, "no mounts, no wheel")
eq(M.Explain(), "no mount you can ride here; the speed key uses class movement", "and it explains why")

-- A mounted player as the target: same mount, then family, then the usual one.
ns, HC, world, M = load()
local targetSpell, targetIsPlayer, isMe = 2100, true, false
UnitIsPlayer = function(unit) return unit == "target" and targetIsPlayer end
UnitIsUnit = function() return isMe end
local unitName = UnitName
UnitName = function(unit) if unit == "target" then return "Bianca" end return unitName(unit) end
C_UnitAuras = C_UnitAuras or {}
C_UnitAuras.GetAuraDataByIndex = function(unit, index)
    if unit ~= "target" then return end
    return ({ { spellId = 1 }, targetSpell and { spellId = targetSpell } or nil })[index]
end
C_MountJournal.GetMountFromSpell = function(spell) return MOUNTS[spell / 100] and spell / 100 or nil end
M.data().rules["zone:1426"] = 10
local function copied(spell)
    targetSpell = spell
    local plan = M.Plan(false, "LeftButton")
    return plan.mount.id, plan.why, plan.note
end
local id, why, note = copied(2100)
eq(id, 21, "you own the target's mount, so you ride it"); eq(why, "copy", "as a copy"); eq(note, "Same as Bianca", "and it says so")
id, why, note = copied(3000)
eq(id == 10 or id == 11, true, "without it, one from the same family"); eq(note, "Closest to Bianca's mount", "and it says so")
eq(select(2, copied(4000)), "zone", "nothing in that family, your usual mount")
eq(select(2, copied(nil)), "zone", "a target on foot changes nothing")
MOUNTS[60] = { "Odd Beast", 9999, false }; MOUNTS[61] = { "Other Beast", 9999, true }; M.Forget()
eq(select(2, copied(6000)), "zone", "rare breeds aren't a family")
MOUNTS[31] = { "White Ram", 460, false }; M.Forget()
eq(copied(3100), 21, "the other speed of the same mount still matches")
M.SetHidden(M.Find(21), true)
eq(copied(2100), 20, "a hidden mount stays hidden, so its family is next")
M.SetHidden(M.Find(21), false)
targetIsPlayer = false; eq(select(2, copied(2100)), "zone", "creatures aren't copied"); targetIsPlayer = true
isMe = true; eq(select(2, copied(2100)), "zone", "nor are you"); isMe = false
local readable = C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex = function() error("restricted") end
eq(select(2, copied(2100)), "zone", "buffs the client won't show are left alone")
C_UnitAuras.GetAuraDataByIndex = readable
ns.db.mounts.copy = false; eq(select(2, copied(2100)), "zone", "and it can be turned off"); ns.db.mounts.copy = true
targetSpell = 2100
M.cfg().card = true
contains(M.Explain(), "White Ram (same as Bianca)", "it explains itself")
tap()
eq(summoned[#summoned], 21, "a tap rides the copy")
eq(ns.MountCard.IsShown(), true, "the card says whose it is")
mountUp(ns, 21)
eq(next(M.data().counts), nil, "copies teach nothing")
getOff(ns)
targetSpell = nil
UnitName = unitName

-- The mount's middle stays in the middle of the wheel for the whole turn. Its
-- model stands on its origin, and the client won't centre one already loaded.
ns, HC, world, M = load()
C_MountJournal.GetMountInfoExtraByID = function(id) return id + 5000, "", "", false, MOUNTS[id][2], 4 end
M.Forget()
CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD = 1, 1
Enum = Enum or {}
Enum.ModelBlendOperation = Enum.ModelBlendOperation or { None = 0 }
local quiet = { __index = function() return function() end end }
local tall = 3
local at, yaw, centred, aim, far = { 0, 0, 0 }, 0.5, true, nil, nil
local actor = setmetatable({
    GetYaw = function() return 0.5 end,
    SetYaw = function(_, value) yaw = value end,
    SetPosition = function(_, x, y, z) at = { x, y, z } end,
    SetUseCenterForOrigin = function(_, x, y, z) centred = x or y or z end,
    GetActiveBoundingBox = function() return -1, -0.5, 0, 2, 0.5, tall end,
    SetOnModelLoadedCallback = function(self, fn) self.loaded = fn end,
    SetModelByCreatureDisplayID = function(self) self.loaded(self) end,
    IsLoaded = function() return true end,
}, quiet)
local dip, tilt = true, true -- the journal scene moves its aim as it zooms
local camera = setmetatable({
    GetYaw = function() return 2.62 end,
    SetTargetSpline = function(_, value) dip = value end,
    SetOrientationSpline = function(_, value) tilt = value end,
    SetTarget = function(_, x, y, z) aim = { x, y, z } end,
    SetZoomDistance = function(_, value) far = value end,
}, quiet)
local create = CreateFrame
CreateFrame = function(kind, ...)
    local made = create(kind, ...)
    if kind == "ModelScene" then
        made.TransitionToModelSceneID = function() end
        made.GetActorByTag = function() return actor end
        made.GetActiveCamera = function() return camera end
        made.GetCameraFieldOfView = function() return 0.8 end
    end
    return made
end
ns.MountWheel.Open(false)
local shown
for _, entry in ipairs(ns.MountWheel.Entries()) do if entry.mount and not shown then shown = entry end end
ns.MountWheel.Point(112, shown.angle)
ns.MountWheel.Describe()
for _ = 1, 4 do
    ns.MountWheel.Update(1.7)
    local cos, sin = math.cos(yaw), math.sin(yaw)
    local off = math.abs(at[1] + 0.5 * cos) + math.abs(at[2] + 0.5 * sin) + math.abs(at[3] + 1.5)
    eq(off < 1e-6, true, "the mount turns about its middle")
end
eq(centred, false, "nothing else moves it as well")
eq(aim[1] == 0 and aim[2] == 0 and aim[3] == 0, true, "the camera looks at the middle")
eq(dip, nil, "and stays on it when zoomed in"); eq(tilt, nil, "without turning")
eq(far > 3, true, "from far enough back to see all of it")

-- The Stable's stage draws with the same code, but stands mounts on its floor.
local floor
ns.MountStable.Open()
ns.MountStable.Parts().turner:GetScript("OnUpdate")(ns.MountStable.Parts().turner, 0.1)
floor = at[3]
tall = 1; actor.loaded(actor)
eq(math.abs(at[3] - floor) < 1e-6, true, "a low mount and a tall one stand on the same floor")
eq(at[3] < -1, true, "with the feet near the bottom, not the middle")
tall = 3
do
    local stage, was = ns.MountStable.Parts(), yaw
    local x = 100
    local cursor = GetCursorPosition
    GetCursorPosition = function() return x, 0 end
    stage.turner:GetScript("OnMouseDown")(stage.turner)
    was = yaw; stage.turner:GetScript("OnUpdate")(stage.turner, 1)
    eq(yaw, was, "holding a mount stops it turning")
    x = 150; stage.turner:GetScript("OnUpdate")(stage.turner, 0)
    eq(yaw ~= was, true, "dragging turns it")
    stage.turner:GetScript("OnMouseUp")(stage.turner)
    GetCursorPosition = cursor

    -- Paused to begin with, in the same pose for every mount.
    local St, update = ns.MountStable, stage.turner:GetScript("OnUpdate")
    local pose = 2.62 + math.pi + math.rad(55)
    local function posed() return math.abs(math.cos(yaw - pose) - 1) < 1e-6 end
    eq(ns.db.mounts.stable_turn, false, "mounts stand still by default")
    was = yaw; update(stage.turner, 1); eq(yaw, was, "and stay where you turned them")
    eq(posed(), false, "which isn't the pose")
    actor.loaded(actor); eq(posed(), true, "each new mount stands in the pose")
    wow.Click(stage.turn); eq(ns.db.mounts.stable_turn, true, "play is remembered")
    was = yaw; update(stage.turner, 1); eq(yaw ~= was, true, "and sets it turning")
    actor.loaded(actor); eq(posed(), false, "a turning mount isn't posed")
    wow.Click(stage.turn); eq(posed(), true, "pausing goes back to the pose")
    was = yaw; update(stage.turner, 1); eq(yaw, was, "and stays there")
end
CreateFrame = create

-- Random with some mounts likelier than others: the share it quotes is what happens.
ns, HC, world, M = load()
do
    ns.db.mounts.new_place = "RANDOM"
    local seed = 7
    local roll = math.random
    math.random = function(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
    local function shares()
        local seen, last, twice = {}, nil, {}
        for _ = 1, 20000 do
            local id = M.Resolve(M.RANDOM).id
            seen[id] = (seen[id] or 0) + 1
            if id == last then twice[id] = true end
            last = id
        end
        return seen, twice
    end
    local function agree(what)
        local seen, twice = shares()
        local sum = 0
        for _, mount in ipairs(M.Usable()) do
            local odds = M.Odds(mount); sum = sum + odds
            eq(math.abs(odds - (seen[mount.id] or 0) / 20000) < 0.015, true, what .. ": mount " .. mount.id)
            if M.Chance(mount) == 1 then eq(twice[mount.id], nil, what .. ": an ordinary one never repeats") end
        end
        eq(math.abs(sum - 1) < 1e-9, true, what .. ": the shares add up")
    end
    agree("evenly")
    M.SetChance(M.Find(20), 5); agree("one boosted")
    M.SetChance(M.Find(10), 2); agree("two boosted")
    for _, mount in ipairs(M.Usable()) do M.SetChance(mount, 3) end; agree("all boosted")
    M.data().chances = { [20] = 40 }; eq(M.Chance(M.Find(20)), 1, "a chance that isn't offered counts as normal")
    M.SetHidden(M.Find(20), true); eq(M.Odds(M.Find(20)), nil, "a benched mount has no chance"); M.SetHidden(M.Find(20), false)
    M.SetChance(M.Find(20), 5)
    M.SetPractice(true); M.SetChance(M.Find(20), 1); M.SetPractice(false)
    eq(M.Chance(M.Find(20)), 5, "practice saves nothing")
    math.random = roll
end

-- The Stable page.
local FAMILY_IDS = {}
for _, id in ipairs({ "horse", "wolf", "cat", "ram", "raptor", "kodo", "mech", "undead", "strider", "qiraji", "other" }) do FAMILY_IDS[#FAMILY_IDS + 1] = { id = id } end
local function L_era(from, id) return from.MountLore.Get({ id = id, name = "", family = "cat" }).era end
local function facts_row(stage, wanted)
    local add, found = GameTooltip.AddDoubleLine, nil
    GameTooltip.AddDoubleLine = function(_, name, value) if name == wanted then found = value end end
    stage.facts:GetScript("OnEnter")(stage.facts)
    GameTooltip.AddDoubleLine = add
    return found
end
ns, HC, world, M = load()
do
    local St = ns.MountStable
    for _, mount in ipairs(M.Collected()) do M.SetFavourite(mount, mount.id == 21) end
    ns.MountStable.Open()
    eq(S.pageErrors(HC), "", "the Stable builds")
    local function names()
        local out = {}
        for index, mount in ipairs(St.List()) do out[index] = mount.id end
        return table.concat(out, " ")
    end
    local function part(name) local stage, bar, cards, shown, chosen, empty, panel = St.Parts()
        return ({ stage = stage, bar = bar, cards = cards, shown = shown, chosen = chosen, empty = empty, panel = panel })[name] end
    local function click(button) button:GetScript("OnClick")(button, "LeftButton") end
    local function chip(label)
        for _, button in ipairs(part("panel").chips) do
            if button:IsShown() and (button.more and "more" or button.name) == label then return button end
        end
    end
    eq(names(), "21 20 10 11", "favourites first, then by name")
    eq(part("chosen").id, 21, "the first mount is on the stage")
    eq(part("stage").name:GetText(), "White Ram", "with its name")
    contains(part("stage").kind:GetText(), "Rams", "and family")

    -- The star is the favourite button, and nothing jumps when it's clicked.
    local third = part("cards")[3]
    eq(third.mount.id, 10, "third card")
    click(third.star)
    eq(M.IsFavourite(M.Find(10)), true, "a card's star makes it a favourite")
    eq(third.mount.id, 10, "and leaves the card where it was")
    eq(part("chosen").id, 21, "and the stage alone")
    click(third)
    eq(part("chosen").id, 10, "clicking the card puts it on the stage")
    click(part("stage").favourite)
    eq(M.IsFavourite(M.Find(10)), false, "the stage's star takes it off again")

    -- Orders.
    M.data().counts.town = { [11] = 4, [20] = 1 }; M.data().counts.wild = { [20] = 5 }
    ns.db.mounts.stable_sort = "RIDDEN"; eq(names(), "20 11 10 21", "most ridden counts town and wild")
    ns.db.mounts.stable_sort = "NAME"; eq(names(), "20 10 11 21", "by name")
    local kind = MOUNTS[11][2]
    MOUNTS[11][2] = 470; M.Forget()
    ns.db.mounts.stable_sort = "FASTEST"; eq(names():match("^%d+"), "11", "fastest first")
    ns.MountStable.Open()
    eq(S.pageErrors(HC), "", "the page takes mixed speeds")
    ns.db.mounts.stable_sort = "NAME"
    eq(part("panel"):IsShown(), false, "the filters are out of the way")
    click(part("bar").filters)
    eq(part("panel"):IsShown(), true, "until asked for")
    click(chip("100%")); eq(names(), "11", "100% shows the fast ones")
    eq(part("bar").filters.text, "Filters (1)", "the button says a filter is on")
    eq(chip("60%").count, 3, "each choice counts what it would show")
    click(chip("60%")); eq(names(), "20 10 21", "60% shows the others instead")
    click(chip("60%")); eq(names(), "20 10 11 21", "clicking it again turns it off")
    click(chip("100%")); click(part("bar").all); eq(names(), "20 10 11 21", "and All clears it")
    eq(part("bar").filters.text, "Filters", "with nothing left on")

    -- By zone: ridden there, or set for it.
    M.data().counts["zone:1427"] = { [10] = 2 }; M.data().rules["zone:1427"] = 21
    M.data().counts["zone:1426"] = { [20] = 1 }
    click(part("bar").all)
    eq(part("panel").chips[7].name, "Dun Morogh (here)", "the zone you're in comes first")
    click(chip("Searing Gorge")); eq(names(), "10 21", "a zone shows mounts ridden or set there")
    eq(chip("100%").count, 0, "counts allow for the other filters")
    click(part("bar").families[1]); eq(names(), "10", "a gold icon narrows it further")
    click(part("bar").all)
    click(chip("Not ridden yet")); eq(names(), "10 21", "not ridden yet")
    click(chip("Benched")); eq(names(), "", "one choice from each line")
    M.SetHidden(M.Find(21), true); eq(names(), "21", "benched"); M.SetHidden(M.Find(21), false)

    -- A long list of zones folds up, but keeps the one you chose.
    local info = C_Map.GetMapInfo
    C_Map.GetMapInfo = function(id) return id >= 2000 and { name = "Zone " .. id, mapType = 3, parentMapID = 1415 } or info(id) end
    for id = 2001, 2020 do M.data().counts["zone:" .. id] = { [10] = 1 } end
    click(part("bar").all)
    eq(chip("Zone 2020"), nil, "twenty zones don't fill the panel")
    eq(chip("more").more, 17, "the rest are counted")
    click(chip("more")); click(chip("Zone 2020"))
    eq(names(), "10", "and can be reached")
    click(part("panel").dismiss)
    eq(part("panel"):IsShown(), false, "clicking elsewhere closes it")
    click(part("bar").filters)
    eq(chip("Zone 2020") ~= nil and chip("more") ~= nil, true, "folded again, with the chosen zone in view")
    for _, button in ipairs(part("panel").chips) do
        if button:IsShown() then eq(button.points[1][2] + button:GetWidth() <= part("panel"):GetWidth() - 10, true, "choices stay inside the panel") end
    end
    click(part("panel").dismiss)
    C_Map.GetMapInfo = info
    M.data().counts = { town = { [11] = 4, [20] = 1 }, wild = { [20] = 5 } }; M.data().rules = {}
    MOUNTS[11][2] = kind; M.Forget(); ns.MountStable.ClearFilters()

    -- Filters.
    ns.db.mounts.stable_sort = "NAME"
    St.SetFilter("family", "ram"); eq(names(), "20 21", "one family")
    eq(part("chosen").family, "ram", "the stage follows the filter")
    St.SetFilter("starred", true); eq(names(), "21", "and favourites only")
    St.SetFilter("text", "zzz"); eq(names(), "", "and a search")
    eq(part("empty"):IsShown(), true, "no match says so")
    click(part("bar").all)
    eq(names(), "20 10 11 21", "All clears everything")
    eq(part("empty"):IsShown(), false, "and the message goes")
    St.SetFilter("text", "BROWN"); eq(names(), "10", "search ignores capitals")
    St.SetFilter("text", "rams"); eq(names(), "20 21", "and finds a family")
    St.ClearFilters()
    local lit = {}
    for _, button in ipairs(part("bar").families) do if button:IsShown() then lit[#lit + 1] = button.id end end
    eq(table.concat(lit, " "), "horse ram", "only families you own are offered")

    -- Mounts you don't have yet, with what they take to get.
    click(part("bar").filters)
    local function lit(label) return chip(label).hcSkin.fill == "menuActive" end
    eq(lit("Owned"), true, "owned mounts are the usual view")
    eq(part("bar").filters.text, "Filters", "which doesn't count as a filter")
    eq(chip("Not owned yet").count, 1, "one to get: not the horse nobody sells, or the other side's wolf")
    click(chip("Every mount")); eq(names(), "20 10 11 21 81 40 30", "every mount lists yours first, then the ones to get")
    eq(part("bar").filters.text, "Filters (1)", "and says so")
    click(chip("Owned")); eq(names(), "20 10 11 21", "back to yours")
    eq(part("bar").filters.text, "Filters", "with nothing left on")
    click(chip("Not owned yet")); eq(names(), "81", "only the ones to get")
    eq(M.Find(81), nil, "which never reach the wheel or a pick")
    click(part("panel").dismiss)
    local stage = part("stage")
    local function note(id) return stage.notes[id]:IsShown() and stage.notes[id].text:GetText() or nil end
    state.level = 12
    ns.MountStable.Open()
    eq(stage.name:GetText(), "Black War Tiger", "on the stage")
    contains(stage.kind:GetText(), "Alliance", "says which side")
    eq(note("price"), "100 gold", "what it costs")
    eq(note("needs"), "Requires |cffff6b5elevel 40|r, |cffff6b5eTiger Riding|r and Commander (PvP rank 11)", "what's missing in red, and the rank it can't read plain")
    contains(note("from"), "Lieutenant Karter, Champions' Hall in Stormwind", "the seller")
    eq(note("from"):find("74.6", 1, true), nil, "without coordinates")
    contains(stage.notes.from.hcHint(), "74.6, 67.6", "which are in the tooltip")
    eq(stage.quote:IsShown(), true, "with a quote"); contains(stage.quote:GetText(), "scratched behind the ears", "in Blizzard's own words")
    eq(stage.quote:GetText():sub(1, 1) .. stage.quote:GetText():sub(-1), '""', "quoted like an item's")
    for _, id in ipairs({ "rides", "places", "learning", "chance" }) do eq(note(id), nil, "no " .. id .. " to report") end
    eq(stage.favourite:IsShown() or stage.where:IsShown() or stage.hide:IsShown(), false, "nothing to choose until you own it")
    eq(part("cards")[1].star:IsShown(), false, "or star")
    eq(part("cards")[1].meta:GetText(), "Level 40", "its card has the first thing in the way")
    eq(part("cards")[1].lock:IsShown(), true, "and a lock")
    local tall = stage.notes.price.text.GetStringHeight
    stage.notes.price.text.GetStringHeight = function() return 130 end
    ns.MountStable.Open()
    eq(stage.quote:IsShown(), false, "the quote gives way when there's no room")
    stage.notes.price.text.GetStringHeight = tall

    -- The seller's pin.
    local pin, opened
    UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map, x, y } end }
    C_Map.CanSetUserWaypointOnMap = function() return true end
    C_Map.SetUserWaypoint = function(point) pin = point end
    C_Map.OpenWorldMap = function(map) opened = map end
    world.combat = true; click(stage.notes.from); eq(pin, nil, "no map in combat"); world.combat = false
    click(stage.notes.from)
    eq(pin and pin[1], 1453, "the pin is in Stormwind")
    eq(math.abs(pin[2] - 0.746) < 1e-6 and math.abs(pin[3] - 0.676) < 1e-6, true, "at the seller")
    eq(opened, 1453, "and the map opens there")
    eq(ns.MountStable.IsShown(), false, "with the Stable out of its way")
    ns.MountStable.Open()

    -- Learning to ride: the price, and how far your gold goes.
    C_Reputation = { GetFactionDataByID = function() return { reaction = 5 } end }
    local purse = 45 * 10000
    GetMoney = function() return purse end
    ns.MountStable.Open()
    contains(stage.notes.needs.hcHint(), "Apprentice and Journeyman Riding costs 1,100 gold, and you have 45 gold.", "pointing at it prices the riding too")
    local card = select(10, ns.MountStable.Parts())
    eq(S.pageErrors(HC), "", "the riding skill builds")
    eq(card:IsVisible(), true, "above the stage")
    eq(card.name:GetText(), "Apprentice Riding", "with the next skill only")
    eq(card.bar.label:GetText(), "45 / 100 gold", "and how much of it you have")
    eq(math.abs(card.bar.fill:GetWidth() / (card.bar:GetWidth() - 2) - 0.45) < 0.01, true, "on the bar too"); contains(card.level:GetText(), "Needs level 40", "the level you still need")
    local function icon() return card.level.icon.texCoord[1] end
    local locked, level = icon(), state.level
    state.level = 40; card:GetScript("OnEvent")(card, "PLAYER_LEVEL_UP")
    eq(card.level:GetText(), "Level 40", "which goes quiet once you're there")
    eq(locked == 0 and icon() == 6 / 8, true, "with a lock, then a tick")
    state.level = level
    contains(card.trainer:GetText(), "Ultham Ironhorn", "and your own trainer")
    eq(card.quest:IsShown(), false, "no class quest for this one")
    contains(card.hcHint(), "90 gold once you're Honored with ", "the discount is in the tooltip")
    eq(card.price:GetText(), "90 gold at Honored", "and on the strip")
    local class, faction = UnitClass, UnitFactionGroup
    local function refresh() card:GetScript("OnEvent")(card, "PLAYER_LEVEL_UP") end
    UnitClass = function() return "Paladin", "PALADIN" end
    state.level = 30
    refresh()
    eq(card.price:GetText(), "Free at level 40", "the paladin quest comes first")
    eq(card.bar.label:GetText(), "Level 30 / 40", "levels instead of gold")
    contains(card.trainer:GetText(), "Duthorian Rall", "Alliance quest giver")
    contains(card.hcHint(), "Free", "the quest tooltip matches")
    click(card.train)
    contains(card.trainer:GetText(), "Ultham Ironhorn", "the riding trainer")
    eq(card.bar.label:GetText(), "45 / 100 gold", "training shows gold progress")
    click(card.train)
    UnitFactionGroup = function() return "Horde" end
    refresh()
    contains(card.trainer:GetText(), "Danitha Morr", "Horde quest giver")
    UnitClass = function() return "Warlock", "WARLOCK" end
    refresh()
    contains(card.trainer:GetText(), "Strahad Farsan", "the felsteed quest")
    state.level = 42
    refresh()
    eq(card.bar.label:GetText(), "Level 40 / 40", "level progress stops at the goal")
    C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 75 } end }
    refresh()
    contains(card.price:GetText(), "Materials", "the dreadsteed costs materials")
    contains(card.trainer:GetText(), "Mor'zul", "the dreadsteed quest")
    UnitClass = function() return "Paladin", "PALADIN" end
    refresh()
    contains(card.price:GetText(), "350 gold", "the charger has a cost")
    UnitFactionGroup = faction
    refresh()
    contains(card.trainer:GetText(), "Grayson", "Alliance charger quest")
    UnitClass, state.level, C_SkillInfo = class, level, nil
    refresh()
    local was = state.race
    state.race = "Skyborne"
    card:GetScript("OnEvent")(card, "PLAYER_MONEY")
    eq(card.bar.label:GetText() .. ", " .. card.price:GetText(), "45 / 90 gold, 10% off", "Skyborne pay less at any standing")
    eq(card.hcHint(), "90 gold, including a 10% Skyborne discount.", "and the tooltip says why")
    state.race = was
    purse = 5000 * 10000
    card:GetScript("OnEvent")(card, "PLAYER_MONEY")
    eq(card.bar.label:GetText(), "100 gold saved", "looting moves the bar, and it stops at full")
    eq(card.bar.fill:GetWidth() <= card.bar:GetWidth(), true, "inside its frame")
    C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 75 } end }
    C_Reputation.GetFactionDataByID = function() return { reaction = 6 } end
    card:GetScript("OnEvent")(card, "SKILL_LINES_CHANGED")
    eq(card.name:GetText() .. ", " .. card.bar.label:GetText(), "Journeyman Riding, 900 gold saved", "then the one after, less your discount")
    eq(card.price:GetText(), "10% off", "which the strip mentions")
    contains(card.hcHint(), "900 gold, including a 10% discount", "the trainer tooltip leads with the discounted price")
    C_SkillInfo.GetSkillLineInfoByID = function() return { rank = 150 } end
    card:GetScript("OnEvent")(card, "SKILL_LINES_CHANGED")
    eq(card:IsVisible(), false, "and goes when there are none left")
    eq(ns.MountLore.Riding(), nil, "no more training needed")
    ns.MountStable.Open()
    C_SkillInfo = nil
    local Ride = ns.MountLore.Riding
    eq(Ride(M.Find(10)).name .. Ride(M.Find(10)).price, "Apprentice Riding90 gold", "a slower mount needs the first skill")
    GetMoney = nil
    eq(Ride(M.Find(10)).part, nil, "no bar without a purse to read")
    for race, trainer in pairs(ns.MountLore.TRAINERS) do
        eq(#trainer == 2 and type(trainer[2]) == "string", true, race .. " has a trainer")
    end

    -- The "i".
    local rows, double = {}, GameTooltip.AddDoubleLine
    GameTooltip.AddDoubleLine = function(_, name, value) rows[name] = value end
    local function facts() rows = {}; stage.facts:GetScript("OnEnter")(stage.facts); return rows end
    eq(facts().Type, "Ground", "the i has the type"); eq(rows.Family, "Sabers", "family")
    eq(rows.Faction, "Alliance", "side"); eq(rows.Expansion, "Classic", "and expansion")
    eq(rows.Rides, nil, "and no rides for one you don't have")
    GameTooltip.AddDoubleLine = double
    eq(L_era(ns, 3111), "WoW Forever", "Forever's own mounts say so"); eq(L_era(ns, 125), "Burning Crusade", "later ones too")

    -- Standing and the race's free one.
    local L = ns.MountLore
    C_Reputation = { GetFactionDataByID = function() return { reaction = 5 } end }
    local function get(id) return L.Get({ id = id, missing = true, type = MOUNTS[id] and MOUNTS[id][2] or 469 }) end
    eq(get(11).price, "18 gold", "needing Exalted means the lower price"); eq(get(11).priceHint, "18 gold, including a 10% discount for being Honored with Stormwind.", "and the tooltip has the sum")
    contains(get(11).needs, "|cffff6b5eExalted with Stormwind (you're ", "standing you don't have yet is in red")
    C_Reputation.GetFactionDataByID = function() return { reaction = 8 } end
    eq((get(11).needs or ""):find("Exalted"), nil, "and gone once you do")
    state.race = "Human"
    eq(get(11).free, "Free with Your First Horse", "your own race has a free one")
    C_Reputation.GetFactionDataByID = function() return { reaction = 5 } end
    eq((get(11).needs or ""):find("Exalted"), nil, "and needs no standing")
    eq(get(91).price, "200 gold", "Friendly pays full price"); eq(get(91).priceHint, "180 gold once you're Honored with Stormwind.", "and hears about the discount")
    C_Reputation.GetFactionDataByID = function(id) return { reaction = id == 2779 and 6 or 4 } end
    eq(get(2952).price, "180 gold", "Honored with the High Order counts for galestriders"); contains(get(2952).free, "Free for Skyborne", "free for some")
    eq(get(55).price, "200 gold", "no discount where none is known"); eq(get(55).priceHint, nil, "or mention of one")
    contains(get(55).needs, "Riding", "it still needs riding")
    C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 150 } end }
    local grown, known = state.level, ns.isSpellKnownSafe; state.level = 60; ns.isSpellKnownSafe = function() return true end
    state.race = nil; C_Reputation.GetFactionDataByID = function() return { reaction = 8 } end
    eq(get(91).needs, nil, "nothing in the way, nothing said"); eq(get(91).simple, "180 gold", "so the card has the price")
    C_SkillInfo = nil; state.level = grown; ns.isSpellKnownSafe = known
    C_Reputation.GetFactionDataByID = function() return { reaction = 8 } end
    state.race = nil
    contains(L.Get({ id = 9 }).from, "Wetlands", "Black Stallions are only sold in Wetlands")
    contains(L.Get({ id = 3067 }).from, "Huey Sunnydale", "each side has its own trader")
    eq(L.Get({ id = 30 }).from, "Not known yet", "an unknown one says so")
    eq(L.Get({ id = 81, source = "Blizzard's words" }).from:find("Karter") ~= nil, true, "a known seller beats the journal")
    eq(L.Obtainable(83), false, "no other class's mounts"); eq(L.Obtainable(80), false, "or side's")
    for id, source in pairs(L.SOURCES) do
        for _, one in ipairs(source.from and { source } or { source.Alliance, source.Horde }) do
            local at = one.at
            eq(at == nil or (#at == 3 and at[1] > 1400 and at[2] > 0 and at[2] < 100 and at[3] > 0 and at[3] < 100), true, "a real spot for " .. id)
            eq((one.cost or one.gold) ~= nil, true, "a cost for " .. id)
        end
    end
    -- The ones this character can't have, to look through.
    click(part("bar").filters); click(chip("Out of reach")); eq(names(), "40 30", "the other side's, and one nobody sells")
    click(part("panel").dismiss)
    eq(part("cards")[1].meta:GetText(), "Horde only", "the card says who can"); eq(part("cards")[2].meta:GetText(), "Not available yet", "or that nobody can")
    eq(part("cards")[1].lock:IsShown(), true, "with a lock on theirs"); eq(part("cards")[2].lock:IsShown(), false, "and none on one nobody can get")
    click(part("cards")[2]); eq(note("needs"), "Not available in Forever yet", "the stage agrees"); eq(stage.notes.needs.art:IsShown(), false, "with no lock either")
    click(part("cards")[1]); eq(note("needs"), "Horde only", "and the stage says why"); eq(stage.notes.needs.art:IsShown(), true, "with its lock")
    eq(note("price") or note("from"), nil, "with nothing to shop for")
    eq(stage.favourite:IsShown(), false, "or choose"); eq(M.Find(40), nil, "and the wheel never sees it")
    eq(L.Why({ id = 83 }), "Warlocks only", "a class mount says whose it is")
    eq(L.Why({ id = 51, side = "Horde" }), "Retired from the original game", "a retired one never looks like the other side's")
    eq(L.Why({ id = 3112, unfinished = true }), "Still a work in progress", "a placeholder says so")
    eq(L.Why({ id = 81 }), "Not available to this character", "and one the game hides")
    for id in pairs(L.RETIRED) do
        eq(L.SOURCES[id], nil, "nobody sells retired mount " .. id); eq(L.ITEMS[id][2], 60, "and it was an epic")
    end
    MOUNTS[50][3] = false; M.Forget(); eq(names(), "40 30 50", "placeholders are here too")
    for _, mount in ipairs(St.List()) do if mount.id == 50 then eq(mount.name, "Test", "without their tag"); eq(L.Why(mount), "Still a work in progress", "but still known as one") end end
    MOUNTS[50][3] = true; M.Forget()
    -- With no mount at all, the ones to get fill the page.
    for _, id in ipairs({ 10, 11, 20, 21 }) do MOUNTS[id][3] = false end
    M.Forget(); St.ClearFilters(); eq(names(), "81 11 21", "no mounts yet shows what there is")
    for _, id in ipairs({ 10, 11, 20, 21 }) do MOUNTS[id][3] = true end
    M.Forget(); St.ClearFilters(); eq(names(), "20 10 11 21", "then yours once you have some")

    -- Where to ride: here, groups, everywhere and any zone.
    C_Map.GetMapChildrenInfo = function(map, kind, deep)
        return map == 947 and kind == 3 and deep and { { mapID = 1427 }, { mapID = 1426 } } or nil
    end
    local places = select(8, St.Parts())
    M.data().rules = { all = 11 }
    M.SetHidden(M.Find(20), true); M.SetHidden(M.Find(20), false)
    click(part("cards")[1]); eq(part("chosen").id, 20, "a mount to place")
    -- Each icon is a cell of one texture: a half-open eye would mean a wrong cell.
    local function cell(button) return button.art.cell end
    for _, button in ipairs({ stage.favourite, stage.where, stage.hide }) do
        button.art.SetTexCoord = function(self, left) self.cell = left * 8 end
    end
    local function places_hint() return stage.where.hcHint() end
    local function hide_title() return stage.hide.hcHintTitle() end
    contains(places_hint(), "Make this your mount for a zone", "the pin explains itself")
    click(stage.where)
    eq(places:IsShown(), true, "the places open")
    eq(places.top[1].name, "Here, in Dun Morogh", "this zone first")
    eq(places.top[3].now:GetText(), "Pinto Horse", "each place says what it has now")
    click(places.top[1]); eq(M.data().rules["zone:1426"], 20, "set for this zone")
    eq(cell(stage.where), 4, "the pin turns gold")
    eq(places_hint(), "Yours in Dun Morogh.", "and says where")
    contains(part("cards")[1].meta:GetText(), "1 place", "the card counts it")
    eq(note("places"), "Your mount in Dun Morogh", "and so does the stage")
    for _, id in ipairs({ "needs", "price", "free", "from" }) do eq(note(id), nil, "one of yours has no " .. id) end
    click(places.top[3]); eq(M.data().rules.all, 20, "takes over everywhere else")
    click(places.top[2]); eq(M.data().rules.group, 20, "and groups")
    eq(places_hint(), "Yours in a group, everywhere else, in Dun Morogh.", "every place it has")
    click(places.top[2]); eq(M.data().rules.group, nil, "clicking again clears it")
    local function listed() local out = {} for _, row in ipairs(places.rows) do if row:IsShown() then out[#out + 1] = row.name end end return table.concat(out, ",") end
    eq(listed(), "Dun Morogh,Searing Gorge", "every zone by name")
    places.search:SetText("sear"); places.search:GetScript("OnTextChanged")(places.search)
    eq(listed(), "Searing Gorge", "found by searching")
    M.SetHidden(M.Find(20), true)
    click(places.rows[1]); eq(M.data().rules["zone:1427"], 20, "a zone you aren't in")
    eq(M.IsHidden(M.Find(20)), false, "a mount you place can be picked again")
    places.search:SetText("zzz"); places.search:GetScript("OnTextChanged")(places.search)
    eq(places.nothing:IsShown(), true, "no such zone says so")
    click(places.dismiss); eq(places:IsShown(), false, "clicking elsewhere closes it")
    M.data().rules = { ["zone:1427"] = 20 }
    click(stage.where); eq(listed(), "Searing Gorge,Dun Morogh", "its own zones lead next time")
    local counted = M.data().counts["zone:1427"]
    M.data().counts["zone:1427"] = { [11] = 1 }
    St.SetFilter("zone", 1427); click(places.rows[1])
    eq(names(), "11", "the filter lets go of it")
    eq(part("chosen").id, 20, "clearing a place keeps its mount on the stage")
    click(places.dismiss)
    M.data().counts["zone:1427"] = counted
    M.data().rules = {}
    for zone = 1, 7 do M.data().rules["zone:" .. zone] = 20 end
    contains(places_hint(), "and 2 more.", "a long list is cut short")
    M.data().rules = {}; St.ClearFilters()
    click(part("cards")[1])
    eq(cell(stage.where), 5, "an outline once it has none")
    eq(cell(stage.hide), 2, "an open eye")
    eq(hide_title(), "Bench mount", "that offers the bench")

    -- The gear: the background, and this mount's chance.
    local setup = select(9, St.Parts())
    stage.scene.SetTexture = function(self, path) self.path = path end
    ns.MountStable.Open()
    eq(ns.db.mounts.stable_scene, "FAMILY", "each family's own background to begin with")
    contains(stage.scene.path, "MountScene_ram", "a ram gets the mountains")
    click(stage.gear); eq(setup:IsShown(), true, "the gear opens its options")
    click(part("cards")[2]); contains(stage.scene.path, "MountScene_horse", "a horse gets the farm")
    click(part("cards")[1])
    click(setup.scenes[3]); eq(stage.scene:IsShown(), false, "none is none")
    click(setup.scenes[2]); eq(stage.scene:IsShown(), true, "and back")
    contains(stage.scene.path, "MountStage", "to the stable, for every family")
    click(setup.scenes[1])
    eq(setup.odds:GetText(), "About 25% of random picks.", "four mounts share evenly")
    click(setup.chances[4]); eq(M.Chance(M.Find(20)), 5, "five times as likely")
    contains(setup.odds:GetText(), "About 6", "and it says what that comes to")
    contains(facts_row(stage, "Random picks"), "About 6", "the i has it"); eq(facts_row(stage, "Rides"), tostring(M.Rides(M.Find(20))), "with your rides")
    eq(note("chance"), "5x as likely when random", "and the stage mentions it")
    click(setup.chances[1]); eq(M.data().chances[20], nil, "normal leaves nothing saved")
    click(setup.dismiss); eq(setup:IsShown(), false, "clicking elsewhere closes it")
    for _, one in ipairs(FAMILY_IDS) do
        local file = io.open("textures/MountScene_" .. one.id .. ".blp", "rb")
        eq(file ~= nil and file:read(4), "BLP2", one.id .. " has a background"); if file then file:close() end
    end

    -- Practice lends every mount, so the whole page can be tried without one.
    local saved = M.cfg().rules
    M.SetPractice(true); ns.MountStable.Open()
    contains(names(), "81", "practice mounts count as owned")
    for _, card in ipairs(part("cards")) do if card:IsShown() and card.mount.id == 81 then click(card) end end
    eq(part("chosen").id, 81, "a borrowed mount takes the stage")
    eq(stage.where:IsShown(), true, "with somewhere to ride")
    eq(note("price"), "100 gold", "and its price")
    click(stage.where); click(places.top[1])
    eq(M.data().rules["zone:1426"], 81, "practice remembers the place")
    eq(saved["zone:1426"], nil, "without saving it")
    click(places.dismiss)
    M.SetPractice(false); eq(M.data().rules["zone:1426"], nil, "and forgets it afterwards")
    ns.MountStable.Open()

    -- Hidden mounts stay in reach, at the end.
    click(part("cards")[1]); click(part("stage").hide)
    eq(M.IsHidden(M.Find(20)), true, "the eye hides the mount")
    contains(part("cards")[1].meta:GetText(), "Benched", "and the card says so")
    eq(part("stage").kind:GetText():match("Benched"), "Benched", "and so does the stage")
    eq(cell(stage.hide), 3, "the eye is crossed out")
    eq(hide_title(), "Unbench mount", "and offers the way back")
    eq(names(), "10 11 21 20", "hidden mounts sort last")
    click(part("stage").hide)
    eq(M.IsHidden(M.Find(20)), false, "and the eye brings it back")
    eq(hide_title(), "Bench mount", "and offers the bench again")
    eq(part("stage").kind:GetText():match("Benched"), nil, "with nothing left saying it is benched")

    -- A long name has room: it stops before the star.
    local card = part("cards")[1]
    eq(card.text:GetWidth() + 66 + 31 <= card:GetWidth(), true, "names stay clear of the star")
    eq(card.meta:GetText(), "6 rides", "and the line below is only what you've done")
    click(part("cards")[1]); contains(stage.notes.rides.text:GetText(), "Ridden 6 times", "which the stage has too")
    M.data().counts = {}; ns.MountStable.Open()
    eq(card.meta:IsShown(), false, "an unridden mount is just its name"); eq(note("rides"), "Not ridden yet", "and the stage is never blank")
    -- Kevin's Prideclaw at level 27: owned, but not rideable yet.
    MOUNTS[3111] = { "Cerulean Prideclaw", 454, true }; state.usable[3111] = false; state.level = 27; M.Forget(); St.ClearFilters()
    ns.MountStable.Open()
    for _, one in ipairs(part("cards")) do if one:IsShown() and one.mount.id == 3111 then click(one); card = one end end
    eq(note("needs"), "Requires |cffff6b5elevel 60|r and |cffff6b5eJourneyman Riding|r", "one of yours you can't ride yet says why")
    contains(stage.notes.needs.hcHint(), "Riding costs", "with the price of learning")
    eq(note("price") or note("from") or note("rides"), nil, "and nothing to buy")
    eq(card.meta:GetText(), "Level 60", "its card too"); eq(card.lock:IsShown(), true, "with a lock")
    state.usable[3111] = true; M.Forget(); ns.MountStable.Open()
    eq(note("needs"), nil, "gone once the game lets you ride it"); eq(note("rides"), "Not ridden yet", "ready for its first outing")
    MOUNTS[3111] = nil; M.Forget(); St.ClearFilters()
    eq(card.meta:GetWidth() + 66 < card:GetWidth(), true, "and stay inside the card")
end
-- Every family still leaves room to search.
do
    for id, kind in ipairs({ 455, 457, 461, 463, 465, 467, 241, 470 }) do MOUNTS[600 + id] = { "Mount " .. id, kind, true } end
    MOUNTS[620] = { "Strider", 471, true }; MOUNTS[621] = { "Oddity", 1, true }
    M.Forget(); ns.MountStable.ClearFilters()
    local _, bar = ns.MountStable.Parts()
    local count = 0
    for _, button in ipairs(bar.families) do if button:IsShown() then count = count + 1 end end
    eq(count >= 10, true, "a full row of families")
    eq(bar.search:GetWidth() >= 72, true, "leaves room to search")
end
local odd = load({ mounts = { stable_sort = "RARITY" } })
eq(odd.db.mounts.stable_sort, "FAVOURITE", "an unknown order falls back")

-- Random opens like a family: any mount, or favourites only.
local function lucky(choice)
    local W = ns.MountWheel
    W.Open(false)
    local luck = W.Entries()[1]
    eq(luck.choice, "random", "random leads the ring")
    W.Point(112, luck.angle)
    for _, pick in ipairs(luck.picks) do if pick.choice == choice then W.Point(192, pick.angle); eq(W.Selected(), pick, "its picks fan out") end end
    W.Describe(); W.Release(false)
end
ns, HC, world, M = load()
for _, mount in ipairs(M.Usable()) do M.SetFavourite(mount, false) end
ns.db.mounts.scope = "once"
local rode, said = #summoned, #wow.printed
lucky("favourite")
eq(#summoned, rode, "with no favourites it doesn't ride something else")
contains(S.printedSince(said), "no favourites yet", "and says why")
lucky("random")
eq(#summoned, rode + 1, "any mount still works")
M.SetFavourite(M.Find(20), true)
lucky("favourite")
eq(summoned[#summoned], 20, "favourites only rides a favourite")

-- A cast cut short and another mount ridden instead: the ride counts for the
-- mount that turned up.
ns, HC, world, M = load()
local function total(id)
    local n = 0
    for _, list in pairs(ns.db.mounts.counts) do n = n + (list[id] or 0) end
    return n
end
M.Summon(M.Find(20), "new")
state.mounted, state.active = true, 21
M.OnMountChanged()
eq(total(20), 0, "a cancelled summon isn't counted")
eq(total(21) > 0, true, "the mount you got on is")
state.mounted, state.active = false, nil
M.OnMountChanged()
-- The same, with a journal that's slow to name what turned up.
timers = {}
local wrong, right = total(20), total(21)
M.Summon(M.Find(20), "new")
state.mounted, state.active = true, nil
M.OnMountChanged()
state.active = 21
for _, timer in ipairs(timers) do timer.fn() end
eq(total(20), wrong, "a slow journal doesn't credit the cancelled summon")
eq(total(21) > right, true, "and the mount you got on counts")
state.mounted, state.active, timers = false, nil, {}
M.OnMountChanged()

-- A star changed in the journal shows straight away.
eq(M.IsFavourite(M.Find(21)), false, "not a favourite yet")
local info = C_MountJournal.GetMountInfoByID
C_MountJournal.GetMountInfoByID = function(id)
    local all = { info(id) }
    if id == 21 then all[7] = true end
    return unpack(all, 1, 12)
end
eq(M.IsFavourite(M.Find(21)), true, "starring it in the journal is enough")
C_MountJournal.GetMountInfoByID = info

-- Rides from the action bars: swapping without getting off, a journal that's
-- slow to answer, and nothing counted twice.
ns, HC, world, M = load()
local function display() M.events.scripts.OnEvent(M.events, "PLAYER_MOUNT_DISPLAY_CHANGED") end
local function later()
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do timer.fn() end
end
local function here(id) return (ns.db.mounts.counts["zone:1426"] or {})[id] or 0 end
later()
mountUp(ns, 20); later()
eq(here(20), 1, "a ride from the bars counts")
display(); later()
eq(here(20), 1, "once, however often its look changes")
mountUp(ns, 21)
eq(here(21), 1, "swapping straight to another counts too")
display(); later()
eq(here(20) + here(21), 2, "and once")
display(); state.active = 20; later()
eq(here(20), 2, "a swap the journal was slow to show still counts")
getOff(ns); later()
state.mounted, state.active = true, nil
display()
state.active = 11
later()
eq(here(11), 1, "so does a mount the journal was slow to name")
M.events.scripts.OnEvent(M.events, "PLAYER_ENTERING_WORLD")
display(); later()
eq(here(11), 1, "a loading screen isn't a new ride")
state.active = nil
M.events.scripts.OnEvent(M.events, "PLAYER_ENTERING_WORLD")
state.active = 11
display(); later()
eq(here(11), 1, "even if the journal wasn't ready for it")
getOff(ns); later()
state.mounted, state.active = true, nil
display()
getOff(ns); later()
mountUp(ns, 11); later()
eq(here(11), 2, "getting off and on again is one")
getOff(ns); later()

-- The middle of the wheel always has a way out and a way to the settings, and
-- each remember choice says what it does.
ns, HC, world, M = load()
W = ns.MountWheel
ns.db.mounts.scope = "zone"
W.Open(false); W.Point(0, 0); W.Describe()
eq(W.Texts().why, "In Dun Morogh, from now on", "the zone is named")
eq(W.Texts().scroll, "Scroll for options", "the middle says to scroll")
eq(W.Texts().note, "Scroll for options", "and so does the note")
W.CycleScope(-1)
eq(W.Texts().scope, "Always in groups", "scrolling moves on")
eq(W.Texts().why, "In any party or raid, whatever the zone", "groups are explained")
W.CycleScope(-1)
eq(W.Texts().scope .. ": " .. W.Texts().why, "Everywhere else: Where no zone or group mount is set", "so is everywhere else")
W.CycleScope(-1)
eq(W.Texts().scope .. ": " .. W.Texts().why, "Just this once: Ride it now, change nothing else", "and just this once")
local close, cog = W.Buttons()
eq(close:IsShown() and cog:IsShown(), true, "both buttons show with nothing picked")
W.Point(112, W.Entries()[2].angle); W.Describe()
eq(close:IsShown() and cog:IsShown(), true, "and while a mount is picked")
W.Point(0, 0)
close.scripts.OnEnter(close); W.Describe()
eq(W.Texts().scroll, "Close", "the X says what it does")
close.scripts.OnLeave(close); W.Describe()
eq(W.Texts().scroll, "Scroll for options", "until you leave it")
before = #summoned
close.scripts.OnClick(close)
eq(W.IsOpen(), false, "the X closes the wheel")
local opened
local show = ns.MountStable.Open
ns.MountStable.Open = function() opened = "Stable" end
W.Open(false); cog.scripts.OnClick(cog)
eq(opened, "Stable", "the cog opens the Stable")
eq(W.IsOpen(), false, "and closes the wheel")
opened = nil
W.Open(true); W.Point(0, 0); close.scripts.OnEnter(close); W.Release(true)
eq(W.IsOpen(), false, "letting go of the key on the X closes it too")
W.Open(true); W.Point(0, 0); cog.scripts.OnEnter(cog); W.Release(true)
eq(opened, "Stable", "and on the cog opens the Stable")
W.Open(true); W.Point(0, 0); W.Release(true)
eq(W.IsOpen(), true, "a button left behind isn't pressed next time")
W.Close()
ns.MountStable.Open = show
eq(#summoned, before, "none of it rides anything")

-- Asking what a tap would do doesn't use up a random pick.
ns.db.mounts.new_place = "RANDOM"
local roll, rolls = math.random, 0
math.random = function(...) rolls = rolls + 1; return roll(...) end
contains(M.Explain(), "a random mount here", "a random policy names no mount")
eq(rolls, 0, "and explaining it rolls nothing")
local before_rules = ns.db.mounts.rules
for _, policy in ipairs({ "random", "favourite" }) do
    ns.db.mounts.rules = { ["zone:1426"] = policy }
    contains(M.Explain(), "the speed key rides a ", "a zone set to " .. policy .. " names the policy")
end
eq(rolls, 0, "and rolls nothing either")
ns.db.mounts.rules = before_rules
math.random = roll
ns.db.mounts.new_place = "LEARNED"

-- Practice keeps its own scope.
ns.db.mounts.scope = "zone"
M.SetPractice(true)
ns.MountWheel.Open(false)
local scrolls = 0
for _, frame in ipairs(wow.frames) do
    if frame.parent == SpeedsterMountWheel and frame.scripts.OnMouseWheel then
        M.SetScope("zone")
        frame.scripts.OnMouseWheel(frame, 1)
        eq(M.Scope(), "once", "scrolling changes it in practice, wherever the pointer is")
        scrolls = scrolls + 1
    end
end
eq(scrolls, 4, "over the wheel, its middle and both buttons")
eq(ns.db.mounts.scope, "zone", "and leaves the saved one alone")
M.SetPractice(false)
eq(M.Scope(), "zone", "which is back afterwards")

-- A druid's click only leaves a form when it's about to ride.
ns, HC, world, M = load("DRUID")
ns.MountWheel.Open(false)
local click
for _, frame in ipairs(wow.frames) do
    if frame.parent == SpeedsterMountWheel and frame.scripts.PostClick then click = frame end
end
local function payload(pointing)
    ns.MountWheel.Open(false)
    if pointing then ns.MountWheel.Point(112, ns.MountWheel.Entries()[2].angle) else ns.MountWheel.Point(0, 0) end
    if click.scripts.PreClick then click.scripts.PreClick(click, "LeftButton") end
    return click:GetAttribute("macrotext1")
end
eq(payload(true), "/cancelform", "riding leaves the form")
eq(payload(false), "", "closing the wheel doesn't")
state.moving = true
eq(payload(true), "", "nor does remembering on the move")
state.moving = false
M.SetPractice(true)
eq(payload(true), "", "nor does practice")
M.SetPractice(false)
eq(payload(true), "/cancelform", "and it's back after practice")

-- The only mount of its family wears the family's emblem among other emblems.
-- With just a few mounts they all keep their own icons.
local function ringMount(name)
    ns.MountWheel.Open(false)
    for _, entry in ipairs(ns.MountWheel.Entries()) do if entry.name == name then return entry end end
end
ns, HC, world, M = load()
eq(ringMount("Black Ram").emblem, nil, "a few mounts keep their icons")
ns, HC, world, M = load()
MOUNTS[21] = nil
for id = 100, 108 do MOUNTS[id] = { "Horse " .. id, 469, true } end
M.Forget()
local lone = ringMount("Black Ram")
eq(lone.kind, "mount", "a lone ram is still picked straight from the ring")
eq(lone.emblem, 4, "and wears the gold ram")

-- Ask mode opens the wheel from a tap.
ns, HC, world, M = load(nil, { enabled = true, mounts = { new_place = "WHEEL", hold = 9, scope = "nonsense" } })
eq(ns.db.mounts.hold, 0.6, "saved numbers are kept in range")
eq(ns.db.mounts.scope, "zone", "saved choices are checked")
tap()
eq(ns.MountWheel.IsOpen(), true, "a tap opens the wheel when asked to")

-- A shaman leaves Ghost Wolf with the same press.
ns, HC, world, M = load("SHAMAN")
M.Usable()
state.form = 1
eq(tap(), "/cancelform", "the press leaves the form")
eq(summoned[1], 20, "then rides")
contains(S.primary():GetAttribute("macrotext"), "Spell 2645", "then the class macro is back")
state.moving = true
contains(tap(), "Spell 2645", "on the move it's Ghost Wolf")

-- One Stable window, with its own tabs and size.
do
    local ns, HC, world, M = load()
    local settings, stable = HC.Settings, ns.MountStable
    local rank = 0
    C_SkillInfo = { GetSkillLineInfoByID = function(id) return id == 762 and { rank = rank } or nil end }
    S.menuItem(HC, "Mount stable").func()
    eq(stable.IsShown(), true, "the minimap opens the Stable")
    eq(settings:IsShown(), false, "separate from settings")
    eq(stable.window.gallery.content:GetWidth(), 764, "the full gallery fits before settings has opened")
    wow.Click(stable.window.choices)
    eq(wow.Visible(SpeedsterMountChoices), true, "Choices is in the Stable")
    eq(wow.Visible(SpeedsterMountStage), false, "the gallery steps aside")
    local frame = stable.window
    wow.Click(frame.stable)
    eq(wow.Visible(SpeedsterMountStage), true, "back to the gallery")
    local stage, bar, cards, _, _, _, _, _, _, strip = stable.Parts()
    local function at(part) local point = part.points[#part.points]; return point[#point] end
    eq(wow.Visible(strip) and strip.name:GetText(), "Apprentice Riding", "the next riding skill sits on top")
    eq(at(stage), -60, "with the stage below it")
    rank = 75; strip.scripts.OnEvent(strip, "SKILL_LINES_CHANGED")
    eq(strip.name:GetText(), "Journeyman Riding", "then the next rank")
    M.cfg().stable_riding = false; stable.Relayout()
    eq(wow.Visible(strip), false, "the setting hides it")
    M.cfg().stable_riding = true; stable.Relayout()
    eq(wow.Visible(strip), true, "and brings it back")
    rank = 150; strip.scripts.OnEvent(strip, "SKILL_LINES_CHANGED")
    eq(wow.Visible(strip), false, "it goes once both are learned")
    eq(at(stage), 0, "and the stage moves up")
    eq(frame.reset:IsShown(), false, "nothing to put back at the default size")
    local moved
    frame.StartMoving = function() moved = true end
    frame.handle.scripts.OnDragStart(frame.handle)
    eq(moved and select(2, frame.handle:GetPoint(1)) == nil and frame.handle:GetHeight() == 66, true, "the whole top drags the window")
    local model, card, scene = stage.model:GetWidth(), cards[1]:GetWidth(), stage.scene:GetWidth()
    frame:SetSize(1240, 780); frame.scripts.OnSizeChanged(frame, 1240, 780)
    eq(stage.model:GetWidth() .. " " .. stage.scene:GetWidth(), model .. " " .. scene, "the mount and its artwork stay the same size")
    eq(stage:GetWidth(), 1240 - 68, "while the stage fills the window")
    eq(math.abs(cards[1]:GetWidth() - card) < 60, true, "the cards barely change")
    eq(at(cards[4]) == at(cards[1]), true, "and a fourth fits across")
    eq(frame.resize:IsShown(), true, "the standalone window can be resized")
    local started, stopped
    frame.StartSizing = function(_, edge) started = edge end
    frame.StopMovingOrSizing = function() stopped = true end
    frame.resize.scripts.OnMouseDown(frame.resize, "LeftButton")
    eq(started, "BOTTOMRIGHT", "the grip starts a resize")
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -30)
    frame:SetSize(900, 780)
    frame.scripts.OnSizeChanged(frame, 900, 780)
    frame.resize.scripts.OnMouseUp(frame.resize, "LeftButton")
    eq(stopped, true, "letting go stops resizing")
    eq(frame.reset:IsShown(), true, "a new size can be put back")
    stable.Close()
    local saved = ns.db
    ns, HC, world, M = load(nil, saved)
    stable, settings = ns.MountStable, HC.Settings
    stable.Open()
    eq(stable.window:GetWidth(), 900, "width survives a reload")
    eq(stable.window:GetHeight(), 780, "height survives a reload")
    eq(stable.window:GetPoint(), "TOPLEFT", "the anchor survives a reload")
    eq(select(4, stable.window:GetPoint()), 40, "the horizontal position survives a reload")
    wow.Click(stable.window.reset)
    eq(stable.window:GetWidth() .. "x" .. stable.window:GetHeight(), "784x636", "Default size puts it back")
    eq(M.cfg().stable_size, nil, "for good")
    eq(stable.window.reset:IsShown(), false, "and the link goes")
    stable.Close()
    settings:Show("Speed")
    settings:Hide()
    local click = HC.Minimap.button:GetScript("OnClick")
    click(HC.Minimap.button, "LeftButton")
    eq(stable.IsShown() and not settings:IsShown(), true, "a rider's left-click opens the Stable")
    click(HC.Minimap.button, "LeftButton")
    eq(stable.IsShown(), false, "and closes it")
    local function opensSettings(why)
        click(HC.Minimap.button, "LeftButton")
        eq(settings:IsShown() and settings.selected, "Speed", "settings open on the last page " .. why)
        eq(stable.IsShown(), false, "not the Stable, " .. why)
        settings:Hide()
    end
    M.cfg().stable_minimap = false; opensSettings("with the setting off"); M.cfg().stable_minimap = true
    rank = 0; opensSettings("before you can ride"); rank = 150
    local combat = InCombatLockdown
    InCombatLockdown = function() return true end
    eq(tostring(HC.spec.minimap.leftClickLabel), "settings", "and the tooltip says settings in combat")
    InCombatLockdown = combat
    eq(tostring(HC.spec.minimap.leftClickLabel), "mount stable", "or the Stable otherwise")
    settings:Show("Speed")
    eq(#settings.pages.Mounts.tabs, 1, "only mount settings in settings")
    C_SkillInfo = nil
end

-- The Choices tab: what's picked where, from standard dropdowns.
do
    ns, HC, world, M = load()
    C_Map.GetMapChildrenInfo = function()
        return { { mapID = 1426, name = "Dun Morogh", mapType = 3 }, { mapID = 1427, name = "Searing Gorge", mapType = 3 } }
    end
    local data = M.data()
    ns.MountStable.Open("Choices")
    eq(S.pageErrors(HC), "", "Choices builds")
    local parts = SpeedsterMountChoices.parts
    local function rows() local n = 0; for _, row in ipairs(parts.rows) do if row:IsShown() then n = n + 1 end end return n end
    -- The open dropdown's choices, in order.
    local function listed()
        local found = {}
        for _, frame in ipairs(wow.frames) do
            local list = frame.search and frame.content and wow.Visible(frame) and frame
            if list then
                for _, item in ipairs(wow.frames) do
                    if rawget(item, "parent") == list.content and item.label and item:IsShown() then found[#found + 1] = item end
                end
                return found, list
            end
        end
        error("no dropdown is open", 2)
    end
    local function pick(button, label)
        wow.Click(button)
        for _, item in ipairs((listed())) do
            if item.label:GetText() == label then wow.Click(item); return end
        end
        error("the dropdown has no " .. label, 2)
    end
    eq(parts.group.Title:GetText() .. "/" .. parts.zone.Title:GetText() .. "/" .. parts.all.Title:GetText(),
        "In a group/Dun Morogh/Everywhere else", "the order, with the zone's own name")
    eq(parts.group.pick:GetText() .. "/" .. parts.all.pick:GetText(), "No preference/Use default", "nothing set yet")
    contains(parts.all.pick.hcHint(), "Your default choice is Smart pick.", "Use default says what that is")
    eq(parts.copy:IsShown(), true, "copying is said to come first")
    eq(parts.empty:IsShown() and wow.Visible(parts.add), true, "no zones yet, and one place to add them")
    eq(parts.add.pick:GetText(), "Choose a zone", "which says what it wants")
    contains(parts.empty.text:GetText(), "Ride the same mount three times in a row", "and how to get one")
    eq(parts.reset.enabled, false, "nothing to reset")
    M.cfg().learn_after, M.cfg().copy = 0, false; ns.refreshOptions()
    eq(parts.empty.text:GetText():find("in a row"), nil, "no promise to learn when it's off")
    eq(parts.copy:IsShown(), false, "and no copy line without copying")
    M.cfg().learn_after = 3; ns.refreshOptions()

    pick(parts.zone.pick, "Pinto Horse")
    eq(data.rules["zone:1426"], 11, "the dropdown sets the zone")
    eq(parts.zone.note:GetText(), "Manual", "as your own choice")
    eq(rows(), 0, "the zone you're in isn't listed twice"); eq(parts.empty:IsShown(), false, "nor called empty")
    eq(parts.others:IsShown(), true, "there are just no others")
    wow.Click(parts.add.pick)
    local zones = listed()
    eq(#zones .. zones[1].label:GetText(), "1Searing Gorge", "Add a zone leaves out this zone and zones already set")
    wow.Click(zones[1])
    eq(parts.add.pick:GetText(), "Choose a zone", "it's ready for another")
    eq(rows() .. parts.rows[1].Title:GetText() .. "/" .. parts.rows[1].pick:GetText(), "1Searing Gorge/Choose a mount", "the zone waits for its mount")
    eq(data.rules["zone:1427"], nil, "with nothing saved")
    wow.Click(parts.rows[1].clear)
    eq(rows(), 0, "the cross takes it away again"); eq(parts.undo:IsShown(), false, "with nothing to undo")
    pick(parts.add.pick, "Searing Gorge")
    wow.Click(parts.rows[1].pick)
    local _, list = listed()
    list.search:SetText("ram"); list.search:GetScript("OnTextChanged")(list.search, true)
    eq((listed())[1].label:GetText(), "Black Ram", "you can search the mounts")
    wow.Click((listed())[1])
    eq(data.rules["zone:1427"], 20, "and it's set"); eq(rows(), 1, "and listed")
    local row = parts.rows[1]
    eq(row.Title:GetText() .. "/" .. row.pick:GetText(), "Searing Gorge/Black Ram", "by name")
    pick(row.pick, "Random mount")
    eq(data.rules["zone:1427"], M.RANDOM, "changed in place")

    M.SetRule("zone:1427", 20, "LEARNED")
    eq(row.note:GetText(), "Learned", "a learned one says so")
    wow.Click(row.clear)
    eq(data.rules["zone:1427"], nil, "the cross forgets it"); eq(rows(), 0, "straight away")
    eq(parts.message:GetText(), "Searing Gorge forgotten.", "and says what went")
    wow.Click(parts.undo)
    eq(data.rules["zone:1427"], 20, "Undo brings it back"); eq(data.origins["zone:1427"], "LEARNED", "as it was")
    eq(parts.undo:IsShown(), false, "once")
    wow.Click(row.clear); timers[#timers].fn()
    eq(parts.undo:IsShown(), false, "Undo leaves by itself")
    data.rules["zone:1427"] = 21; ns.refreshOptions()
    eq(row.note:GetText(), "", "an older choice isn't labelled")
    MOUNTS[21][3] = false; M.Forget(); ns.refreshOptions()
    eq(row.pick:GetText(), "White Ram", "a mount that's gone keeps its name")
    contains(row.note:GetText(), "Unavailable", "and is marked")
    MOUNTS[21][3] = true; M.Forget(); data.hidden[21] = true; ns.refreshOptions()
    contains(row.note:GetText(), "Benched", "so is a benched one")

    zone = 1427; ns.refreshOptions()
    eq(parts.zone.Title:GetText(), "Searing Gorge", "the zone row follows you")
    eq(parts.rows[1].Title:GetText(), "Dun Morogh", "and the last zone joins the list")

    data.favourites[10], data.chances[10], data.streaks.x = true, 3, { id = 1 }
    data.counts["zone:1426"] = { [20] = 2 }
    ns.refreshOptions()
    wow.Click(parts.reset)
    contains(HC.Dialog.frame.text:GetText(), "ride counts and learning progress", "reset says what goes")
    eq(next(data.rules) ~= nil, true, "and waits for an answer")
    wow.Click(HC.Dialog.frame.accept)
    for _, key in ipairs({ "rules", "origins", "counts", "streaks" }) do eq(next(data[key]), nil, key .. " cleared") end
    eq(data.favourites[10] and data.hidden[21] and data.chances[10], 3, "favourites, benched and chances stay")
    eq(parts.reset.enabled, false, "nothing left to reset")

    -- Riding: what the learning settings add up to, and the notices.
    HC.Settings:Show("Mounts")
    local function says(default, after, text)
        M.cfg().new_place, M.cfg().learn_after = default, after; ns.refreshOptions()
        eq(ns.MountLesson:GetText(), text, default .. " after " .. after)
    end
    says("LEARNED", 2, "Ride the same mount twice in a row to remember it for that zone.")
    says("LEARNED", 0, "Zones are only remembered manually. Smart pick still uses your riding history.")
    says("RANDOM", 0, "Zones are only remembered manually.")
    says("RANDOM", 3, "Only mounts you choose yourself count towards remembering a zone.")
    M.CanRide = function() return true end
    M.cfg().enabled = false; ns.refreshOptions()
    eq(ns.MountTry.enabled, false, "no wheel with mounting off")
    M.cfg().enabled = true; ns.refreshOptions()
    eq(ns.MountTry.enabled, true, "and back with it")
    local function shown(text)
        for _, region in ipairs(wow.regions) do
            if region.GetText and region:GetText() == text and wow.Visible(region) then return region end
        end
    end
    ns, HC, world, M = load()
    local W, collected = ns.MountWheel, M.Collected
    HC.Settings:Show("Mounts")
    for _, text in ipairs({ "Practice mode", "Practice mounts" }) do
        eq(shown(text), nil, "practice is only in the command")
    end
    M.CanRide = function() return false end; ns.refreshOptions()
    eq(ns.MountTry.enabled, false, "no wheel before riding is learned")
    M.CanRide = function() return true end; ns.refreshOptions()
    ns.MountTry:GetScript("OnClick")(ns.MountTry)
    eq(W.IsOpen(), true, "the button opens the wheel")
    eq(M.InPractice(), false, "the real one, with your own mounts")
    W.Close()
    M.Collected = function() return {} end; ns.refreshOptions()
    eq(ns.MountTry.enabled, false, "no wheel to open without a mount")
    M.Collected = collected; ns.refreshOptions()
    eq(shown("Exit practice"), nil, "no practice notice yet")
    M.SetPractice(true); ns.refreshOptions()
    eq(shown("Exit practice") ~= nil, true, "practice says it's on")
    M.SetPractice(false); ns.refreshOptions()
    eq(shown("Exit practice"), nil, "and goes with it")
    eq(S.pageErrors(HC), "", "all without an error")
end

-- Window themes swap in place. The Stable and the ride card follow.
do
    local St, Skin, Card = ns.MountStable, HC.Skin, ns.MountCard
    local function parts()
        local stage, bar, cards, shown, chosen = St.Parts()
        return { stage = stage, bar = bar, cards = cards, shown = shown, chosen = chosen }
    end
    eq(Skin.Key(), "ivy", "Ivy is the default")
    ns.MountStable.Open()
    St.ClearFilters()
    local first = parts()
    first.cards[2]:GetScript("OnClick")(first.cards[2], "LeftButton")
    local picked = St.Parts() and select(5, St.Parts()).id
    St.SetFilter("text", "r"); first.bar.search:SetText("r")
    picked = select(5, St.Parts()).id
    Card.Show(M.Find(20))
    local card = SpeedsterMountCard

    eq(Skin.Choose("forge"), true, "another theme is picked")
    local second = parts()
    eq(second.stage ~= first.stage, true, "with a Stable of its own")
    eq(wow.Visible(second.stage), true, "which is on screen")
    eq(wow.Visible(first.stage), false, "in place of the old one")
    eq(second.chosen.id, picked, "the same mount is on the stage")
    eq(second.bar.search:GetText(), "r", "the search is still there")
    Card.Show(M.Find(21))
    eq(SpeedsterMountCard ~= card, true, "the ride card matches")
    eq(card:IsShown(), false, "and the old one is gone")

    second.cards[1]:GetScript("OnClick")(second.cards[1], "LeftButton")
    picked = select(5, St.Parts()).id
    second.bar.search:SetText("")
    St.ClearFilters()
    eq(Skin.Choose("ivy"), true, "and back again")
    local third = parts()
    eq(third.stage, first.stage, "to the first window's Stable")
    eq(third.cards, first.cards, "and its cards")
    eq(third.chosen.id, picked, "with the mount picked since")
    eq(third.stage.name:GetText(), M.Find(picked).name, "named on the stage")
    eq(third.bar.search:GetText(), "", "and the search cleared")
    eq(SpeedsterMountFilterButton, third.bar.filters, "the Filters button is this window's")
    St.SetFilter("starred", true); St.ClearFilters()
    eq(#third.cards > 0 and third.cards[1]:IsShown(), true, "the cards still follow the filters")
    Card.Show(M.Find(20))
    eq(card:IsShown(), true, "the first card comes back")
    Card.Hide()
    ns.MountStable.Open("Choices"); ns.MountStable.Open()
    for _, tab in ipairs({ "Mounts", "Speed" }) do
        HC.Settings:Show(tab)
        eq(Skin.Choose("moonwell") and Skin.Choose("ivy"), true, "swaps on " .. tab)
        eq(St.tab, "Stable", "the gallery stays selected")
        eq(wow.Visible((select(10, St.Parts()))), true, "the riding skill follows the theme")
    end
    eq(S.pageErrors(HC), "", "all without an error")
end

-- The card asks once in each place ----------------------------------------------
local function asked(ns) return ns.MountCard.IsShown() and SpeedsterMountCard.keep:IsShown() or false end
for name, answer in pairs({
    ["Always here"] = function(card) card.keep.scripts.OnClick(card.keep) end,
    ["Pick another"] = function(card, ns) card.change.scripts.OnClick(card.change); ns.MountWheel.Close() end,
    x = function(card)
        local open, items = HC.Menu.Open
        HC.Menu.Open = function(_, list) items = list end
        card.no.scripts.OnClick(card.no); HC.Menu.Open = open
        eq(items[1].text, "Don't ask in Dun Morogh", "the x offers this place"); eq(#items, 2, "or everywhere")
        items[1].func()
    end,
}) do
    ns, HC, world, M = load()
    ns.db.mounts.card = true
    ns.db.mounts.learn_after = 0
    local function ride() tap(); local id = summoned[#summoned]; mountUp(ns, id); getOff(ns); world.clock = world.clock + 60; return asked(ns) end
    eq(ride(), true, name .. ": it asks in a new place")
    ns.MountCard.Hide(); eq(ride(), true, name .. ": and again while it has no answer")
    answer(SpeedsterMountCard, ns); ns.MountCard.Hide()
    eq(ride(), false, name .. ": but not once it's answered")
    ns.MountCard.Show(M.Find(21), "Same as Bianca"); eq(asked(ns), false, name .. ": nor for a copied mount")
    zone = 1427; if ns.Mounts.OnZone then ns.Mounts.OnZone() end
    ns.MountCard.Hide(); eq(ride(), true, name .. ": somewhere else is a new question"); zone = 1426
    if name == "x" then M.ResetHistory() else M.SetRule("zone:1426", nil) end
    ns.MountCard.Hide(); eq(ride(), true, name .. ": and forgetting lets it ask again")
end

-- Or never again, from any card.
ns, HC, world, M = load()
ns.MountCard.Show(M.Find(21), "Same as Bianca", true)
local offered
local openMenu = HC.Menu.Open
HC.Menu.Open = function(_, list) offered = list end
SpeedsterMountCard.no.scripts.OnClick(SpeedsterMountCard.no); HC.Menu.Open = openMenu
eq(#offered, 1, "a card with no question only offers never")
offered[1].func()
eq(ns.MountCard.IsShown(), false, "never puts it away"); eq(ns.db.mounts.card, false, "and turns the setting off")
tap(); eq(#summoned, 1, "the key still rides"); eq(ns.MountCard.IsShown(), false, "without a card")

-- Forever has its own links, and one row in the wheel.
ns.MountStable.Open()
local link
HC.Dialog.Link = function(_, spec) link = spec end
local stage, _, _, _, chosen = ns.MountStable.Parts()
stage.link.scripts.OnClick(stage.link)
eq(link.url, "https://www.wowhead.com/forever/spell=" .. chosen.id * 100, "the Forever link")
ns.MountWheel.Open(false)
for _, band in ipairs(ns.MountWheel.Bands()) do eq(band:IsShown(), false, "no ground and flying bands") end

ns, HC, world, M = load()
assert(loadfile("tests/journal.lua"))(ns, eq, S.world.hooks)
print("test_mounts: ok")
