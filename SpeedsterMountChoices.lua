local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M, Art = ns.Mounts, ns.MountArt

-- The Choices tab: which mount Speedster picks for a group, a zone and
-- everywhere else, each from a HammerCore dropdown. Also the notices and gold
-- section icons it has in common with the Riding tab.
local Choices = {}
ns.MountChoices = Choices

Choices.DEFAULTS = { "LEARNED", "FAVOURITE", "RANDOM", "WHEEL" }
Choices.DEFAULT_NAMES = { "Smart pick", "Random favourite", "Random mount", "Open the wheel" }
local TIMES = { [2] = "twice", [3] = "three times", [5] = "five times" }
local LOW = "|cffff6b5e"

function Choices.Default()
    for index, value in ipairs(Choices.DEFAULTS) do
        if M.cfg().new_place == value then return Choices.DEFAULT_NAMES[index] end
    end
end
function Choices.Times() return TIMES[M.cfg().learn_after] or (M.cfg().learn_after .. " times") end

-- A gold icon from one of the mount sheets, eight to a row.
function Choices.Icon(texture, sheet, cell)
    texture:SetTexture(Art.PATH .. sheet)
    texture:SetTexCoord(cell / 8, (cell + 1) / 8, 0, 1)
end

-- Faded when it can't be used, but its tooltip still explains it.
function Choices.Enable(button, enabled)
    button:SetEnabled(enabled)
    button:SetAlpha(enabled and 1 or 0.45)
    button:SetMotionScriptsWhileDisabled(true)
end

function Choices.Header(panel, text, y, sheet, cell)
    local title, bottom = UI.Header(panel, text, y, Art.PATH .. sheet)
    Choices.Icon(title.hcIcon, sheet, cell)
    return title, bottom
end

-- Notices ---------------------------------------------------------------

-- Lines above the page for as long as they're true. The page is built on a
-- frame of its own, so it moves down to make room for them.
local NOTICES = {
    { text = "Mounting is turned off. These settings will apply when you turn it back on.",
        when = function() return not M.cfg().enabled end },
    { text = "Practice mode active  \194\183  Nothing you pick is ridden or saved.", when = M.InPractice,
        link = "Exit practice", click = function() M.SetPractice(false); ns.refreshOptions() end },
}

function Choices.Page(panel, y, build)
    local page = CreateFrame("Frame", nil, panel)
    page:SetSize(UI.CONTENT_WIDTH + UI.PAD * 2, 1)
    page.hcRefresh, page.hcRefreshAll = panel.hcRefresh, panel.hcRefreshAll
    page.hcHeaderOwner, page.hcColumns = panel.hcHeaderOwner or panel, panel.hcColumns
    page.notices = {}
    local top, bottom = 0, -1
    local function settle()
        if panel.hcSetBottom then panel.hcSetBottom(bottom + top) end
    end
    page.hcSetBottom = function(value) bottom = UI.Flush(page, value); settle() end
    local function paint()
        top = 0
        for index, notice in ipairs(NOTICES) do
            local line = page.notices[index]
            local shown = notice.when() and true or false
            if shown and not line then
                line = CreateFrame("Frame", nil, panel, "BackdropTemplate")
                line:SetSize(UI.CONTENT_WIDTH, 34)
                T.Surface(line, "raised", "accent")
                line.text = UI.FontString(line)
                line.text:SetPoint("LEFT", 14, 0)
                line.text:SetText(notice.text)
                if notice.link then
                    line.link = UI.Link(line, notice.link, notice.click, "GameFontHighlight")
                    line.link:SetPoint("RIGHT", -14, 0)
                end
                page.notices[index] = line
            end
            if line then
                line:SetShown(shown)
                if shown then
                    line:SetPoint("TOPLEFT", UI.PAD, y + top)
                    top = top - 42
                end
            end
        end
        page:SetPoint("TOPLEFT", 0, top)
        settle()
    end
    bottom = UI.Flush(page, build(page, y))
    UI.OnRefresh(panel, paint)
    paint()
    return bottom + top
end

-- Portraits -------------------------------------------------------------

local function portrait(parent, size)
    local node = Art.Node(parent, size, parent:GetFrameLevel() + 2)
    node.glow:Hide()
    node.star:Hide()
    return node
end

