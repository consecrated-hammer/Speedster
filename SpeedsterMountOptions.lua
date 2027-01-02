local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The Mounts settings page. SpeedsterOptions.lua adds it, to set its place
-- in the rail.

local Choices, Art = ns.MountChoices, ns.MountArt
local NOTES, MARKS = "MountNotes", "MountMarks"
local LOCK, COIN, GIFT, SHOE, BOOK, TICK = 0, 1, 2, 3, 5, 6 -- cells in MountNotes
local STAR, PIN, GEAR, INFO = 0, 4, 6, 7 -- cells in MountMarks

local function cfg() return M.cfg() end
local function on() return cfg().enabled end

-- Riding learned and a mount to ride, so there's a wheel to open.
local function ready() return M.CanRide() and #M.Collected() > 0 end

local function openWheel() ns.MountWheel.Open(false) end

-- An offer at the right of the tab bar, on every Mounts tab, once this
-- character can ride. It belongs to the page, so it goes when another page opens.
local function offer(panel)
    local bar, page = HC.Settings.tabBar, (panel.hcHeaderOwner or panel):GetParent()
    local link = UI.Link(page, "Want to see how Speedster works? Try the wheel", openWheel, "GameFontHighlight")
    link:SetPoint("RIGHT", bar, "RIGHT", 0, 2)
    link:SetFrameLevel(bar:GetFrameLevel() + 5)
    local function paint()
        link:SetShown(ready())
        Choices.Enable(link, on())
    end
    for _, event in ipairs({ "SKILL_LINES_CHANGED", "NEW_MOUNT_ADDED" }) do pcall(link.RegisterEvent, link, event) end
    link:SetScript("OnEvent", paint)
    UI.OnRefresh(panel, paint)
    paint()
    ns.MountOffer = link -- for the tests
end

