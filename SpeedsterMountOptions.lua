local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The Stable and Riding skill windows, and the Mounts settings page.

local Choices, Art, Stable = ns.MountChoices, ns.MountArt, ns.MountStable
local NOTES, MARKS = "MountNotes", "MountMarks"
local LOCK, COIN, GIFT, SHOE, BOOK, TICK = 0, 1, 2, 3, 5, 6 -- cells in MountNotes
local STAR, PIN, GEAR, INFO = 0, 4, 6, 7 -- cells in MountMarks

local function cfg() return M.cfg() end
local function on() return cfg().enabled end

-- Riding learned and a mount to ride, so there's a wheel to open.
local function ready() return M.CanRide() and #M.Collected() > 0 end

local function openWheel() ns.MountWheel.Open(false) end

-- Show the class quest first, with the usual trainer and savings a click away.
local function saving(panel, y)
    local card = UI.Card(panel, y, 126)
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
    local function fact(sheet, cell)
        local text = UI.FontString(card)
        local icon = card:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        Choices.Icon(icon, sheet, cell)
        text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        text.icon = icon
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
    for _, event in ipairs({ "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "UPDATE_FACTION" }) do pcall(card.RegisterEvent, card, event) end
    card:SetScript("OnEvent", function(self) if self:IsVisible() then paint() end end)
    card.paint = paint
    return card
end

-- Each theme keeps its own frames. Both windows can open before settings,
-- including on the first use of the mount journal after login.
local function window(owner, name, title, height)
    local frame = CreateFrame("Frame", HC.FrameName(name), UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(UI.CONTENT_WIDTH + 2 * UI.PAD + 20, height)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    T.Surface(frame, "outer", "edge")
    HC.CloseOnEscape(frame)
    local header = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    header:SetPoint("TOPLEFT", 12, -12)
    header:SetPoint("TOPRIGHT", -12, -12)
    header:SetHeight(44)
    T.Header(header)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() if not owner.embedded then frame:StartMoving() end end)
    header:SetScript("OnDragStop", function()
        if owner.embedded then return end
        frame:StopMovingOrSizing()
        local anchor, _, relative, x, y = frame:GetPoint()
        owner.point = { anchor, relative, x, y }
    end)
    local label = T.Font(UI.FontString(header, "GameFontHighlight"), 19)
    label:SetPoint("LEFT", 14, 0)
    label:SetText(title)
    local close = UI.CloseButton(header, function() frame:Hide() end, 26)
    close:SetPoint("RIGHT", -8, 0)
    frame.header = header
    return frame
end

local function show(owner)
    local frame = owner.window
    frame:ClearAllPoints()
    if owner.embedded then
        -- Leave the native title, close button and collection tabs accessible.
        local width, height = MountJournal:GetSize()
        frame:SetScale(math.min((width - 24) / frame:GetWidth(), (height - 54) / frame:GetHeight()))
        frame:SetPoint("CENTER", MountJournal, "CENTER", 0, -12)
    else
        local point = owner.point or { "CENTER", "CENTER", 0, 0 }
        frame:SetScale(tonumber(HC.State().settingsScale) or 1)
        frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    end
    frame:Show()
    frame:Raise()
end

local function register(owner)
    function owner.IsShown() return owner.window and owner.window:IsShown() or false end
    function owner.Close() if owner.window then owner.window:Hide() end end
    HC.Skin.Own({ owner = owner, fields = { "window" }, shown = owner.IsShown,
        hide = owner.Close, show = function() owner.Open(owner.tab, owner.embedded) end })
end

-- The gallery has a fixed stage above its scrolling cards. Choices uses the
-- same scroll area without a stage, and grows as zones are added.
local function page(frame, build)
    local host = CreateFrame("Frame", nil, frame)
    host:SetPoint("TOPLEFT", 10, -66)
    host:SetPoint("BOTTOMRIGHT", -10, 14)
    local scroll = CreateFrame("ScrollFrame", nil, host)
    scroll:SetPoint("BOTTOMRIGHT", -16, 0)
    local bar = CreateFrame("Slider", nil, host)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(8)
    bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 12, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    local thumb = T.Fill(bar:CreateTexture(nil, "ARTWORK"), "accent")
    thumb:SetSize(6, 30)
    bar:SetThumbTexture(thumb)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(UI.CONTENT_WIDTH + 2 * UI.PAD, 1)
    scroll:SetScrollChild(content)
    local syncing
    local function update()
        local range = scroll:GetVerticalScrollRange() or 0
        bar:SetShown(range > 1)
        syncing = true
        bar:SetMinMaxValues(0, math.max(1, range))
        bar:SetValue(math.min(range, scroll:GetVerticalScroll() or 0))
        syncing = false
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 48)))
    end)
    scroll:SetScript("OnVerticalScroll", update)
    scroll:SetScript("OnScrollRangeChanged", update)
    bar:SetScript("OnValueChanged", function(_, value)
        if not syncing then scroll:SetVerticalScroll(value) end
    end)
    content.hcRefresh, content.hcColumns = {}, 2
    content.hcRefreshAll = function()
        if content.hcRefreshing then return end
        content.hcRefreshing = true
        for _, refresh in ipairs(content.hcRefresh) do refresh() end
        content.hcRefreshing = false
    end
    content.hcSetBottom = function(bottom)
        content:SetHeight(math.max(1, -UI.Flush(content, bottom) + 16))
        update()
    end
    local function pin(height)
        local pinned = CreateFrame("Frame", nil, host)
        pinned:SetPoint("TOPLEFT")
        pinned:SetWidth(UI.CONTENT_WIDTH + 2 * UI.PAD)
        pinned.hcSetHeight = function(tall)
            pinned:SetHeight(tall)
            scroll:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -tall)
            update()
        end
        pinned.hcSetHeight(height)
        return pinned
    end
    content.hcCreatePinned = pin
    scroll:SetPoint("TOPLEFT")
    content.hcSetBottom(build(content, -4))
    host.content = content
    return host
