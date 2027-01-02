local addon, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local D = ns.Client -- what's particular to this client
local ADDON_ICON = "Interface\\AddOns\\Speedster\\textures\\Speedster"

-- Spellbook events must refresh hidden pages too: search reads their live rows.
function ns.refreshOptions()
    for _, page in pairs(HC.Settings.pages) do
        if page.hcRefreshAll then page.hcRefreshAll() end
    end
    ns.MountStable.Refresh()
    if HC.Settings.searchBox and HC.Settings.searchBox:HasFocus() then HC.Settings:UpdateSearch() end
end

local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, id)
        if ok and icon then return icon end
    end
    if GetSpellTexture then
        local ok, icon = pcall(GetSpellTexture, id)
        if ok then return icon end
    end
end

-- Small sections reflow when an unavailable or dependent group disappears.
-- Search ownership stays on the page body, and hidden dependencies name their switch.
local function sections(panel, start)
    local groups = {}
    local function add(columns, parentRow, visible)
        local frame = CreateFrame("Frame", nil, panel)
        frame:SetWidth(UI.CONTENT_WIDTH + UI.PAD * 2)
        frame.hcHeaderOwner = panel.hcHeaderOwner or panel
        frame.hcRefresh, frame.hcRefreshAll = panel.hcRefresh, panel.hcRefreshAll
        frame.hcParentRow = parentRow
        UI.Columns(frame, columns)
        groups[#groups + 1] = { frame = frame, visible = visible }
        return frame, groups[#groups]
    end
    local function finish()
        local function layout()
            local y = start
            for _, group in ipairs(groups) do
                local shown = not group.visible or group.visible()
                group.frame:SetShown(shown)
                if shown then
                    group.frame:ClearAllPoints()
                    group.frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y)
                    group.frame:SetHeight(group.height)
                    y = y - group.height - 8
                end
            end
            if panel.hcSetBottom then panel.hcSetBottom(y) end
            return y
        end
        UI.OnRefresh(panel, layout)
        return layout()
    end
    return add, finish
end

local function buildSpeed(panel, y)
    local add, finish = sections(panel, y)
    local setup, group = add(1)
    local sy = 0
    _, sy = UI.Header(setup, "Your speed key", sy, ADDON_ICON)
    _, sy = UI.Text(setup, "Press your speed key or click the floating button to use a movement action. Nothing casts automatically.", sy)
    local master
    master, sy = UI.Check(setup, "Enable speed key", "Turns your speed key and the floating button on or off. Extra keys are separate. Changes in combat apply afterwards.", sy,
        function() return ns.db.enabled end,
        function(v) ns.db.enabled = v; ns.refreshSpeedButton() end)
    local status = UI.Row(setup, sy, UI.CELL_H, "Speed key",
        "Your main movement binding. Open Key Bindings to set or change it.")
    local keyText = UI.FontString(status, "GameFontHighlight")
    keyText:SetPoint("LEFT", status.Title, "RIGHT", 12, 0)
    local change = UI.Button(status, 90, 22, "quiet")
    change:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    change:SetScript("OnClick", function() HC.Settings:Show("Key Bindings") end)
    keyText:SetPoint("RIGHT", change, "LEFT", -12, 0)
    keyText:SetJustifyH("LEFT")
    if keyText.SetWordWrap then keyText:SetWordWrap(false) end
    UI.AttachHint(change, "Set or change speed key", "Open Key Bindings to set or change your main movement key.")
    UI.RegisterRow(setup, change, "Set or change speed key")
    local function refreshKeyStatus()
        local keys = { GetBindingKey(ns.getPrimaryBindingCommand()) }
        local labels = {}
        for _, key in ipairs(keys) do labels[#labels + 1] = HC.Bindings.Label(key) end
        keyText:SetText(#labels > 0 and table.concat(labels, ", ") or "Not set")
        change:SetText(#labels > 0 and "Change" or "Set key")
    end
    ns.RefreshSpeedKeyStatus = refreshKeyStatus
    -- Each window theme has its own page, so the one in use takes this back.
    panel.hcRestore = function() ns.RefreshSpeedKeyStatus = refreshKeyStatus end
    UI.OnRefresh(panel, refreshKeyStatus)
    sy = status.hcNextY
    local reminders
    reminders, sy = UI.Check(setup, "Show movement reminders", "Show ready icons while running out of combat. " .. (D.retail and "Covers Dash and Tiger Dash." or "Covers Dash and equipped items enabled under Items.") .. " The bar has a drag handle and a preview under Visibility.", sy,
        function() return ns.db.show_movement_reminders end,
        function(v)
            if not ns.db.enabled then return end
            ns.db.show_movement_reminders = v; ns.refreshSpeedButton()
        end)
    UI.OnRefresh(panel, function() UI.SetEnabled(reminders.hcCheckbox, ns.db.enabled) end)
    group.height = -UI.Flush(setup, sy) + 4

    local _, class = UnitClass("player")
    local preferences, cg = add(2, master, function() return ns.db.enabled end)
    local cy = 0
    _, cy = UI.Header(preferences, "Class movement", cy, function()
        local _, move = ns.getClassMove()
        local id = D.CLASS_ICON[class] or move and move[1] or D.MOVES[class] and D.MOVES[class][1][1]
        return id and spellIcon(id)
    end)
    _, cy = UI.Text(preferences, D.CLASS_TEXT[class] or "Speedster has no speed spell for this class. Any extra keys on Key Bindings still work.", cy)
    local formY, formRow, note, dashRow = cy
    local formHeight, noteHeight, dashHeight, formKnown, formKey
    if class == "DRUID" or class == "SHAMAN" then
        formKey = class == "DRUID" and "druid_use_travel" or "shaman_use_ghost_wolf"
        formKnown = function()
            if class == "SHAMAN" then return ns.isSpellKnownSafe(2645) end
            return ns.isSpellKnownSafe(783) or ns.isSpellKnownSafe(33943) or ns.isSpellKnownSafe(40120)
        end
        formRow, cy = UI.Check(preferences, class == "DRUID" and "Use Travel Form outdoors" or "Use Ghost Wolf",
            class == "DRUID" and (D.retail and "Use Travel Form outdoors, in water and in the air. Turn off to stay in Cat Form."
                or "Use Travel Form outdoors and Flight Form where allowed. Turn off to keep Aquatic Form in water and Cat Form elsewhere. Requires learned forms.")
                or "Use learned Ghost Wolf on your speed key. Water Walking remains a separate utility action.", cy,
            function() return ns.db[formKey] end,
            function(v)
                if not ns.db.enabled or (not formKnown() and not ns.db[formKey]) then return end
                ns.db[formKey] = v; ns.refreshSpeedButton()
            end)
        cy = UI.Flush(preferences, cy)
        formHeight = formY - cy
        local noteY = cy
        note, cy = UI.Text(preferences, "Not learned yet. Learn the form to enable it here.", cy)
        noteHeight = noteY - cy
    end
    if class == "DRUID" then
        local dashY = cy
        dashRow, cy = UI.Check(preferences, "Use Dash in Cat Form", "Requires learned Cat Form and Dash. Outdoors with Travel Form enabled: attempt Dash once, then use the outdoor form on subsequent presses until you leave Cat. Outside combat, Dash on cooldown is skipped immediately. In combat, the next press advances even if Dash failed. Swimming and falling priorities remain.", cy,
            function() return ns.db.druid_dash_in_cat end,
            function(v)
                if not ns.db.enabled then return end
                ns.db.druid_dash_in_cat = v; ns.refreshSpeedButton()
            end)
        cy = UI.Flush(preferences, cy)
        dashHeight = dashY - cy
    end
    cg.height = -cy + 4
    if formRow then
        UI.OnRefresh(panel, function()
            local learned = formKnown()
            local showForm = learned or ns.db[formKey]
            formRow:SetShown(showForm)
            UI.SetEnabled(formRow.hcCheckbox, ns.db.enabled and showForm)
            note:SetShown(not learned)

            local y = formY
            if showForm then y = y - formHeight end
            if not learned then
                note:ClearAllPoints()
                note:SetPoint("TOPLEFT", UI.PAD + 2, y - 4)
                y = y - noteHeight
            end
            if dashRow then
                dashRow:ClearAllPoints()
                dashRow:SetPoint("TOPLEFT", UI.PAD, y)
                UI.SetEnabled(dashRow.hcCheckbox, ns.db.enabled)
                y = y - dashHeight
            end
            cg.height = -y + 4
        end)
    end

    local function racialAvailable() return ns.isSpellKnownSafe(1259416) or ns.db.walk_on_air_while_falling end
    local racial, rg = add(1, nil, function() return racialAvailable() and ns.db.enabled end)
    local ry = 0
    _, ry = UI.Header(racial, "Racial movement", ry, function() return spellIcon(1259416) end)
    local racialRow
    racialRow, ry = UI.Check(racial, "Walk on Air while falling", "While falling out of combat, your speed key casts Walk on Air instead. It never casts on its own.", ry,
        function() return ns.db.walk_on_air_while_falling end,
        function(v)
            if not ns.db.enabled or not racialAvailable() then return end
            ns.db.walk_on_air_while_falling = v; ns.refreshSpeedButton()
        end)
    UI.OnRefresh(panel, function()
        -- Unavailable racial rows have no search parent; a genuine dependency does.
        racial.hcParentRow = racialAvailable() and master or nil
        UI.SetEnabled(racialRow.hcCheckbox, ns.db.enabled and racialAvailable())
    end)
    rg.height = -ry + 4

    local inspect, ig = add(1)
    local iy = 0
    _, iy = UI.Header(inspect, "Current macro", iy, "Interface\\Icons\\INV_Misc_Note_01")
    _, iy = UI.Text(inspect, D.retail and "The movement action your speed key has ready. Read-only."
        or "Prepared movement action. The speed key can also choose the equipped Stopwatch and track Dash then the outdoor form. Read-only.", iy)
    local macro = CreateFrame("EditBox", nil, inspect, "BackdropTemplate")
    macro:SetSize(UI.CONTENT_WIDTH - 24, 40)
    macro:SetPoint("TOPLEFT", UI.PAD + 12, iy)
    macro:SetAutoFocus(false)
    macro:SetMultiLine(true)
    macro:SetFontObject(ChatFontNormal)
    macro:SetTextInsets(8, 8, 8, 8)
    T.Surface(macro, "rail", "edge")
    local measure = UI.FontString(inspect, "ChatFontNormal")
    measure:SetWidth(UI.CONTENT_WIDTH - 40)
    measure:SetWordWrap(true)
    measure:Hide()
    local function macroText()
        if not ns.db.enabled then return "Speed key disabled. Enable it above to use your speed key." end
        local text = ns.getMacro()
        if text ~= "" then return text end
        if ns.db.use_nifty_stopwatch and ns.hasEquippedStopwatch() then return "No movement action ready. Check your movement preferences, spells and equipped gear." end
        return "No speed macro yet for this class and level. Learn a supported spell or check your movement preferences."
    end
    local updating
    local function render()
        local text = macroText()
        if updating or macro:GetText() == text then return end
        updating = true
        macro:SetText(text)
        local lines = 1
        for _ in text:gmatch("\n") do lines = lines + 1 end
        -- Count wrapped lines too, while leaving enough room for long form macros.
        measure:SetText(text)
        local measured = measure:GetStringHeight() or 0
        measure:SetText("")
        local height = math.max(40, measured + 16, lines * 14 + 16)
        macro:SetHeight(height)
        ig.height = -iy + height + 8
        updating = false
    end
    macro:SetScript("OnTextChanged", render)
    macro:SetScript("OnEscapePressed", function(self) render(); self:ClearFocus() end)
    UI.AttachHint(macro, "Current macro", "Read-only generated movement macro; select to copy for inspection. Class conditions choose water, indoors, outdoors and flight. " .. (D.retail and "This" or "Walk on Air is prepared on each press outside combat; this") .. " view is refreshed with settings and spellbook changes.")
    UI.RegisterRow(inspect, macro, "Current macro")
    UI.OnRefresh(panel, render)
    render()
    ig.height = -iy + macro:GetHeight() + 8
    return finish()
end

local function buildItems(panel, y)
    local add, finish = sections(panel, y)
    local empty, emptyGroup = add(1, nil, function() return not ns.hasEquippedStopwatch() end)
    local _, bottom = UI.Text(empty, "Equip a supported movement item to see its settings here.", 0)
    emptyGroup.height = -bottom + 4
    local items, itemGroup = add(1, nil, ns.hasEquippedStopwatch)
    local stopwatch
    stopwatch, bottom = UI.Check(items, "Use Nifty Stopwatch", "Use your equipped Stopwatch when it's ready, ahead of class movement. Skips the Stopwatch in combat, while swimming or while mounted. Walk on Air still comes first while falling.", 0,
        function() return ns.db.use_nifty_stopwatch end,
        function(v)
            if not ns.db.enabled or not ns.hasEquippedStopwatch() then return end
            ns.db.use_nifty_stopwatch = v; ns.refreshSpeedButton()
        end)
    UI.OnRefresh(panel, function() UI.SetEnabled(stopwatch.hcCheckbox, ns.db.enabled) end)
    itemGroup.height = -UI.Flush(items, bottom) + 4
    return finish()
end

ns.addMountSettings()

local speedTabs = { { name = "Speed", build = buildSpeed } }
if not D.retail then speedTabs[2] = { name = "Items", build = buildItems } end
HC.Settings:NewPage({ name = "Speed", description = "Choose your movement preferences, then set a key on Key Bindings.",
    tabs = speedTabs })

local function actionItems(includeUnavailable)
    local items = {}
    for _, action in ipairs(ns.getUtilityActions(includeUnavailable)) do
        items[#items + 1] = {
            id = action.bindingCommand, name = action.label,
            icon = spellIcon(action.spellName or action.spellID),
            detail = (action.warning or "Optional utility action; separate from your primary speed key.")
                .. (not action.spellName and " Not currently learned; you can remove its saved binding." or ""),
        }
    end
    return items
end
local function speedItem()
    return { id = ns.getPrimaryBindingCommand(), name = "Speed key", icon = ADDON_ICON,
        detail = "Uses your Speed page preferences and known class spells. Extra keys are separate." }
end

HC.Settings:NewPage({ name = "Key Bindings", columns = 1, description = "Set your speed key first. Extra keys are optional." }, function(panel, y)
    return HC.Bindings.Page(panel, y, {
        inputs = { keys = true, mouse = true, wheel = true },
        empty = "No keys assigned. Choose Speed key on the right to get started.",
        poolHint = "Click an action, then press a key, mouse button or wheel. Modifiers work too.",
        pool = function() return {
            { title = "Primary speed key", items = { speedItem() } },
            { title = "Optional utility keys", items = actionItems(), empty = "No extra movement spells learned yet." },
        } end,
        label = function(keys)
            if type(keys) ~= "table" then return HC.Bindings.Label(keys) end
            local labels = {}
            for _, key in ipairs(keys) do labels[#labels + 1] = HC.Bindings.Label(key) end
            return table.concat(labels, ", ")
        end,
        bound = function()
            local bound, all = {}, actionItems(true)
            table.insert(all, 1, speedItem())
            for _, item in ipairs(all) do
                local keys = { GetBindingKey(item.id) }
                if #keys > 0 then
                    item.key = keys
                    bound[#bound + 1] = item
                end
            end
            return bound
        end,
        bind = function(item, key)
            local function apply(replace)
                local ok, why, conflict = HC.Bindings.BindCommand(item.id, key, replace)
                if ok then
                    ns.refreshOptions()
                    HC.Print(("bound %s to %s"):format(item.name, HC.Bindings.Label(key)))
                end
                return ok, why, conflict
            end
            local ok, why, conflict = apply(false)
            if conflict == "conflict" then return false, why, function() return apply(true) end end
            return ok, why
        end,
        unbind = function(id)
            local ok, problem = ns.unbindAction(id)
            if not ok then HC.Print(problem) end
        end,
        clearAll = function()
            local all = actionItems(true)
            table.insert(all, 1, speedItem())
            for _, item in ipairs(all) do
                local ok, problem = ns.unbindAction(item.id)
                if not ok then HC.Print(problem); return end
            end
        end,
    })
end)

HC.Settings:AddVisibility()
HC.spec.visibility = function(panel, y)
    _, y = UI.Header(panel, "Floating button", y, ADDON_ICON)
    local show
    show, y = UI.Check(panel, "Show floating button", "A clickable speed button on screen. Shift-left-drag to move it. Uses the same movement preferences as your primary speed key.", y,
        function() return ns.db.show_floating_button end,
        function(v) ns.db.show_floating_button = v; ns.refreshSpeedButton() end)
    _, y = UI.Dropdown(panel, "Button outline", "The shape and border of the floating button. With Masque, choose Masque here and pick a skin in /msq.", y,
        function() return (HC.Masque.OutlineChoices("Speedster")) end,
        function() return select(2, HC.Masque.OutlineChoices("Speedster")) end,
        function() return ns.db.floating_button_outline end,
        function(v) ns.db.floating_button_outline = v; ns.refreshSpeedButton() end)
    _, y = UI.Dropdown(panel, "Right-click opens", "What right-clicking the floating button opens. Menu has the Stable, settings and quick switches together.", y,
        { "WHEEL", "STABLE", "SETTINGS", "MENU" },
        { WHEEL = "Mount wheel", STABLE = "Stable", SETTINGS = "Settings", MENU = "Menu" },
        function() return ns.db.floating_right_click end,
        function(v) ns.db.floating_right_click = v end)
    local flights
    flights, y = UI.Check(panel, "Hide on flights", "Hide the floating button from takeoff to landing on a flight path. Requires Show floating button; protected visibility changes wait until combat ends.", y,
        function() return ns.db.hide_on_flights end,
        function(v) if ns.db.show_floating_button then ns.db.hide_on_flights = v; ns.refreshSpeedButton() end end)
    -- Keep position reset accessible even while the button is hidden.
    UI.OnRefresh(panel, function()
        UI.SetEnabled(flights.hcCheckbox, ns.db.show_floating_button)
        flights:EnableMouse(ns.db.show_floating_button)
    end)
    _, y = UI.ActionRow(panel, y, "Button position", "Re-centre", function() HC.Commands:Dispatch("reset position") end,
        "Move only the floating button back to the centre. Keeps all settings, visibility choices and key bindings. Shift-left-drag to position it yourself.")
    _, y = UI.Header(panel, "Movement reminders", y, ADDON_ICON)
    _, y = UI.Dropdown(panel, "Reminder style", "The shape and border of the " .. (D.retail and "Dash icon." or "Dash and Nifty Stopwatch icons.") .. " With Masque, choose Masque here and pick a skin in /msq.", y,
        function() return (HC.Masque.OutlineChoices("Plain", true)) end,
        function() return select(2, HC.Masque.OutlineChoices("Plain", true)) end,
        function() return ns.db.movement_reminder_style end,
        function(v) ns.db.movement_reminder_style = v; ns.renderMovementReminders() end)
    _, y = UI.ActionRow(panel, y, "Reminder bar", "Preview", ns.toggleMovementReminderPreview,
        "Show or hide " .. (D.retail and "a sample icon." or "two sample icons.") .. " Drag the grip above the icons to move the bar.")
    _, y = UI.Check(panel, "Show reminder drag handle", "Show the grip above the reminder icons. Right-click it to open the menu or Visibility, following your minimap right-click setting.", y,
        function() return ns.db.show_movement_reminder_handle end,
        function(v) ns.db.show_movement_reminder_handle = v; ns.renderMovementReminders() end)
    _, y = UI.Dropdown(panel, "Reminder direction", nil, y, { "VERTICAL", "HORIZONTAL" }, { "Vertical", "Horizontal" },
        function() return ns.db.movement_reminder_horizontal and "HORIZONTAL" or "VERTICAL" end,
        function(v) ns.db.movement_reminder_horizontal = v == "HORIZONTAL"; ns.renderMovementReminders() end)
    _, y = UI.Slider(panel, "Reminder icon size", nil, y, 24, 64, 2,
        function() return ns.db.movement_reminder_size end,
        function(v) ns.db.movement_reminder_size = v; ns.renderMovementReminders() end,
        function(v) return v .. " px" end)
    _, y = UI.ActionRow(panel, y, "Reminder position", "Re-centre", ns.resetMovementReminderPosition,
        "Put the reminder bar back in its starting place above screen center.")
    return y
end
