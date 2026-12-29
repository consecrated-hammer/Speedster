local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M, Art = ns.Mounts, ns.MountArt

-- The Choices tab: which mount Speedster picks for a group, a zone and
-- everywhere else, and the picker those rows share. Also the notices and gold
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
    { text = "Practice mode active  \194\183  Nothing you pick is ridden or saved.", when = function() return M.InPractice() and not M.Previewing() end,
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
    node.star:SetSize(size * 0.45, size * 0.45)
    return node
end

local function paintPortrait(node, choice, star)
    local mount, mine
    if type(choice) == "number" then mount, mine = M.Known(choice) end
    local emblem = choice == M.RANDOM and Art.DICE or choice == M.FAVOURITE and Art.STAR or nil
    node:SetShown(mount ~= nil or emblem ~= nil)
    node.icon:SetShown(mount ~= nil)
    node.border:SetShown(mount ~= nil)
    node.emblem:SetShown(emblem ~= nil)
    node.star:SetShown(star and mine and M.IsFavourite(mount) or false)
    if emblem then Art.Emblem(node.emblem, emblem) end
    if mount then
        node.icon:SetTexture(mount.icon)
        node.icon:SetDesaturated(not mine)
    end
end

-- The picker ------------------------------------------------------------

local PICK_W, PICK_ROWS, PICK_H, EDGE = 330, 9, 34, 16
local picker

local function listPicker()
    local text = strtrim(picker.search:GetText() or ""):lower()
    local found = {}
    for _, item in ipairs(picker.items) do
        if text == "" or item.label:lower():find(text, 1, true) then found[#found + 1] = item end
    end
    local most = math.max(0, #found - PICK_ROWS)
    picker.at = math.max(0, math.min(most, picker.at))
    for index, row in ipairs(picker.rows) do
        local item = found[picker.at + index]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            local pictured = item.value ~= "none" and not picker.plain
            row.label:SetText(item.label)
            row.label:SetPoint("LEFT", pictured and 40 or 10, 0)
            row.chosen:SetShown(item.value == picker.value)
            T.Text(row.label, item.value == picker.value and "accent" or "text")
            if pictured then paintPortrait(row.node, item.value, true) else row.node:Hide() end
        end
    end
    picker.nothing:SetShown(#found == 0)
    picker.bar:SetShown(most > 0)
    picker.syncing = true
    picker.bar:SetMinMaxValues(0, math.max(1, most))
    picker.bar:SetValue(picker.at)
    picker.syncing = false
end

local function buildPicker()
    local dismiss = CreateFrame("Button", nil, HC.Settings.window)
    dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
    dismiss:SetFrameLevel(100)
    dismiss:SetAllPoints(UIParent)
    dismiss:Hide()
    picker = CreateFrame("Frame", "SpeedsterMountPicker", HC.Settings.window)
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:SetFrameLevel(110)
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)
    picker:SetSize(PICK_W, EDGE * 2 + 26 + 36 + PICK_ROWS * PICK_H)
    picker:Hide()
    Art.Plaque(picker)
    dismiss:SetScript("OnClick", function() picker:Hide() end)
    picker:SetScript("OnShow", function() dismiss:Show() end)
    picker:SetScript("OnHide", function(self) self:Hide(); dismiss:Hide(); self.search:ClearFocus(); self.owner = nil end)

    picker.title = UI.FontString(picker, "GameFontNormal", "accent")
    picker.title:SetPoint("TOPLEFT", EDGE, -EDGE)
    picker.title:SetWidth(PICK_W - EDGE * 2)
    picker.title:SetJustifyH("LEFT")
    picker.title:SetWordWrap(false)

    local search = CreateFrame("EditBox", nil, picker, "BackdropTemplate")
    search:SetSize(PICK_W - EDGE * 2, 28)
    search:SetPoint("TOPLEFT", EDGE, -EDGE - 24)
    search:SetAutoFocus(false)
    search:SetFontObject(ChatFontNormal)
    search:SetTextInsets(10, 8, 0, 0)
    T.Surface(search, "field", "edge")
    search.prompt = UI.FontString(search, "GameFontHighlightSmall", "muted")
    search.prompt:SetPoint("LEFT", 10, 0)
    search:SetScript("OnTextChanged", function(self, typed)
        self.prompt:SetShown((self:GetText() or "") == "")
        if typed and picker:IsShown() then picker.at = 0; listPicker() end
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEscapePressed", function() picker:Hide() end)
    picker.search = search

    picker.rows = {}
    for index = 1, PICK_ROWS do
        local row = CreateFrame("Button", nil, picker)
        row:SetSize(PICK_W - EDGE * 2 - 10, PICK_H)
        row:SetPoint("TOPLEFT", EDGE, -EDGE - 60 - (index - 1) * PICK_H)
        row:SetFrameLevel(picker:GetFrameLevel() + 2)
        row.chosen = T.Fill(row:CreateTexture(nil, "BACKGROUND"), "menuActive")
        row.chosen:SetAllPoints()
        row.light = T.Fill(row:CreateTexture(nil, "BORDER"), "hover")
        row.light:SetAllPoints()
        row.light:Hide()
        row.node = portrait(row, 28)
        row.node:SetPoint("LEFT", 4, 0)
        row.label = UI.FontString(row)
        row.label:SetPoint("LEFT", 40, 0)
        row.label:SetPoint("RIGHT", -8, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetScript("OnEnter", function(self) self.light:Show() end)
        row:SetScript("OnLeave", function(self) self.light:Hide() end)
        row:SetScript("OnClick", function(self)
            local pick, value = picker.pick, self.item.value
            picker:Hide()
            pick(value)
        end)
        picker.rows[index] = row
    end
    picker:EnableMouseWheel(true)
    picker:SetScript("OnMouseWheel", function(self, delta) self.at = self.at - delta * 3; listPicker() end)

    local bar = CreateFrame("Slider", nil, picker)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(4)
    bar:SetPoint("TOPRIGHT", -EDGE, -EDGE - 60)
    bar:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    T.Fill(bar:CreateTexture(nil, "BACKGROUND"), "edge"):SetAllPoints()
    local thumb = T.Fill(bar:CreateTexture(nil, "ARTWORK"), "accent")
    thumb:SetSize(4, 36)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, value)
        if picker.syncing then return end
        picker.at = math.floor(value + 0.5)
        listPicker()
    end)
    picker.bar = bar

    picker.nothing = UI.FontString(picker, "GameFontHighlightSmall", "muted")
    picker.nothing:SetPoint("TOPLEFT", EDGE + 4, -EDGE - 70)
end

-- spec = { title, prompt, nothing, items, value, pick(value), plain? }; plain
-- lists have no portraits. The same button closes what it opened.
local function openPicker(owner, spec)
    if not picker then buildPicker() end
    if picker:IsShown() and picker.owner == owner then picker:Hide(); return end
    picker.owner, picker.at = owner, 0
    picker.items, picker.value, picker.pick, picker.plain = spec.items, spec.value, spec.pick, spec.plain
    picker.title:SetText(spec.title)
    picker.search.prompt:SetText(spec.prompt)
    picker.nothing:SetText(spec.nothing)
    picker.search:SetText("")
    picker:ClearAllPoints()
    picker:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
    -- Open where the current choice can be seen.
    for index, item in ipairs(spec.items) do
        if item.value == spec.value then picker.at = index - math.ceil(PICK_ROWS / 2) end
    end
    picker:Show()
    picker.search:SetFocus() -- so you can just type, and Escape closes only this
    listPicker()
end

-- Everything a tap could ride, or would somewhere you can mount.
local function mountItems(unset)
    local items = {
        { value = "none", label = unset },
        { value = M.RANDOM, label = "Random mount" },
        { value = M.FAVOURITE, label = "Random favourite" },
    }
    local mounts = M.Usable(false, true)
    if #mounts == 0 then mounts = M.Collected() end
    for _, mount in ipairs(mounts) do items[#items + 1] = { value = mount.id, label = mount.name } end
    return items
end

local function pickMount(owner, key, title, unset)
    openPicker(owner, { title = title, prompt = "Find a mount", nothing = "No mount by that name.",
        items = mountItems(unset), value = M.data().rules[key] or "none",
        pick = function(value) M.SetRule(key, value ~= "none" and value or nil) end })
end

-- Two steps in one place: the zone, then its mount.
local function addZone(owner)
    local items = {}
    for _, zone in ipairs(M.Zones()) do
        if not M.data().rules["zone:" .. zone.id] then items[#items + 1] = { value = zone.id, label = zone.name } end
    end
    openPicker(owner, { title = "Add a zone", prompt = "Find a zone", nothing = "No zone by that name.", items = items, plain = true,
        pick = function(id)
            pickMount(owner, "zone:" .. id, "Your mount in " .. M.ZoneName(id), "No preference")
        end })
end

-- Forgetting ------------------------------------------------------------

-- The last choice cleared, for as long as it can be put back.
local UNDO_SECONDS = 10
local forgotten

local function forget(key, name)
    local data = M.data()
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

-- A note, the mount's portrait, its picker and a small cross, from the right
-- edge of a row.
local function addControls(row)
    row.clear = UI.CloseButton(row, function() forget(row.key, row.name) end, 22)
    row.clear:SetPoint("RIGHT", -10, 0)
    UI.AttachHint(row.clear, function() return row.key and row.key:find("^zone") and "Forget this zone" or "Clear this choice" end,
        function() return "Speedster will use your usual selection rules here again." end)
    row.pick = UI.SelectButton(row, 270, 28)
    row.pick:SetPoint("RIGHT", row.clear, "LEFT", -8, 0)
    row.pick:SetScript("OnClick", function(self) pickMount(self, row.key, row.pickTitle, row.unset) end)
    UI.AttachHint(row.pick, function() return row.pick:GetText() end, function() return row.pickHint end)
    row.node = portrait(row, 30)
    row.node:SetPoint("RIGHT", row.pick, "LEFT", -8, 0)
    row.note = UI.FontString(row, "GameFontHighlightSmall", "muted")
    row.note:SetPoint("RIGHT", row.pick, "LEFT", -48, 0)
end

local function paintControls(row, key, hint)
    local data = M.data()
    local choice = key and data.rules[key]
    row.key = key
    row.pick:SetText(choice and M.Describe(choice) or row.unset)
    Choices.Enable(row.pick, key ~= nil)
    paintPortrait(row.node, choice)
    row.clear:SetShown(choice ~= nil and choice ~= false)
    local over = choice and NOTES[M.PassedOver(choice)]
    local origin = choice and data.origins[key]
    row.note:SetText(over and LOW .. over[1] .. "|r" or origin == "LEARNED" and "Learned" or origin == "MANUAL" and "Manual" or "")
    row.pickHint = over and over[2] or hint
end

-- One step of the priority order.
local function priority(panel, y, spec)
    local row = UI.Row(panel, y, 44)
    row.hcHintTitle = spec.title
    UI.AttachHint(row, spec.title, spec.hint)
    row.Title = UI.FontString(row)
    row.Title:SetPoint("LEFT", UI.CELL_INSET, 0)
    UI.RegisterRow(panel, row, spec.label)
    row.unset, row.name = spec.unset or "No preference", spec.name
    addControls(row)
    local function paint()
        local title = spec.title()
        row.Title:SetText(title)
        row.name, row.pickTitle = spec.name or title, spec.pickTitle()
        paintControls(row, spec.key(), spec.empty and spec.empty() or spec.hint)
    end
    UI.OnRefresh(panel, paint)
    paint()
    return row, row.hcNextY
end

-- The page --------------------------------------------------------------

local function zoneName() return M.Zone() and M.ZoneName((M.Zone())) or "This zone" end

local function remembered()
    local here, zones = M.ScopeKey("zone"), {}
    for key in pairs(M.data().rules) do
        local id = tonumber(key:match("^zone:(%d+)$"))
        if id and key ~= here then zones[#zones + 1] = { key = key, name = M.ZoneName(id) } end
    end
    table.sort(zones, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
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
    empty.browse:SetPoint("TOPRIGHT", empty, "TOP", -6, -204)
    empty.browse:SetText("Browse Stable")
    empty.browse:SetScript("OnClick", function() HC.Settings:Show("Mounts", "Stable") end)
    empty.add = UI.Button(empty, 130, 26, "primary")
    empty.add:SetPoint("TOPLEFT", empty, "TOP", 6, -204)
    empty.add:SetText("Add zone")
    empty.add:SetScript("OnClick", addZone)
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
    parts.group, y = priority(panel, y, { label = "In a group", name = "Group mount",
        title = function() return "In a group" end, pickTitle = function() return "Your mount in a group" end,
        hint = "Comes first while you're grouped.", key = function() return "group" end })
    parts.zone, y = priority(panel, y, { label = "In this zone", title = zoneName,
        pickTitle = function() return "Your mount in " .. zoneName() end,
        hint = "The mount for the zone you're in now.", key = function() return M.ScopeKey("zone") end })
    local function default()
        return M.data().rules.all and "Used where nothing above applies."
            or ("Your default choice is %s. Change it on the Riding tab."):format(Choices.Default())
    end
    parts.all, y = priority(panel, y, { label = "Everywhere else", title = function() return "Everywhere else" end,
        pickTitle = function() return "Your mount everywhere else" end, unset = "Use default",
        hint = "Used where nothing above applies.", empty = default, key = function() return "all" end })
    parts.copy, y = UI.Text(panel, "A mounted target takes priority over these choices.", y)

    _, y = Choices.Header(panel, "Remembered zones", y, "MountMarks", 4)
    local add = UI.Button(panel, 100, 24)
    add:SetPoint("TOPRIGHT", panel, "TOPLEFT", UI.PAD + UI.CONTENT_WIDTH, y + 31)
    add:SetText("+ Add zone")
    add:SetScript("OnClick", addZone)
    UI.AttachHint(add, "Add zone", "Choose a mount for a zone you aren't in.")
    UI.RegisterRow(panel, add, "Add zone")
    local undone = UI.Link(panel, "Undo", undo, "GameFontHighlight")
    undone:SetPoint("RIGHT", add, "LEFT", -16, 0)
    local message = UI.FontString(panel, "GameFontHighlight")
    message:SetPoint("RIGHT", undone, "LEFT", -6, 0)
    parts.add, parts.undo, parts.message = add, undone, message

    y = y - 6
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

    local function render()
        local zones, current = remembered()
        parts.copy:SetShown(M.cfg().copy)
        for index, zone in ipairs(zones) do
            local row = rows[index]
            if not row then
                row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
                row:SetSize(UI.CONTENT_WIDTH, 42)
                row:SetPoint("TOPLEFT", UI.PAD, y - (index - 1) * 46)
                T.Surface(row, "raised", "edge")
                row.label = UI.FontString(row)
                row.label:SetPoint("LEFT", UI.CELL_INSET, 0)
                row.unset = "No preference"
                addControls(row)
                rows[index] = row
            end
            row.name, row.pickTitle = zone.name, "Your mount in " .. zone.name
            row.label:SetText(zone.name)
            paintControls(row, zone.key, "Your mount in " .. zone.name .. ".")
            row:Show()
        end
        for index = #zones + 1, #rows do rows[index]:Hide() end
        local bare = #zones == 0 and not current
        empty:SetShown(bare)
        add:SetShown(not bare)
        others:SetShown(#zones == 0 and current)
        if bare then paintEmpty(empty) end
        local last = undoable()
        undone:SetShown(last ~= nil)
        message:SetShown(last ~= nil)
        if last then message:SetText(last.name .. " forgotten.") end

        local bottom = y - (bare and 246 or math.max(#zones * 46, 24)) - 14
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
