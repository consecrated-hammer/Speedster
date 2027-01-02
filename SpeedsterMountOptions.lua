local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The Stable window and the Mounts settings page.

local Choices, Art, Stable = ns.MountChoices, ns.MountArt, ns.MountStable
local NOTES, MARKS = "MountNotes", "MountMarks"
local COIN, SHOE, BOOK = 1, 3, 5 -- cells in MountNotes
local STAR, PIN, GEAR, INFO = 0, 4, 6, 7 -- cells in MountMarks

local function cfg() return M.cfg() end
local function on() return cfg().enabled end

-- Riding learned and a mount to ride, so there's a wheel to open.
local function ready() return M.CanRide() and #M.Collected() > 0 end

local function openWheel() ns.MountWheel.Open(false) end

-- The Stable opens with room for three cards across. Dragging the corner makes
-- room for more mounts; nothing in the window changes size.
local WIDTH, HEIGHT = 716 + 2 * UI.PAD + 20, 636
local function extra() return ns.MountRiding and ns.MountRiding.Height() or 0 end
local function resized(_, width) Stable.Resize(math.max(WIDTH, width) - 2 * UI.PAD - 20) end

local function stop(frame)
    frame:StopMovingOrSizing()
    local anchor, _, relative, x, y = frame:GetPoint()
    cfg().stable_point = { anchor, relative, x, y }
end

local function addGrip(frame)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(20, 20)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    local art = grip:CreateTexture(nil, "ARTWORK")
    art:SetAllPoints()
    art:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    UI.AttachHint(grip, "Resize Stable", "Drag for more room. Default size puts it back.")
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.dragging = { frame:GetSize() }
        frame:StartSizing("BOTTOMRIGHT")
    end)
    local function finish(self)
        if not self.dragging then return end
        local width, height = unpack(self.dragging)
        self.dragging = false
        stop(frame)
        if width ~= frame:GetWidth() or height ~= frame:GetHeight() then cfg().stable_size = { frame:GetSize() } end
        frame.reset:SetShown(type(cfg().stable_size) == "table")
    end
    grip:SetScript("OnMouseUp", finish)
    grip:SetScript("OnHide", finish)
    frame.resize = grip
end

local TOP = 66 -- where the page starts
local function window()
    local frame = CreateFrame("Frame", HC.FrameName("Stable"), UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:EnableMouse(true)
    T.Surface(frame, "outer", "edge")
    HC.CloseOnEscape(frame)
    local canvas = CreateFrame("Frame", nil, frame)
    frame.canvas = canvas
    canvas:SetAllPoints()
    frame:HookScript("OnSizeChanged", resized)
    addGrip(frame)
    -- Everything above the page drags the window, out to the very edge.
    local handle = CreateFrame("Frame", nil, canvas)
    handle:SetPoint("TOPLEFT")
    handle:SetPoint("TOPRIGHT")
    handle:SetHeight(TOP)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function() frame:StartMoving() end)
    handle:SetScript("OnDragStop", function() stop(frame) end)
    frame.handle = handle
    local header = CreateFrame("Frame", nil, handle, "BackdropTemplate")
    header:SetPoint("TOPLEFT", 12, -12)
    header:SetPoint("TOPRIGHT", -12, -12)
    header:SetHeight(44)
    T.Header(header)
    local label = T.Font(UI.FontString(header, "GameFontHighlight"), 19)
    label:SetPoint("LEFT", 14, 0)
    label:SetText("Mount stable")
    local close = UI.CloseButton(header, function() frame:Hide() end, 26)
    close:SetPoint("RIGHT", -8, 0)
    frame.header = header
    return frame
end

local function show(frame)
    frame:ClearAllPoints()
    local width, height = WIDTH, HEIGHT + extra()
    local scale = tonumber(HC.State().settingsScale) or 1
    local maxWidth = math.max(WIDTH, UIParent:GetWidth() / scale)
    local least = 520 + extra()
    local maxHeight = math.max(least, UIParent:GetHeight() / scale)
    frame:SetResizeBounds(WIDTH, least, maxWidth, maxHeight)
    local size, point = cfg().stable_size, cfg().stable_point
    if type(size) == "table" then
        width, height = tonumber(size[1]) or width, tonumber(size[2]) or height
    end
    width = math.max(WIDTH, math.min(maxWidth, width))
    height = math.max(least, math.min(maxHeight, height))
    if type(point) ~= "table" or not point[1] then point = { "CENTER", "CENTER", 0, 0 } end
    frame:SetScale(scale)
    frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    frame:SetSize(width, height)
    resized(frame, width)
    frame.reset:SetShown(type(size) == "table")
    frame:Show()
    frame:Raise()
end

function Stable.IsShown() return Stable.window and Stable.window:IsShown() or false end
function Stable.Close() if Stable.window then Stable.window:Hide() end end
HC.Skin.Own({ owner = Stable, fields = { "window" }, shown = Stable.IsShown,
    hide = Stable.Close, show = function() Stable.Open(Stable.tab) end })