end

local Skill = {}
ns.RidingSkill = Skill
function Skill.Open()
    if ns.Client.retail or InCombatLockdown() then return end
    HC.Skin.CatchUp(Skill)
    if not Skill.window then
        local frame = window(Skill, "RidingSkill", "Riding skill", 210)
        frame.card = saving(frame, -68)
        Skill.window = frame
    end
    show(Skill)
    ns.MountSaving = Skill.window.card
    Skill.window.card.paint()
end
register(Skill)

local function buildStable()
    local frame = window(Stable, "Stable", "Mount stable", 636)
    local header = frame.header
    frame.choices = UI.Button(header, 100, 26)
    frame.choices:SetPoint("LEFT", 176, 0)
    frame.choices:SetScript("OnClick", function()
        Stable.Open(Stable.tab == "Choices" and "Stable" or "Choices", Stable.embedded)
    end)
    local settings = UI.Link(header, "Settings", function() HC.Settings:Show("Mounts") end, "GameFontHighlight")
    settings:SetPoint("RIGHT", -52, 0)
    if not ns.Client.retail then
        local skill = UI.Link(header, "Riding skill", Skill.Open, "GameFontHighlight")
        skill:SetPoint("RIGHT", settings, "LEFT", -24, 0)
        skill.refresh = function()
            skill:SetText(ns.MountLore.Riding() and "Riding skill" or "Journeyman Riding learned")
        end
        skill:RegisterEvent("SKILL_LINES_CHANGED")
        skill:SetScript("OnEvent", function() if skill:IsVisible() then skill.refresh() end end)
        frame.skill = skill
    end
    frame.gallery = page(frame, Stable.Build)
    frame.gallery:Hide()
    frame:SetScript("OnHide", function()
        frame.gallery:Hide()
        if frame.rules then frame.rules:Hide() end
    end)
    frame:SetScript("OnShow", function()
        if Stable.tab == "Choices" then frame.rules:Show() else frame.gallery:Show() end
    end)
    return frame
end

