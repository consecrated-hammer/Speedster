-- Search, dynamic spell availability, persisted settings and binding lifecycle.
local S = dofile("tests/support.lua")
local eq, wow = S.equal, S.wow
local function row(HC, page, label)
    local body = HC.Settings.pages[page].bodies[page]
    return body.hcRows[label]
end
local function match(HC, query, label)
    for _, result in ipairs(HC.Settings:Search(query, 1000)) do
        if result.label == label then return result end
    end
end
local function spellEvent(ns) ns.core.scripts.OnEvent(ns.core, "SPELLS_CHANGED") end

do
    local ns, HC, world = S.load({ class = "WARRIOR" })
    local equipped
    local original = GetInventoryItemID
    GetInventoryItemID = function(_, slot) return slot == 14 and equipped or nil end
    HC.Settings:Show("Speed")
    eq(match(HC, "Stopwatch", "Use Nifty Stopwatch"), nil, "unequipped item is absent from search")
    equipped = 2820
    ns.core.scripts.OnEvent(ns.core, "PLAYER_EQUIPMENT_CHANGED", 14)
    assert(HC.Settings:Focus("Speed", "Use Nifty Stopwatch"), "search opens Items for equipped Stopwatch")
    eq(HC.Settings.pages.Speed.selectedTab, "Items", "Stopwatch setting lives on Items")
    wow.Click(S.switch("Use Nifty Stopwatch"))
    eq(ns.db.use_nifty_stopwatch, true, "equipped item can be enabled")
    equipped = nil
    world.combat = true
    ns.core.scripts.OnEvent(ns.core, "PLAYER_EQUIPMENT_CHANGED", 14)
    eq(match(HC, "Stopwatch", "Use Nifty Stopwatch"), nil, "swap hides the item setting even during combat")
    eq(ns.db.use_nifty_stopwatch, true, "swap retains item preference")
    GetInventoryItemID = original
end

for _, scale in ipairs({ 0.7, 1.3 }) do
    for _, class in ipairs({ "DRUID", "SHAMAN", "HUNTER", "ROGUE", "MAGE", "PRIEST", "PALADIN", "WARRIOR" }) do
        local saved = { enabled = true, druid_use_travel = false, shaman_use_ghost_wolf = false,
            walk_on_air_while_falling = false, show_floating_button = false, hide_on_flights = false,
            floating_button_point = { point = "TOP", relativePoint = "TOP", x = 123, y = -72 },
            hammerCore = { settingsScale = scale, minimap = false, startupMessage = false } }
        local ns, HC = S.load({ class = class, saved = saved, known = {} })
        -- Catch duplicate registrations at construction, before a table overwrite can hide them.
        local register = HC.UI.RegisterRow
        HC.UI.RegisterRow = function(parent, widget, label)
            local owner = parent.hcHeaderOwner or parent
            if type(label) == "string" and owner.hcRows and owner.hcRows[label] then
                eq(owner.hcRows[label], widget, "unique row: " .. label)
            end
            return register(parent, widget, label)
        end
        HC.Settings:Show("Speed")
        eq(S.pageErrors(HC), "", class .. " every page builds at " .. scale)
        for _, spec in ipairs(HC.Settings.order) do
            for _, body in pairs(HC.Settings.pages[spec.name].bodies) do
                for label in pairs(body.hcRows or {}) do
                    if match(HC, label, label) then assert(HC.Settings:Focus(spec.name, label), "focus " .. label) end
                end
            end
        end
        for _, label in ipairs({ "Enable speed key", "Speed key", "Set or change speed key", "Current macro",
            "Show floating button", "Hide on flights", "Re-centre button", "Show minimap button",
            "Minimap right-click", "Show startup message", "Show what's new after updates",
            "Show unread marker", "What's new sound", "Settings search", "Show support links", "Window scale", "Copy report" }) do
            assert(match(HC, label, label), "required control searchable: " .. label)
        end
        eq(row(HC, "Speed", "Set or change speed key"):GetText(), "Set key", "unbound action says Set key")
        local status = row(HC, "Speed", "Speed key")
        local unset
        for _, region in ipairs(wow.regions) do
            if region.parent == status and region:GetText() == "Not set" then unset = region end
        end
        assert(unset, "Speed page explicitly shows no binding")
        eq(saved.enabled, true, "enabled survives page building")
        eq(saved.druid_use_travel, false, "travel preference survives")
        eq(saved.shaman_use_ghost_wolf, false, "wolf preference survives")
        eq(saved.walk_on_air_while_falling, false, "racial opt-in survives")
        eq(saved.hide_on_flights, false, "flight preference survives")
        eq(saved.floating_button_point.x, 123, "position survives")
        eq(saved.hammerCore.settingsScale, scale, "window scale survives")
        eq(match(HC, "Walk on Air while falling", "Walk on Air while falling"), nil, "unavailable racial control excluded")
        HC.Settings:Show("Visibility")
        eq(S.switch("Hide on flights").enabled, false, "dependent flight control disabled")
        wow.Click(S.switch("Hide on flights")) -- direct handler must still be safe
        eq(saved.hide_on_flights, false, "disabled dependent cannot mutate")
        wow.Click(wow.FindButton("Re-centre button"))
        eq(saved.floating_button_point, nil, "position alone reset")
        eq(saved.show_floating_button, false, "position reset keeps visibility")
        eq(saved.druid_use_travel, false, "position reset keeps class choice")
        eq(saved.hammerCore.minimap, false, "position reset keeps shared choices")
    end
