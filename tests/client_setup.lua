-- Gives client_check.py a stable of mounts and a rider who uses it: taps,
-- holds, points, clicks and scrolls, so the wheel and card run in a client
-- that has only Blizzard's real functions and widget methods.
local wow, client = ...
local world = client.world
local RETAIL = select(4, GetBuildInfo()) >= 100000
local TYPES = RETAIL and { 230, 402, 254, 424, 407, 241, 231, 436, 424 } or { 469, 459, 455, 460, 463, 470, 466, 468, 474 }
local mounts, active, pointer = {}, nil, { 960, 540 }
for id = 1, 24 do mounts[id] = { "Sample Mount " .. id, TYPES[id % #TYPES + 1] } end
for _, id in ipairs({ 55, 81, 85, 107, 125 }) do mounts[id] = { "Missing Mount " .. id, 458, missing = true } end

C_MountJournal.GetMountIDs = function()
    local ids = {}
    for id in pairs(mounts) do ids[#ids + 1] = id end
    return ids
end
C_MountJournal.GetMountInfoByID = function(id)
    return mounts[id][1], id, 1, active == id, true, 0, id % 7 == 0, false, nil, false, not mounts[id].missing, id, false
end
C_MountJournal.GetMountInfoExtraByID = function(id) return 1000 + id, "Sample words.",
		RETAIL and "|cFFFFD200Vendor:|r Mei Francis|n|cFFFFD200Zone:|r Dalaran|n|cFFFFD200Cost:|r 2000|TINTERFACE\\MONEYFRAME\\UI-GOLDICON.BLP:0|t" or "", false, mounts[id][2], 1 end
C_MountJournal.GetMountUsabilityByID = function() return not world.combat, nil end
C_MountJournal.SummonByID = function(id) active, world.mounted = id, true end
C_MountJournal.Dismiss = function() active, world.mounted = nil, false end
GetCursorPosition = function() return pointer[1], pointer[2] end

local function edge(button, mouse, down)
    for _, script in ipairs({ "PreClick", "PostClick" }) do
        if button.scripts[script] then client.Try(button.scripts[script], button, mouse, down) end
    end
end
local function press(button, mouse, seconds)
    edge(button, mouse, true)
    client.Advance(seconds or 0.05)
    edge(button, mouse, false)
    client.Advance(0.1)
end
local function changed() client.Fire("PLAYER_MOUNT_DISPLAY_CHANGED"); client.Advance(0.5) end
local function touch(name)
    for index = 1, #wow.frames do
        local frame = wow.frames[index]
        local node, inside = frame, false
        while node do inside = inside or node == _G[name]; node = rawget(node, "parent") end
        if inside and wow.Visible(frame) then
            for _, script in ipairs({ "OnEnter", "OnLeave" }) do
                if frame.scripts[script] then client.Try(frame.scripts[script], frame) end
            end
            if frame.scripts.OnMouseWheel then client.Try(frame.scripts.OnMouseWheel, frame, 1) end
            if frame.scripts.OnDragStart then
                client.Try(frame.scripts.OnDragStart, frame)
                client.Try(frame.scripts.OnDragStop, frame)
            end
        end
    end
end

local function ride()
    client.step = "Riding"
    SpeedsterDB.mounts.card = true
    local key, floating = _G.Speedster_SpeedButton, _G.SpeedsterFloatingButton
    world.moving, world.mounted, active = false, false, nil
    client.Advance(5)
    for _ = 1, 4 do
        press(key, "LeftButton"); changed()
        if _G.SpeedsterMountCard then touch("SpeedsterMountCard") end
        client.Advance(10)
        press(key, "LeftButton"); changed()
        client.Advance(5)
    end
    client.step = "Copy a mount"
    local isPlayer, isUnit, auras, fromSpell = UnitIsPlayer, UnitIsUnit, C_UnitAuras.GetAuraDataByIndex, C_MountJournal.GetMountFromSpell
    UnitIsPlayer = function() return true end
    UnitIsUnit = function() return false end
    C_MountJournal.GetMountFromSpell = function(id) return mounts[id] and id or nil end
    for _, spell in ipairs({ 3, 9999 }) do
        C_UnitAuras.GetAuraDataByIndex = function(_, index) return index == 1 and { spellId = spell } or nil end
        press(key, "LeftButton"); changed()
        client.Advance(10)
        press(key, "LeftButton"); changed()
        client.Advance(5)
    end
    UnitIsPlayer, UnitIsUnit, C_UnitAuras.GetAuraDataByIndex, C_MountJournal.GetMountFromSpell = isPlayer, isUnit, auras, fromSpell
    client.step = "Mount wheel"
    press(floating, "RightButton")
    local wheel = _G.SpeedsterMountWheel
    if not (wheel and wheel:IsShown()) then client.Report("error", "the mount wheel didn't open", "") return end
    for _, distance in ipairs({ 0, 112, 192, 400 }) do
        for step = 0, 11 do
            local x, y = wheel:GetCenter()
            local angle = step * math.pi / 6
            pointer = { (x or 0) + distance * math.sin(angle), (y or 0) + distance * math.cos(angle) }
            client.Advance(0.05)
        end
    end
    touch("SpeedsterMountWheel")
    local x, y = wheel:GetCenter()
    pointer = { x or 0, (y or 0) + 112 }
    client.Advance(0.1)
    for index = 1, #wow.frames do
        local frame = wow.frames[index]
        if rawget(frame, "parent") == wheel and frame.scripts.PostClick then
            client.Try(frame.scripts.PostClick, frame, "LeftButton", false)
        end
    end
    changed()
    press(key, "LeftButton"); changed()
    client.Advance(5)
    press(key, "LeftButton", 0.6) -- a hold
    if wheel:IsShown() then press(key, "LeftButton") end
    client.Try(SlashCmdList.SPEEDSTER, "practice", {})
    press(key, "LeftButton"); press(key, "LeftButton", 0.6); press(key, "LeftButton")
    client.Try(SlashCmdList.SPEEDSTER, "practice", {})
    C_MountJournal.Dismiss(); changed()
    client.step = nil
end

local lifecycle = client.Lifecycle
client.Lifecycle = function(...)
    ride()
    client.step = "Collections"
    CollectionsJournal = CreateFrame("Frame", nil, UIParent)
    MountJournal = CreateFrame("Frame", nil, CollectionsJournal)
    MountJournal:Hide()
    CollectionsJournal_SetTab = function(_, tab) MountJournal:SetShown(tab == 1) end
    SetCollectionsJournalShown = function(shown)
        CollectionsJournal:SetShown(shown)
        if not shown then MountJournal:Hide() end
    end
    client.Fire("ADDON_LOADED", "Blizzard_Collections")
    CollectionsJournal_SetTab(CollectionsJournal, 1)
    client.Advance(0.1)
    local stable = _G.SpeedsterStable
    if stable and stable:IsShown() then
        client.Try(wow.Click, stable.choices, "LeftButton")
        client.Advance(0.1)
        client.Try(wow.Click, stable.stable, "LeftButton")
        if stable.skill then
            client.Try(wow.Click, stable.skill, "LeftButton")
            client.Try(wow.Click, stable.stable, "LeftButton")
        end
    else
        client.Report("error", "Mounts did not open the Stable", "")
    end
    MountJournal:Hide()
    CollectionsJournal:Hide()
    client.step = nil
    return lifecycle(...)
end

-- The first time the Stable page is up: point at, click and drag all of it,
-- and search for something that isn't there.
local advance, visited, chosen = client.Advance, false, false

-- The first time Choices is up: add a zone, change it, forget it, undo, reset.
local function choices(parts)
    chosen = true
    local step = client.step
    client.step = "Mount choices"
    local function press(frame) if wow.Visible(frame) then client.Try(wow.Click, frame, "LeftButton") end end
    local function pick(button, index)
        press(button)
        for _, frame in ipairs(wow.frames) do
            if frame.search and frame.content and wow.Visible(frame) then
                local items = {}
                for _, item in ipairs(wow.frames) do
                    if rawget(item, "parent") == frame.content and item.label and item:IsShown() then items[#items + 1] = item end
                end
                local item = items[math.min(index, #items)]
                if not item then break end
                for _, script in ipairs({ "OnEnter", "OnLeave" }) do client.Try(item.scripts[script], item) end
                press(item)
                return
            end
        end
        client.Report("error", "a Choices dropdown didn't open, or was empty", "")
    end
    pick(parts.group.pick, 4)
    press(parts.group.clear)
    press(parts.undo)
    -- The stand-in client has no world map to list zones from.
    local children = C_Map.GetMapChildrenInfo
    C_Map.GetMapChildrenInfo = function() return { { mapID = 1446, name = "Tanaris", mapType = 3 } } end
    pick(parts.add.pick, 1)
    C_Map.GetMapChildrenInfo = children
    if parts.rows[1] then
        pick(parts.rows[1].pick, 4)
        press(parts.rows[1].clear)
        press(parts.undo)
        press(parts.rows[1].clear) -- so the next run has a zone to add
    end
    press(parts.reset)
    client.step = step
end

client.Advance = function(...)
    local page = not chosen and _G.SpeedsterMountChoices
    if page and wow.Visible(page) then choices(page.parts) end
    local stage = _G.SpeedsterMountStage
    if visited or not (stage and wow.Visible(stage)) then return advance(...) end
    visited = true
    local step, page = client.step, stage:GetParent():GetParent()
    client.Try(wow.Click, _G.SpeedsterMountFilterButton, "LeftButton")
    client.step = "Mount stable"
    for index = #wow.frames, 1, -1 do -- cards before the filters above them
        local frame = wow.frames[index]
        local node, inside = frame, false
        while node do inside = inside or node == page; node = rawget(node, "parent") end
        if inside and wow.Visible(frame) then
            for _, script in ipairs({ "OnEnter", "OnMouseDown", "OnUpdate", "OnMouseUp", "OnUpdate" }) do
                if frame.scripts[script] then client.Try(frame.scripts[script], frame, 0.05) end
            end
            if frame.scripts.OnClick then client.Try(wow.Click, frame, "LeftButton") end
            if not wow.Visible(page) then _G.SpeedsterStable:Show() end -- a seller's pin closes it
            if frame.scripts.OnTextChanged then
                for _, text in ipairs({ "zzz", "sample", "" }) do
                    frame:SetText(text)
                    client.Try(frame.scripts.OnTextChanged, frame, true)
                end
                client.Try(frame.scripts.OnEscapePressed, frame)
            end
            if frame.scripts.OnLeave then client.Try(frame.scripts.OnLeave, frame) end
        end
    end
    -- Where to ride, then a mount that isn't owned.
    client.step = "Where to ride"
    local places = _G.SpeedsterMountPlaces
    local function press(frame) client.Try(wow.Click, frame, "LeftButton") end
    local function filter(value)
        press(_G.SpeedsterMountFilterButton)
        for _, chip in ipairs(_G.SpeedsterMountFilters.chips) do
            if chip.value == value and chip.group and chip.group.id == "owned" then press(chip) break end
        end
        press(_G.SpeedsterMountFilters.dismiss)
    end
    filter("owned")
    press(stage.gear)
    local setup = _G.SpeedsterMountSetup
    for _, list in ipairs({ setup.scenes, setup.chances }) do
        for _, button in ipairs(list) do
            client.Try(button.scripts.OnEnter, button)
            press(button)
            client.Try(button.scripts.OnLeave, button)
        end
    end
    press(setup.dismiss)
    press(stage.where)
    for _, list in ipairs({ places.top, places.rows }) do
        for index, row in ipairs(list) do
            if index > 12 then break end
            if wow.Visible(row) then
                client.Try(row.scripts.OnEnter, row)
                press(row); press(row)
                client.Try(row.scripts.OnLeave, row)
            end
        end
    end
    press(places.dismiss)
    filter("missing")
    press(stage.notes.from)
    _G.SpeedsterStable:Show()
    local strip = stage.riding
    if strip and wow.Visible(strip) then press(strip.train); press(strip.train) end
    filter("owned")
    client.step = step
    return advance(...)
end