function Stable.Refresh()
    if not Stable.IsShown() then return end
    local frame = Stable.window
    local page = Stable.tab == "Choices" and frame.rules or frame.gallery
    page.content.hcRefreshAll()
end

function Stable.Open(tab, embedded)
    if InCombatLockdown() then return false end
    if embedded and (MountJournal:GetWidth() <= 24 or MountJournal:GetHeight() <= 54) then return false end
    HC.Skin.CatchUp(Stable)
    if not Stable.window then Stable.window = buildStable() end
    local frame = Stable.window
    Stable.embedded = embedded == true
    Stable.tab = tab == "Choices" and tab or "Stable"
    local choices = Stable.tab == "Choices"
    if choices and not frame.rules then frame.rules = page(frame, Choices.Build) end
    if frame.rules then frame.rules:SetShown(choices) end
    frame.gallery:SetShown(not choices)
    frame.choices:SetText(choices and "Stable" or "Choices")
    if frame.skill then frame.skill.refresh() end
    show(Stable)
    if not choices then frame.gallery.content.hcRestore() end
    Stable.Refresh()
    return true
end
register(Stable)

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
    local stable = UI.Link(panel, "Open Stable", function() Stable.Open() end, "GameFontHighlight")
    stable:SetPoint("TOPLEFT", UI.PAD, y - 6)
    if not ns.Client.retail then
        local skill = UI.Link(panel, "Riding skill", ns.RidingSkill.Open, "GameFontHighlight")
        skill:SetPoint("LEFT", stable, "RIGHT", 24, 0)
    end
    y = y - 30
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
        check("Aquatic mounts under water", "Automatic picks and the wheel offer aquatic mounts under water. Choose a mount under Choices in the Stable.", "water")
        y = repairs(panel, y)
    else _, y = UI.Check(panel, "Fastest mounts only", "Once you can ride faster mounts, automatic picks and the wheel leave the slower ones out.", y,
        function() return cfg().fastest end, function(v) cfg().fastest = v end) end

    _, y = Choices.Header(panel, "Mount selection", y, MARKS, STAR)
    _, y = UI.Dropdown(panel, "Default choice", "What a tap does where you have no mount set under Choices in the Stable. Smart pick goes by where, when and with whom you've ridden each mount.", y,
        Choices.DEFAULTS, Choices.DEFAULT_NAMES, function() return cfg().new_place end, function(v) cfg().new_place = v; ns.refreshOptions() end)
    _, y = UI.Dropdown(panel, "Remember after", "Ride the same mount this many times in a row in one zone and it becomes that zone's mount.", y,
        { 0, 2, 3, 5 }, { "Never", "2 rides", "3 rides", "5 rides" },
        function() return cfg().learn_after end, function(v) cfg().learn_after = v; ns.refreshOptions() end)
    _, y = UI.Check(panel, "Learn from other buttons", "Also learn when you mount from your action bars or the mount journal.", y,
        function() return cfg().learn_own end, function(v) cfg().learn_own = v end)
    _, y = UI.Check(panel, "Show mount card", "Ask whether to keep a mount for this zone when Speedster picks one. The card also shows when you copy a mount or ride a repair mount.", y,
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
    _, y = UI.Dropdown(panel, "Mount journal", "Open the Stable in place of Blizzard's mount journal, add a button to it, or leave it alone. The Stable has a shortcut back to Blizzard's journal.", y,
        { "STABLE", "BUTTON", "NONE" }, { "Open the Stable instead", "Add a Stable button", "Leave it alone" },
        function() return cfg().journal end,
        function(v) cfg().journal = v; ns.MountJournalLink.Refresh(); ns.MountStable.Relayout() end)
    return y
end

function ns.addMountSettings()
    -- Match the width of Speedster's settings pages even when the journal opens first.
    UI.CONTENT_WIDTH = 716
    HC.Settings:NewPage({ name = "Mounts", description = "Tap your speed key to ride, hold it for the mount wheel." },
        function(panel, y) return Choices.Page(panel, y, riding) end)
end