end

do
    local saved = { enabled = true, druid_dash_in_cat = false }
    local ns, HC = S.load({ class = "DRUID", saved = saved, known = { [768] = true, [1850] = true } })
    HC.Settings:Show("Speed")
    eq(saved.druid_dash_in_cat, false, "Dash opt-out survives loading")
    assert(match(HC, "Dash", "Use Dash in Cat Form"), "Cat Dash preference is searchable")
    assert(HC.Settings:Focus("Speed", "Use Dash in Cat Form"), "search focuses Cat Dash preference")
    wow.Click(S.switch("Use Dash in Cat Form"))
    eq(saved.druid_dash_in_cat, true, "Cat Dash preference can be enabled")
    wow.Click(S.switch("Use Dash in Cat Form"))
    eq(saved.druid_dash_in_cat, false, "Cat Dash preference can be disabled")
    saved.enabled = false
    ns.refreshSpeedButton()
    HC.Settings:Show("Speed")
    assert(match(HC, "Dash", "Use Dash in Cat Form"), "hidden Cat Dash setting stays searchable")
    assert(HC.Settings:Focus("Speed", "Use Dash in Cat Form"), "hidden Cat Dash search focuses its master switch")
end

do
    local known = { [768] = true }
    local ns, HC, world = S.load({ known = known, saved = { enabled = true, druid_use_travel = true } })
    HC.Settings:Show("Speed")
    eq(S.switch("Use Travel Form outdoors").enabled, true, "saved unlearned preference can be disabled")
    wow.Click(S.switch("Use Travel Form outdoors"))
    eq(ns.db.druid_use_travel, false, "saved unlearned preference disabled")
    eq(match(HC, "Use Travel Form outdoors", "Use Travel Form outdoors"), nil, "unlearned off control excluded")
    HC.Settings:Show("Visibility") -- learn while both owning pages are hidden
    known[783], known[1850], known[1259416] = true, true, true
    spellEvent(ns)
    assert(match(HC, "Use Travel Form outdoors", "Use Travel Form outdoors"), "new form indexed")
    assert(match(HC, "Walk on Air while falling", "Walk on Air while falling"), "new racial indexed")
    assert(match(HC, "Dash", "Bind: Dash"), "new utility tile indexed")
    HC.Settings:Show("Speed")
    local travel = row(HC, "Speed", "Use Travel Form outdoors")
    local dashRow = row(HC, "Speed", "Use Dash in Cat Form")
    local _, _, travelY = travel:GetPoint()
    local _, _, dashY = dashRow:GetPoint()
    eq(travelY - dashY, travel:GetHeight() + 4, "learned form does not reserve space for its hidden note")
    wow.Click(S.switch("Use Travel Form outdoors"))
    local macro = row(HC, "Speed", "Current macro")
    eq(macro:GetText(), ns.getMacro(), "macro refreshed after preferences")
    macro:SetText("/cast Something unsafe")
    macro.scripts.OnTextChanged(macro, true)
    eq(macro:GetText(), ns.getMacro(), "generated macro is read-only")
    known[783] = nil
    spellEvent(ns)
    local _, _, unlearnedDashY = dashRow:GetPoint()
    eq(dashY - unlearnedDashY, 24, "losing the form makes room for the note again")
    eq(macro:GetText(), ns.getMacro(), "macro refreshed after spell removal")
    wow.Click(S.switch("Enable speed key"))
    eq(HC.Settings:Focus("Speed", "Use Travel Form outdoors"), row(HC, "Speed", "Enable speed key"), "hidden child focuses enable switch")
    wow.Click(S.switch("Enable speed key"))

    local command = ns.getPrimaryBindingCommand()
    local dash = "CLICK Speedster_SpeedButton_druidDash:LeftButton"
    world.bindings.F, world.bindings.G = command, command
    world.bindings.H = dash
    local refreshOptions = ns.refreshOptions
    ns.refreshOptions = function() error("UPDATE_BINDINGS must not rebuild settings") end
    local savedDB = ns.db
    ns.db = nil
    ns.core.scripts.OnEvent(ns.core, "UPDATE_BINDINGS") -- safe before initialization
    ns.db = savedDB
    ns.core.scripts.OnEvent(ns.core, "UPDATE_BINDINGS")
    ns.refreshOptions = refreshOptions
    local status = row(HC, "Speed", "Speed key")
    local label
    for _, region in ipairs(wow.regions) do
        if region.parent == status and region:GetText() == "F, G" then label = region end
    end
    assert(label, "Speed page shows every bound key while hidden")
    eq(row(HC, "Speed", "Set or change speed key"):GetText(), "Change", "bound action says Change")
    wow.Click(row(HC, "Speed", "Set or change speed key"))
    eq(HC.Settings.selected, "Key Bindings", "status action opens bindings")
    local active = row(HC, "Key Bindings", "Change binding: Speed key")
    S.contains(active.key:GetText(), "F, G", "all current keys are displayed")
    known[1850] = nil
    spellEvent(ns)
    eq(match(HC, "Dash", "Bind: Dash"), nil, "removed spell tile not stale")
    assert(match(HC, "Dash", "Remove binding: Dash"), "unavailable saved binding remains removable")
    wow.Click(row(HC, "Key Bindings", "Remove binding: Dash"))
    eq(world.bindings.H, nil, "unlearned binding removed")
    eq(match(HC, "Dash", "Remove binding: Dash"), nil, "removed bound row not stale")

    -- Drive the real shared capture prompt and conflict replacement.
    local function capture()
        HC.Settings:Show("Key Bindings")
        wow.Click(row(HC, "Key Bindings", "Bind: Speed key"))
        return HC.Bindings.Capture.frame
    end
    world.bindings.X = "JUMP"
    local catcher = capture()
    catcher.scripts.OnKeyDown(catcher, "X")
    eq(world.bindings.X, "JUMP", "conflict preserved before Replace")
    eq(catcher.prompt.replace:IsShown(), true, "explicit Replace offered")
    wow.Click(catcher.prompt.replace)
    eq(world.bindings.X, command, "Replace applies chosen key")
    eq(world.bindings.F, nil, "old first key removed")
    eq(world.bindings.G, nil, "old second key removed")
    IsControlKeyDown = function() return true end
    catcher = capture()
    catcher.scripts.OnMouseDown(catcher, "Button4")
    eq(world.bindings["CTRL-BUTTON4"], command, "modified mouse binding")
    IsControlKeyDown = function() return false end
    IsShiftKeyDown = function() return true end
    catcher = capture()
    catcher.scripts.OnMouseWheel(catcher, -1)
    eq(world.bindings["SHIFT-MOUSEWHEELDOWN"], command, "modified wheel binding")
    IsShiftKeyDown = function() return false end
    catcher = capture()
    catcher.scripts.OnMouseDown(catcher, "LeftButton")
    eq(world.bindings.BUTTON1, nil, "bare left click rejected")
    S.contains(catcher.prompt.error:GetText(), "Add Shift", "unsafe mouse feedback")
    HC.Bindings.Capture:Stop()
    world.combat = true
    catcher = capture()
    catcher.scripts.OnKeyDown(catcher, "Q")
    eq(world.bindings.Q, nil, "combat binding refused")
    S.contains(catcher.prompt.error:GetText(), "combat", "combat error visible")
    local ok = ns.unbindAction(command)
    eq(ok, false, "combat removal refused")
    world.combat = false
    HC.Bindings.Capture:Stop()
    local setBinding = SetBinding
    SetBinding = function() return false end
    catcher = capture()
    catcher.scripts.OnKeyDown(catcher, "Q")
    S.contains(catcher.prompt.error:GetText(), "game refused", "binding failure visible")
    eq(ns.unbindAction(command), false, "failed removal reported")
    SetBinding = setBinding
    HC.Bindings.Capture:Stop()
    -- Slash shortcut intentionally retains its established conflict policy.
    world.bindings.Z = "JUMP"
    assert(ns.bindKey("Z"))
    eq(world.bindings.Z, command, "slash bind keeps replacement behaviour")
    world.bindings.H = dash -- no longer learned; clear must still remove it
    world.bindings.K = "JUMP"
    HC.Settings:Show("Key Bindings")
    wow.Click(row(HC, "Key Bindings", "Clear all bindings"))
    wow.Click(HC.Dialog.frame.accept)
    eq(world.bindings.Z, nil, "clear removes primary")
    eq(world.bindings.H, nil, "clear removes unavailable utility")
    eq(world.bindings.K, "JUMP", "clear preserves unrelated binding")
end
io.write("Speedster settings UX tests passed\n")