-- The gallery has a fixed stage above its scrolling cards, and uses all the
-- width there is. Choices is a column of settings, centred in a wide window.
local function page(frame, build, column)
    local host = CreateFrame("Frame", nil, frame)
    if column then
        host:SetPoint("TOP", 0, -TOP)
        host:SetPoint("BOTTOM", 0, 14)
        host:SetWidth(WIDTH - 20)
    else
        host:SetPoint("TOPLEFT", 10, -TOP)
        host:SetPoint("BOTTOMRIGHT", -10, 14)
    end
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
    scroll:SetScript("OnScrollRangeChanged", function(self)
        -- A bigger window has less to scroll.
        local range = self:GetVerticalScrollRange() or 0
        if (self:GetVerticalScroll() or 0) > range then self:SetVerticalScroll(range) end
        update()
    end)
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

local function selectTab(name)
    Stable.Open(name)
end

local function buildStable()
    local frame = window()
    local header = frame.header
    frame.tabs = {}
    local function tab(name, x, width)
        local button = UI.Button(header, width, 26)
        button:SetPoint("LEFT", x, 0)
        button:SetText(name)
        button:SetScript("OnClick", function() selectTab(name) end)
        frame.tabs[name] = button
        return button
    end
    frame.stable = tab("Stable", 166, 90)
    frame.choices = tab("Choices", 264, 90)
    local settings = UI.Link(header, "Settings", function() HC.Settings:Show("Mounts") end, "GameFontHighlight")
    settings:SetPoint("RIGHT", -52, 0)
    frame.reset = UI.Link(header, "Default size", function()
        cfg().stable_size = nil
        show(frame)
    end, "GameFontHighlight")
    frame.reset:SetPoint("RIGHT", settings, "LEFT", -20, 0)
    frame.gallery = page(frame.canvas, Stable.Build)
    frame.gallery:Hide()
    frame:SetScript("OnHide", function()
        frame.gallery:Hide()
        if frame.rules then frame.rules:Hide() end
    end)
    frame:SetScript("OnShow", function()
        if Stable.tab == "Choices" then frame.rules:Show()
        else frame.gallery:Show() end
    end)
    return frame
end

function Stable.Refresh()
    if not Stable.IsShown() then return end
    local frame = Stable.window
    local view = Stable.tab == "Choices" and frame.rules or frame.gallery
    view.content.hcRefreshAll()
end

function Stable.Open(tab)
    if InCombatLockdown() then return false end
    HC.Skin.CatchUp(Stable)
    if not Stable.window then Stable.window = buildStable() end
    local frame = Stable.window
    Stable.tab = frame.tabs[tab] and tab or "Stable"
    local choices = Stable.tab == "Choices"
    if choices and not frame.rules then frame.rules = page(frame.canvas, Choices.Build, true) end
    if frame.rules then frame.rules:SetShown(choices) end
    frame.gallery:SetShown(Stable.tab == "Stable")
    for name, button in pairs(frame.tabs) do
        button:SetEnabled(name ~= Stable.tab)
        T.Text(button.Text, name == Stable.tab and "accent" or "text")
    end
    show(frame)
    if Stable.tab == "Stable" then frame.gallery.content.hcRestore() end
    Stable.Refresh()
    return true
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
    local stable = UI.Link(panel, "Open Stable", function() Stable.Open() end, "GameFontHighlight")
    stable:SetPoint("TOPLEFT", UI.PAD, y - 6)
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

    _, y = Choices.Header(panel, "Stable", y, NOTES, COIN)
    _, y = UI.Check(panel, "Open from the minimap button", "Left-click opens your Stable once you can ride. Right-click still has settings.", y,
        function() return cfg().stable_minimap end, function(v) cfg().stable_minimap = v end)
    if ns.MountRiding then
        _, y = UI.Check(panel, "Show next riding skill", "A strip at the top of the Stable with what it costs, how close you are and who teaches it. It goes once you've learned both.", y,
            function() return cfg().stable_riding end, function(v) cfg().stable_riding = v; Stable.Relayout() end)
    end
    _, y = Choices.Header(panel, "Blizzard's mount journal", y, MARKS, INFO)
    _, y = UI.Dropdown(panel, "Mount journal", "Open the Stable from the Mounts tab or its keybind. Shift-P still opens Collections. You can also add a Stable button to Blizzard's journal or leave it alone.", y,
        { "STABLE", "BUTTON", "NONE" }, { "Open the Stable instead", "Add a Stable button", "Leave it alone" },
        function() return cfg().journal end,
        function(v) cfg().journal = v; ns.MountJournalLink.Refresh(); ns.MountStable.Relayout() end)
    return y
end

function ns.addMountSettings()
    -- Match the width of Speedster's settings pages even when the journal opens first.
    UI.CONTENT_WIDTH = WIDTH - 2 * UI.PAD - 20
    HC.Settings:NewPage({ name = "Mounts", description = "Tap your speed key to ride, hold it for the mount wheel." },
        function(panel, y) return Choices.Page(panel, y, riding) end)
end