-- Show the class quest first, with the usual trainer and savings a click away.
local function saving(panel, y)
    local first = ns.MountLore.Riding()
    if not first then return y end
    _, y = Choices.Header(panel, "Riding skill", y, NOTES, COIN)
    local card
    card, y = UI.Card(panel, y, first.quest and 126 or 100)
    local art = card:CreateTexture(nil, "BORDER")
    art:SetPoint("TOPRIGHT", -1, -1)
    art:SetPoint("BOTTOMRIGHT", -1, 1)
    art:SetWidth(260)
    art:SetTexture(Art.PATH .. "MountStage")
    art:SetTexCoord(0.08, 0.33, 0.14, 0.36)
    art:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.3))

    card.name = T.Font(UI.FontString(card, "GameFontHighlight"), 15)
    card.name:SetPoint("TOPLEFT", 14, -12)
    card.price = T.Font(UI.FontString(card, "GameFontHighlight", "accent"), 15)
    card.price:SetPoint("TOPRIGHT", -14, -12)
    card.offer = UI.FontString(card, "GameFontHighlightSmall", "muted")
    card.offer:SetPoint("RIGHT", card.price, "LEFT", -10, 0)
    local bar = CreateFrame("Frame", nil, card, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 14, -40)
    bar:SetSize(UI.CONTENT_WIDTH - 28 - 52, 14)
    T.Surface(bar, "field", "edge")
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetPoint("TOPLEFT", 1, -1)
    bar.fill:SetPoint("BOTTOMLEFT", 1, 1)
    bar.fill:SetColorTexture(0.91, 0.69, 0.29)
    bar.label = UI.FontString(card, "GameFontHighlight", "accent")
    bar.label:SetPoint("RIGHT", card, "TOPRIGHT", -14, -47)
    card.bar = bar

    -- An icon and a few words. They follow each other along the line.
    local function fact(sheet, cell, top)
        local text = UI.FontString(card)
        local icon = card:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        Choices.Icon(icon, sheet, cell)
        text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        text.icon = icon
        if top then icon:SetPoint("TOPLEFT", 14, top) end
        return text
    end
    card.gold, card.level, card.trainer = fact(NOTES, COIN), fact(NOTES, LOCK), fact(MARKS, PIN)
    card.quest = fact(NOTES, GIFT)
    local training, previous
    local function paint()
        local skill = ns.MountLore.Riding()
        local quest = skill and skill.quest
        if previous ~= (quest and quest.from) then training = false end
        previous = quest and quest.from
        local route = not training and quest
        card.train:SetShown(quest ~= nil)
        card.train:SetText(training and "Back to class quest" or "Train instead")
        card.name:SetText(skill and skill.name or "Every riding skill learned")
        card.price:SetText(route and route.price or skill and skill.price or "")
        card.offer:SetText(not route and skill and skill.offer or "")
        local part, label
        if route then
            if route.progress then
                part = route.progress / skill.level
                label = ("%d / %d"):format(route.progress, skill.level)
            end
        elseif skill and skill.part then
            part = skill.part
            label = ("%d%%"):format(math.floor(part * 100))
        end
        bar:SetShown(part ~= nil)
        bar.label:SetText(label or "")
        if part then
            bar.fill:SetShown(part > 0)
            bar.fill:SetWidth(math.max(1, (bar:GetWidth() - 2) * part))
        end
        card.quest:SetText(route and route.label or "")
        card.gold:SetText(not route and skill and skill.saved and skill.saved:gsub(" gold$", "") .. " / " .. skill.price or "")
        card.level:SetText(not route and skill and (skill.young and "|cffff8c7aNeeds level %d|r" or "Level %d"):format(skill.level) or "")
        Choices.Icon(card.level.icon, NOTES, skill and skill.young and LOCK or TICK)
        card.trainer:SetText(route and route.from or skill and skill.trainer or "")
        local before
        for _, text in ipairs({ card.quest, card.gold, card.level, card.trainer }) do
            local shown = (text:GetText() or "") ~= ""
            text:SetShown(shown)
            text.icon:SetShown(shown)
            if shown then
                text.icon:ClearAllPoints()
                if before then text.icon:SetPoint("LEFT", before, "RIGHT", 22, 0)
                else text.icon:SetPoint("TOPLEFT", 14, -66) end
                before = text
            end
        end
    end
    card.train = UI.Link(card, "Train instead", function()
        training = not training
        paint()
    end, "GameFontHighlight")
    card.train:SetPoint("TOPLEFT", 14, -94)
    card:EnableMouse(true)
    UI.AttachHint(card, "Riding skill", function()
        local skill = ns.MountLore.Riding()
        if skill and skill.quest and not training then return skill.quest.hint end
        return skill and skill.hint or "You can ride every mount you own."
    end)
    UI.RegisterRow(panel, card, "Riding skill cost and savings")
    for _, event in ipairs({ "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "UPDATE_FACTION" }) do pcall(card.RegisterEvent, card, event) end
    card:SetScript("OnEvent", function(self) if self:IsVisible() then paint() end end)
    UI.OnRefresh(panel, paint)
    paint()
    ns.MountSaving = card -- for the tests
    return y
end

-- What the two learning settings add up to.
local function lesson()
    local smart = cfg().new_place == "LEARNED"
    if cfg().learn_after == 0 then
        return "Zones are only remembered manually." .. (smart and " Smart pick still uses your riding history." or "")
    end
    if not smart then return "Only mounts you choose yourself count towards remembering a zone." end
    return ("Ride the same mount %s in a row to remember it for that zone."):format(Choices.Times())
end

-- Retail: a repair mount once your gear is worn.
local function repairs(panel, y)
    _, y = Choices.Header(panel, "Repairs", y, MARKS, GEAR)
    local parts = {}
    parts.on, y = UI.Check(panel, "Repair mount when worn", "Once your gear is worn enough, the speed key rides a mount with someone aboard to repair it. It comes before your usual mount until you've repaired.", y,
        function() return cfg().repair end, function(v) cfg().repair = v; ns.refreshOptions() end)
    parts.at, y = UI.Slider(panel, "Repair at", "How much is left of your most worn item.", y, 5, 95, 5,
        function() return cfg().repair_at end, function(v) cfg().repair_at = v end, function(v) return v .. "%" end)
    local function name(id)
        for _, mount in ipairs(M.Repairers()) do if mount.id == id then return mount.name end end
        return #M.Repairers() > 0 and "Any you own" or "None owned yet"
    end
    parts.mount, y = UI.SearchPicker(panel, "Repair mount", "Only mounts that can repair are listed. If this one can't be ridden where you are, another you own fills in.", y, {
        width = 220, get = function() return cfg().repair_mount end, label = name,
        set = function(id) cfg().repair_mount = id; ns.refreshOptions() end,
        items = function()
            local items = { { value = 0, label = name(0) } }
            for _, mount in ipairs(M.Repairers()) do items[#items + 1] = { value = mount.id, label = mount.name } end
            return items
        end })
    ns.MountRepairs = parts -- for the tests
    return y
end

local function riding(panel, y)
    offer(panel)
    y = saving(panel, y)
    local row
    _, y = Choices.Header(panel, "Speed key", y, NOTES, SHOE)
    _, y = UI.Check(panel, "Ride mounts with the speed key", "Tap while standing outdoors to ride. Hold for the mount wheel. On the move, indoors" .. (ns.Client.retail and "" or ", in water") .. " or in combat the key uses class movement.", y,
        on, function(v) cfg().enabled = v; ns.refreshSpeedButton() end)
    _, y = UI.Check(panel, "Tap again to dismount", "Tap the speed key while mounted to get off.", y,
        function() return cfg().dismount end, function(v) cfg().dismount = v end)
    _, y = UI.Check(panel, "Copy your target's mount", "Target a mounted player and tap to ride the same mount. If you don't have it, you get one from the same family, or your usual mount.", y,
        function() return cfg().copy end, function(v) cfg().copy = v end)
    if ns.Client.retail then
        local function check(label, hint, key)
            _, y = UI.Check(panel, label, hint, y, function() return cfg()[key] end, function(v) cfg()[key] = v; ns.refreshOptions() end)
        end
        check("Dismount in the air", "Tapping the speed key while flying drops you off your mount. Mind the gap.", "air_dismount")
        check("Mount while swimming", "Tap at the surface or under water to ride. Turn off to use class movement there.", "swim")
        _, y = Choices.Header(panel, "Right mount for the place", y, MARKS, PIN)
        check("Flying mounts where you can fly", "Automatic picks keep to flying mounts where flying is allowed. The wheel still has the rest, and a mount you've chosen yourself comes first.", "fly")
        check("Ground mounts where you can't", "Automatic picks leave flying mounts out where flying isn't allowed. The wheel still has them.", "ground_only")
        check("Aquatic mounts under water", "Automatic picks and the wheel offer aquatic mounts under water. It has its own choice on the Choices tab.", "water")
        y = repairs(panel, y)
    else _, y = UI.Check(panel, "Fastest mounts only", "Once you can ride faster mounts, automatic picks and the wheel leave the slower ones out.", y,
        function() return cfg().fastest end, function(v) cfg().fastest = v end) end

    _, y = Choices.Header(panel, "Mount selection", y, MARKS, STAR)
    _, y = UI.Dropdown(panel, "Default choice", "What a tap does where the Choices tab has nothing set. Smart pick goes by where, when and with whom you've ridden each mount.", y,
        Choices.DEFAULTS, Choices.DEFAULT_NAMES, function() return cfg().new_place end, function(v) cfg().new_place = v; ns.refreshOptions() end)
    _, y = UI.Dropdown(panel, "Remember after", "Ride the same mount this many times in a row in one zone and it becomes that zone's mount.", y,
        { 0, 2, 3, 5 }, { "Never", "2 rides", "3 rides", "5 rides" },
        function() return cfg().learn_after end, function(v) cfg().learn_after = v; ns.refreshOptions() end)
    _, y = UI.Check(panel, "Learn from other buttons", "Also learn when you mount from your action bars or the mount journal.", y,
        function() return cfg().learn_own end, function(v) cfg().learn_own = v end)
    _, y = UI.Check(panel, "Show mount card", "A small card when Speedster picks a mount for you or copies your target's, with a way to keep or change it. It asks once in each place, then leaves you alone.", y,
        function() return cfg().card end, function(v) cfg().card = v end)
    local sentence
    sentence, y = UI.Text(panel, lesson(), y, "text")
    UI.OnRefresh(panel, function() sentence:SetText(lesson()) end)
    ns.MountLesson = sentence -- for the tests

    _, y = Choices.Header(panel, "Mount wheel", y, MARKS, GEAR)
    _, y = UI.Slider(panel, "Hold time", "How long to hold the speed key before the wheel opens.", y, 0.15, 0.6, 0.05,
        function() return cfg().hold end, function(v) cfg().hold = v end,
        function(v) return ("%.2f s"):format(v) end)
    _, y = UI.Dropdown(panel, "Wheel position", "Where the wheel opens.", y, { "CURSOR", "SCREEN" }, { "At the pointer", "Screen centre" },
        function() return cfg().wheel_at end, function(v) cfg().wheel_at = v end)
    _, y = UI.Slider(panel, "Wheel size", nil, y, 0.7, 1.4, 0.05,
        function() return cfg().wheel_scale end, function(v) cfg().wheel_scale = v end,
        function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end)
    if ns.Client.retail then
        _, y = UI.Check(panel, "Flying mounts in their own row", "A family with both kinds fans out into two rows: ground mounts inside, flying mounts outside.", y,
            function() return cfg().wheel_rows end, function(v) cfg().wheel_rows = v end)
        _, y = UI.Slider(panel, "Mounts per row", "The most a family shows in one row. Favourites come first, then the mounts you ride most.", y, 6, 24, 1,
            function() return cfg().wheel_most end, function(v) cfg().wheel_most = v end)
    end
    _, y = UI.Check(panel, "Show mount details", "The note beside the wheel also shows how often you ride a mount and where it's remembered.", y,
        function() return cfg().details end, function(v) cfg().details = v end)
    local hint = "Open the mount wheel. Needs the riding skill and a mount."
    row = UI.Row(panel, y, nil, "Try the wheel", hint)
    y = row.hcNextY
    local try = UI.CellAction(row, "Open", 90, hint)
    try:SetScript("OnClick", openWheel)
    local function paintTry() Choices.Enable(try, on() and ready()) end
    UI.OnRefresh(panel, paintTry)
    paintTry()
    ns.MountTry = try -- for the tests

    _, y = Choices.Header(panel, "Mount card", y, NOTES, BOOK)
    _, y = UI.Slider(panel, "Display time", "How long the card stays after you've mounted. Point at it to keep it open.", y, 3, 20, 1,
        function() return cfg().card_seconds end, function(v) cfg().card_seconds = v end,
        function(v) return v .. " s" end)
    hint = "Put the card back in its starting place. Drag it to move it."
    row = UI.Row(panel, y, nil, "Card position", hint)
    UI.CellAction(row, "Re-centre", 90, hint):SetScript("OnClick", ns.MountCard.ResetPosition)
    y = row.hcNextY

    _, y = Choices.Header(panel, "Blizzard's mount journal", y, MARKS, INFO)
    _, y = UI.Dropdown(panel, "Mount journal", "Add a Stable button to Blizzard's mount journal, or open the Stable in its place. An icon on the stage takes you back to Blizzard's.", y,
        { "BUTTON", "STABLE", "NONE" }, { "Add a Stable button", "Open the Stable instead", "Leave it alone" },
        function() return cfg().journal end,
        function(v) cfg().journal = v; ns.MountJournalLink.Refresh(); ns.MountStable.Relayout() end)
    return y
end

function ns.addMountSettings()
    HC.Settings:NewPage({ name = "Mounts", description = "Tap your speed key to ride, hold it for the mount wheel.",
        tabs = { { name = "Stable", build = ns.MountStable.Build }, { name = "Riding", build = function(panel, y) return Choices.Page(panel, y, riding) end },
            { name = "Choices", build = Choices.Build } } })

    -- Settings open on the first page, the Stable. Until this character can
    -- ride they open on Speed, then move to the Stable once riding is learned.
    local waiting
    HC.spec.canOpen = function()
        local settings = HC.Settings
        if ns.Mounts.CanRide() then
            if waiting then waiting, settings.selected = nil, "Mounts" end
        elseif not settings.selected then
            waiting, settings.selected = true, "Speed"
        end
        return true
    end
end
