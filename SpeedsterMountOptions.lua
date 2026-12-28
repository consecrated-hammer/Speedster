local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The Mounts settings page. SpeedsterOptions.lua adds it, to set its place
-- in the rail.

local function cfg() return M.cfg() end
local function on() return cfg().enabled end

local function riding(panel, y)
    local dependent = {}
    local function needs(row) dependent[#dependent + 1] = row; return row end
    local row
    _, y = UI.Header(panel, "Speed key", y, "Interface\\Icons\\Ability_Mount_RidingHorse")
    _, y = UI.Check(panel, "Ride mounts with the speed key", "Tap while standing outdoors to ride. Hold for the mount wheel. On the move, indoors, in water or in combat the key uses class movement.", y,
        on, function(v) cfg().enabled = v; ns.refreshSpeedButton() end)
    row, y = UI.Dropdown(panel, "In a new place", "What a tap does where nothing is remembered. Learned pick goes by where, when and with whom you've ridden each mount.", y,
        { "LEARNED", "FAVOURITE", "RANDOM", "WHEEL" }, { "Learned pick", "Random favourite", "Random mount", "Open the wheel" },
        function() return cfg().new_place end, function(v) cfg().new_place = v end)
    needs(row)
    row, y = UI.Check(panel, "Copy your target's mount", "Target a mounted player and tap to ride the same mount. If you don't have it, you get one from the same family, or your usual mount.", y,
        function() return cfg().copy end, function(v) cfg().copy = v end)
    needs(row)
    row, y = UI.Check(panel, "Press again to dismount", "Tap the speed key while mounted to get off.", y,
        function() return cfg().dismount end, function(v) cfg().dismount = v end)
    needs(row)
    row, y = UI.Check(panel, "Fastest mounts only", "Leave slower mounts off the wheel once you can ride faster ones.", y,
        function() return cfg().fastest end, function(v) cfg().fastest = v end)
    needs(row)

    _, y = UI.Header(panel, "Learning", y, "Interface\\Icons\\INV_Misc_Book_09")
    row, y = UI.Dropdown(panel, "Remember after", "Ride the same mount this many times in a row in one zone and it becomes that zone's mount.", y,
        { 0, 2, 3, 5 }, { "Never", "2 rides", "3 rides", "5 rides" },
        function() return cfg().learn_after end, function(v) cfg().learn_after = v end)
    needs(row)
    row, y = UI.Check(panel, "Learn from other buttons", "Also learn when you mount from your action bars or the mount journal.", y,
        function() return cfg().learn_own end, function(v) cfg().learn_own = v end)
    needs(row)

    _, y = UI.Header(panel, "Mount wheel", y, "Interface\\Icons\\INV_Misc_PocketWatch_01")
    row, y = UI.Slider(panel, "Hold time", "How long to hold the speed key before the wheel opens.", y, 0.15, 0.6, 0.05,
        function() return cfg().hold end, function(v) cfg().hold = v end,
        function(v) return ("%.2f s"):format(v) end)
    needs(row)
    row, y = UI.Dropdown(panel, "Wheel position", "Where the wheel opens.", y, { "CURSOR", "SCREEN" }, { "At the pointer", "Screen centre" },
        function() return cfg().wheel_at end, function(v) cfg().wheel_at = v end)
    needs(row)
    row, y = UI.Slider(panel, "Wheel size", nil, y, 0.7, 1.4, 0.05,
        function() return cfg().wheel_scale end, function(v) cfg().wheel_scale = v end,
        function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end)
    needs(row)
    row, y = UI.Check(panel, "Mount details", "The note beside the wheel also shows how often you ride a mount and where it's remembered.", y,
        function() return cfg().details end, function(v) cfg().details = v end)
    needs(row)
    row, y = UI.Check(panel, "Practise with sample mounts", "Try the wheel and the speed key with every mount your faction can own. Works anywhere out of combat, even on a flight. Nothing is ridden or saved. Lasts until you turn it off or reload.", y,
        M.InPractice, function(v) M.SetPractice(v); ns.refreshOptions() end)
    needs(row)
    if M.DevBuild() then
        row, y = UI.Dropdown(panel, "Practice mounts", "Dev builds only. My mounts shows the wheel with just the ones this character owns, wherever you are.", y,
            { "ALL", "OWN" }, { "Every mount", "My mounts" },
            function() return cfg().practice_mounts end, function(v)
                cfg().practice_mounts = v
                if M.InPractice() then M.SetPractice(true) end
                ns.refreshOptions()
            end)
        needs(row)
    end
    local try
    try, y = UI.ActionButton(panel, y, "Try the wheel", function()
        if not M.InPractice() and #M.Usable() == 0 then M.SetPractice(true); ns.refreshOptions() end
        ns.MountWheel.Open(false)
    end, "Open the mount wheel. With no mount to ride yet, it turns on practice first.")

    _, y = UI.Header(panel, "Mount card", y, "Interface\\Icons\\INV_Misc_Note_01")
    row, y = UI.Check(panel, "Show card in new places", "A small card with Keep and Change when Speedster picks a mount for you. It stops once the zone's mount is remembered.", y,
        function() return cfg().card end, function(v) cfg().card = v end)
    needs(row)
    row, y = UI.Slider(panel, "Card time", "How long the card stays after you've mounted. Point at it to keep it open.", y, 3, 20, 1,
        function() return cfg().card_seconds end, function(v) cfg().card_seconds = v end,
        function(v) return v .. " s" end)
    needs(row)
    _, y = UI.ActionButton(panel, y, "Re-centre mount card", ns.MountCard.ResetPosition, "Put the card back in its starting place. Drag it to move it.")

    UI.OnRefresh(panel, function()
        for _, item in ipairs(dependent) do item:SetAlpha(on() and 1 or 0.5) end
        UI.SetEnabled(try, on())
    end)
    return y
end

-- A list of rows that grows and shrinks with its data.
local function list(panel, top, build, fill, items, emptyText)
    local rows = {}
    local empty = UI.Text(panel, emptyText, top)
    local function render()
        local data = items()
        empty:SetShown(#data == 0)
        for index, item in ipairs(data) do
            local row = rows[index]
            if not row then
                row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
                row:SetSize(UI.CONTENT_WIDTH, 34)
                row:SetPoint("TOPLEFT", UI.PAD, top - (index - 1) * 38)
                T.Surface(row, "raised", "edge")
                row.label = UI.FontString(row, "GameFontHighlight")
                row.detail = UI.FontString(row, "GameFontHighlightSmall", "muted")
                build(row, render)
                rows[index] = row
            end
            row.item = item
            fill(row, item)
            row:Show()
        end
        for index = #data + 1, #rows do rows[index]:Hide() end
        local bottom = top - math.max(1, #data) * 38 - 12
        if panel.hcSetBottom then panel.hcSetBottom(bottom) end
        return bottom
    end
    UI.OnRefresh(panel, render)
    return render()
end

local function choices()
    local items = {
        { value = "none", label = "Not set" },
        { value = M.RANDOM, label = "Random mount" },
        { value = M.FAVOURITE, label = "Random favourite" },
    }
    -- Only what a tap could ride, plus anything already remembered.
    local listed, mounts = {}, M.Usable()
    if #mounts == 0 then mounts = M.Collected() end
    for _, mount in ipairs(mounts) do
        listed[mount.id] = true
        items[#items + 1] = { value = mount.id, label = mount.name }
    end
    for _, choice in pairs(M.data().rules) do
        if type(choice) == "number" and not listed[choice] then
            listed[choice] = true
            items[#items + 1] = { value = choice, label = M.Describe(choice) }
        end
    end
    return items
end

local function rulePicker(panel, label, hint, y, scope)
    local _, bottom = UI.SearchPicker(panel, label, hint, y, {
        items = choices, width = 240,
        get = function()
            local key = M.ScopeKey(scope)
            return key and M.data().rules[key] or "none"
        end,
        set = function(value)
            local key = M.ScopeKey(scope)
            if key then M.SetRule(key, value ~= "none" and value or nil) end
        end,
    })
    return bottom
end

local function remembered(panel, y)
    _, y = UI.Header(panel, "Always ride", y, "Interface\\Icons\\INV_Misc_Map_01")
    y = rulePicker(panel, "In this zone", "The mount for the zone you're in now.", y, "zone")
    y = rulePicker(panel, "In a group", "Comes before the zone's mount while you're grouped.", y, "group")
    y = rulePicker(panel, "Everywhere else", "Used where nothing else is remembered.", y, "all")
    _, y = UI.ActionButton(panel, y, "Forget everything learned", function()
        HC.Dialog:Confirm({ title = "Forget everything learned",
            text = "Forget every remembered zone, group and ride? Favourites and hidden mounts stay.", accept = "Forget",
            onAccept = function()
                local data = M.data()
                data.rules, data.counts, data.streaks = {}, {}, {}
                ns.refreshOptions()
            end })
    end, "Start again with a clean slate. Favourites and hidden mounts stay.", "danger", 220)
    _, y = UI.Header(panel, "Zones", y, "Interface\\Icons\\INV_Misc_Map_01")
    return list(panel, y, function(row)
        row.label:SetPoint("LEFT", 12, 0)
        row.detail:SetPoint("LEFT", 210, 0)
        row.forget = UI.Button(row, 80, 24)
        row.forget:SetPoint("RIGHT", -8, 0)
        row.forget:SetText("Forget")
        row.forget:SetScript("OnClick", function() M.SetRule(row.item.key, nil) end)
    end, function(row, item)
        row.label:SetText(item.zone)
        row.detail:SetText(M.Describe(item.choice))
    end, function()
        local zones = {}
        for key, choice in pairs(M.data().rules) do
            local id = tonumber(key:match("^zone:(%d+)$"))
            if id then zones[#zones + 1] = { key = key, zone = M.ZoneName(id), choice = choice } end
        end
        table.sort(zones, function(a, b)
            if a.zone ~= b.zone then return a.zone < b.zone end
            return a.key < b.key
        end)
        return zones
    end, "Zones you ride in will appear here.")
end

local familyNames = {}
for _, family in ipairs(M.families) do familyNames[family.id] = family.name end

local function stable(panel, y)
    _, y = UI.Text(panel, "Favourites are picked more often. Hidden mounts are never picked.", y)
    y = y - 6
    return list(panel, y, function(row, render)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(26, 26)
        row.icon:SetPoint("LEFT", 6, 0)
        row.label:SetPoint("LEFT", 42, 0)
        row.detail:SetPoint("LEFT", 260, 0)
        row.hide = UI.Button(row, 64, 24)
        row.hide:SetPoint("RIGHT", -8, 0)
        row.hide:SetScript("OnClick", function() M.SetHidden(row.item, not M.IsHidden(row.item)); render() end)
        row.favourite = UI.Button(row, 90, 24)
        row.favourite:SetPoint("RIGHT", row.hide, "LEFT", -6, 0)
        row.favourite:SetScript("OnClick", function() M.SetFavourite(row.item, not M.IsFavourite(row.item)); render() end)
    end, function(row, mount)
        local hidden, favourite = M.IsHidden(mount), M.IsFavourite(mount)
        row.icon:SetTexture(mount.icon)
        row.label:SetText(mount.name)
        T.Text(row.label, favourite and "accent" or "text")
        row.detail:SetText(familyNames[mount.family])
        row.hide:SetText(hidden and "Show" or "Hide")
        row.favourite:SetText(favourite and "Unfavourite" or "Favourite")
        row.icon:SetAlpha(hidden and 0.35 or 1)
        row.label:SetAlpha(hidden and 0.5 or 1)
    end, M.Collected, "Your mounts will appear here once you have one.")
end

function ns.addMountSettings()
    HC.Settings:NewPage({ name = "Mounts", description = "Tap your speed key to ride, hold it for the mount wheel.",
        tabs = { { name = "Riding", build = riding }, { name = "Remembered", build = remembered }, { name = "Stable", build = stable } } })
end