local function paintPortrait(node, choice)
    local mount, mine
    if type(choice) == "number" then mount, mine = M.Known(choice) end
    local emblem = choice == M.RANDOM and Art.DICE or choice == M.FAVOURITE and Art.STAR or nil
    node:SetShown(mount ~= nil or emblem ~= nil)
    node.icon:SetShown(mount ~= nil)
    node.border:SetShown(mount ~= nil)
    node.emblem:SetShown(emblem ~= nil)
    if emblem then Art.Emblem(node.emblem, emblem) end
    if mount then
        node.icon:SetTexture(mount.icon)
        node.icon:SetDesaturated(not mine)
    end
end

-- What the dropdowns offer ----------------------------------------------

-- Everything a tap could ride, or would somewhere you can mount. A choice that
-- isn't among them any more stays listed, so its dropdown can still name it.
local function mountItems(unset, current, test)
    local items = {
        { value = "none", label = unset },
        { value = M.RANDOM, label = "Random mount" },
        { value = M.FAVOURITE, label = "Random favourite" },
    }
    local mounts = M.Usable(false, true)
    if #mounts == 0 then mounts = M.Collected() end
    if test then
        local fits = {}
        for _, mount in ipairs(mounts) do if test(mount) then fits[#fits + 1] = mount end end
        mounts = fits
    end
    local listed = type(current) ~= "number"
    for _, mount in ipairs(mounts) do
        items[#items + 1] = { value = mount.id, label = mount.name }
        listed = listed or mount.id == current
    end
    if not listed then items[#items + 1] = { value = current, label = M.Describe(current) } end
    return items
end

-- Zones without a mount yet. The one you're in has its own row further up.
local function zoneItems()
    local here, items = M.Zone(), {}
    for _, zone in ipairs(M.Zones()) do
        if zone.id ~= here and not M.data().rules["zone:" .. zone.id] then
            items[#items + 1] = { value = zone.id, label = zone.name }
        end
    end
    return items
end

-- Forgetting ------------------------------------------------------------

-- The last choice cleared, for as long as it can be put back.
local UNDO_SECONDS = 10
local forgotten
local adding -- a zone that's been added and is waiting for its mount

local function forget(key, name)
    local data = M.data()
    if not data.rules[key] then adding = nil; ns.refreshOptions(); return end
    local mine = { data = data, key = key, name = name, choice = data.rules[key], origin = data.origins[key] or false }
    forgotten = mine
    M.SetRule(key, nil)
    C_Timer.After(UNDO_SECONDS, function()
        if forgotten == mine then forgotten = nil; ns.refreshOptions() end
    end)
end

-- Gone once something else has been chosen there, or practice came or went.
local function undoable()
    if forgotten and (forgotten.data ~= M.data() or forgotten.data.rules[forgotten.key]) then forgotten = nil end
    return forgotten
end

local function undo()
    local last = undoable()
    forgotten = nil
    if last then M.SetRule(last.key, last.choice, last.origin) end
end

-- Rows ------------------------------------------------------------------

local NOTES = {
    missing = { "Unavailable", "This character doesn't have this mount, so Speedster moves on to the next choice." },
    benched = { "Benched", "You've benched this mount, so Speedster moves on to the next choice." },
    slower = { "Slower mount", "Fastest mounts only is on, so Speedster moves on to the next choice." },
}

-- A labelled mount dropdown, with a note and the mount's portrait before it and
-- a small cross after it. spec = { title, hint, key(), unset, name? }, where
-- title, hint and unset can be functions.
local PICK_W = 270
local function value(of) if type(of) == "function" then return of() end return of end

local function mountRow(panel, y, spec)
    local function chosen() local key = spec.key(); return key and M.data().rules[key] or nil end
    local over
    local row, nextY, pick = UI.SearchPicker(panel, spec.title, function() return over and over[2] or value(spec.hint) end, y, {
        width = PICK_W,
        items = function() return mountItems(value(spec.unset), chosen(), spec.test) end,
        get = function() return chosen() or "none" end,
        label = function(choice) return choice == "none" and value(spec.unset) or M.Describe(choice) end,
        set = function(choice)
            if spec.key() then M.SetRule(spec.key(), choice ~= "none" and choice or nil) end
        end,
    })
    row.pick = pick
    row.clear = UI.CloseButton(row, function() forget(spec.key(), spec.name or value(spec.title)) end, 22)
    row.clear:SetPoint("RIGHT", -10, 0)
    UI.AttachHint(row.clear, function() return (spec.key() or ""):find("^zone") and "Forget this zone" or "Clear this choice" end,
        function() return "Speedster will use your usual selection rules here again." end)
    pick:SetPoint("RIGHT", -40, 0)
    row.node = portrait(row, 28)
    row.node:SetPoint("RIGHT", pick, "LEFT", -8, 0)
    row.note = UI.FontString(row, "GameFontHighlightSmall", "muted")
    row.note:SetPoint("RIGHT", pick, "LEFT", -46, 0)
    row.Title:SetPoint("RIGHT", row.note, "LEFT", -12, 0)
    row.Paint = function()
        local key, choice = spec.key(), chosen()
        over = choice and NOTES[M.PassedOver(choice)]
        local origin = choice and M.data().origins[key]
        row.hcRefreshTitle()
        Choices.Enable(pick, key ~= nil)
        paintPortrait(row.node, choice)
        row.clear:SetShown(choice ~= nil or adding ~= nil and key == "zone:" .. adding)
        row.note:SetText(over and LOW .. over[1] .. "|r" or origin == "LEARNED" and "Learned" or origin == "MANUAL" and "Manual" or "")
    end
    return row, nextY
end

-- One step of the priority order.
local function priority(panel, y, spec)
    local row, nextY = mountRow(panel, y, spec)
    UI.OnRefresh(panel, row.Paint)
    row.Paint()
    return row, nextY
end

-- The page --------------------------------------------------------------

local function zoneName() return M.Zone() and M.ZoneName((M.Zone())) or "This zone" end

local function remembered()
    local here, zones = M.Zone() and "zone:" .. M.Zone(), {}
    for key in pairs(M.data().rules) do
        local id = tonumber(key:match("^zone:(%d+)$"))
        if id and key ~= here then zones[#zones + 1] = { key = key, name = M.ZoneName(id) } end
    end
    if adding and (M.data().rules["zone:" .. adding] or "zone:" .. adding == here) then adding = nil end
    table.sort(zones, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    -- First, right under the dropdown that added it.
    if adding then table.insert(zones, 1, { key = "zone:" .. adding, name = M.ZoneName(adding), new = true }) end
    return zones, here and M.data().rules[here] ~= nil
end

local function buildEmpty(panel, y)
    local empty = CreateFrame("Frame", nil, panel)
    empty:SetSize(UI.CONTENT_WIDTH, 246)
    empty:SetPoint("TOPLEFT", UI.PAD, y)
    local frame = CreateFrame("Frame", nil, empty, "BackdropTemplate")
    frame:SetSize(244, 122)
    frame:SetPoint("TOP", 0, -4)
    T.Surface(frame, "raised", "edge")
    local picture = frame:CreateTexture(nil, "ARTWORK")
    picture:SetPoint("TOPLEFT", 1, -1)
    picture:SetPoint("BOTTOMRIGHT", -1, 1)
    picture:SetTexture(Art.PATH .. "MountStage")
    picture:SetTexCoord(0.01, 0.41, 0.18, 0.58)
    local function line(font, role, top)
        local text = UI.FontString(empty, font, role)
        text:SetPoint("TOP", 0, top)
        return text
    end
    empty.title = T.Font(line("GameFontHighlight", "accent", -138), 15)
    empty.title:SetText("No remembered zones yet")
    empty.text = line("GameFontHighlightSmall", "text", -162)
    empty.more = line("GameFontHighlightSmall", "text", -178)
    empty.browse = UI.Button(empty, 130, 26)
    empty.browse:SetPoint("TOPRIGHT", empty, "TOP", 65, -204)
    empty.browse:SetText("Browse Stable")
    empty.browse:SetScript("OnClick", function() HC.Settings:Show("Mounts", "Stable") end)
    return empty
end

local function paintEmpty(empty)
    if M.cfg().learn_after == 0 then
        empty.text:SetText("Choose a mount for any zone, here or in the Stable.")
        empty.more:SetText("")
        return
    end
    empty.text:SetText(("%s the same mount %s in a row in a zone and Speedster will remember it."):format(
        M.cfg().new_place == "LEARNED" and "Ride" or "Choose", Choices.Times()))
    empty.more:SetText("You can also choose a mount yourself from the Stable.")
end

local function build(panel, y)
    local parts = {}
    y = UI.Columns(panel, 1, y)
    _, y = Choices.Header(panel, "Mount priority", y, "MountMarks", 0)
    _, y = UI.Text(panel, "Speedster uses the first available choice, from top to bottom.", y)
    if ns.Client.retail then
        parts.water, y = priority(panel, y, { title = "Under water", name = "Underwater mount", unset = "No preference",
            hint = "Used instead of your other choices while you're under water.", key = function() return "water" end,
            test = function(mount) return ns.Client.Able(mount.type).water end })
    end
    parts.group, y = priority(panel, y, { title = "In a group", name = "Group mount", unset = "No preference",
        hint = "Comes first while you're grouped.", key = function() return "group" end })
    parts.zone, y = priority(panel, y, { title = zoneName, unset = "No preference",
        hint = "The mount for the zone you're in now.", key = function() local zone = M.Zone(); return zone and "zone:" .. zone end })
    parts.all, y = priority(panel, y, { title = "Everywhere else", unset = "Use default", key = function() return "all" end,
        hint = function()
            return M.data().rules.all and "Used where nothing above applies."
                or ("Your default choice is %s. Change it on the Riding tab."):format(Choices.Default())
        end })
    parts.copy, y = UI.Text(panel, "A mounted target takes priority over these choices.", y)

    _, y = Choices.Header(panel, "Remembered zones", y, "MountMarks", 4)
    local undone = UI.Link(panel, "Undo", undo, "GameFontHighlight")
    undone:SetPoint("TOPRIGHT", panel, "TOPLEFT", UI.PAD + UI.CONTENT_WIDTH - UI.CELL_INSET, y + 27)
    local message = UI.FontString(panel, "GameFontHighlight")
    message:SetPoint("RIGHT", undone, "LEFT", -6, 0)
    parts.undo, parts.message = undone, message
    local add
    parts.add, y, add = UI.SearchPicker(panel, "Add a zone", "Choose a mount for a zone you aren't in.", y, {
        width = PICK_W, items = zoneItems, get = function() end,
        set = function(id) adding = id end,
    })
    parts.add.pick = add
    local function prompt() add:SetText("Choose a zone") end
    UI.OnRefresh(panel, prompt)
    prompt()

    local rows, empty = {}, buildEmpty(panel, y)
    local others = UI.Text(panel, "No other zones yet.", y)
    local reset = UI.Button(panel, 180, 26, "danger")
    reset:SetText("Reset riding history...")
    UI.AttachHint(reset, "Reset riding history", function()
        return M.HasHistory() and "Start again with a clean slate. Favourites, benched mounts and chances stay." or "There's nothing to reset yet."
    end)
    UI.RegisterRow(panel, reset, "Reset riding history")
    reset:SetScript("OnClick", function()
        HC.Dialog:Confirm({ title = "Reset riding history?", accept = "Reset history", cancel = "Cancel",
            text = "This removes all remembered mounts, group and default choices, ride counts and learning progress for this character."
                .. "\n\nYour favourites, benched mounts and random selection chances will be kept.",
            onAccept = function() forgotten = nil; M.ResetHistory() end })
    end)
    parts.rows, parts.empty, parts.others, parts.reset = rows, empty, others, reset

    local pitch = UI.CELL_H + 4
    local function render()
        local zones, current = remembered()
        parts.copy:SetShown(M.cfg().copy)
        for index, zone in ipairs(zones) do
            local row = rows[index]
            if not row then
                local spec = { hint = "The mount for this zone." }
                spec.title = function() return spec.zone.name end
                spec.key = function() return spec.zone and spec.zone.key end
                spec.unset = function() return spec.zone.new and "Choose a mount" or "No preference" end
                spec.zone = zone
                row = mountRow(panel, y - (index - 1) * pitch, spec)
                row.spec = spec
                rows[index] = row
            end
            row.spec.zone = zone
            row.Paint()
            row:Show()
        end
        for index = #zones + 1, #rows do rows[index]:Hide() end
        local bare = #zones == 0 and not current
        empty:SetShown(bare)
        others:SetShown(#zones == 0 and current)
        if bare then paintEmpty(empty) end
        local last = undoable()
        undone:SetShown(last ~= nil)
        message:SetShown(last ~= nil)
        if last then message:SetText(last.name .. " forgotten.") end

        local bottom = y - (bare and 246 or math.max(#zones * pitch, 24)) - 14
        reset:SetPoint("TOPLEFT", UI.PAD, bottom)
        Choices.Enable(reset, M.HasHistory())
        bottom = bottom - 40
        if panel.hcSetBottom then panel.hcSetBottom(bottom) end
        return bottom
    end
    UI.OnRefresh(panel, render)

    -- The zone row follows you around.
    local watch = CreateFrame("Frame", "SpeedsterMountChoices", panel)
    watch.parts = parts -- for the tests
    for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do watch:RegisterEvent(event) end
    watch:SetScript("OnEvent", function(self) if self:IsVisible() then panel.hcRefreshAll() end end)
    return render()
end

function Choices.Build(panel, y) return Choices.Page(panel, y, build) end
