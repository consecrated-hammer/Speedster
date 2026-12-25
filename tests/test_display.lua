-- What Speedster puts on screen and on the key: the macro it builds for each
-- class, the Current macro box, the floating button and its tooltip, and
-- the binding text it reports.
local S = dofile("tests/support.lua")
local equal, contains, wow = S.equal, S.contains, S.wow

local function macroFor(class, known, saved)
    saved = saved or { enabled = true, druid_use_travel = true, shaman_use_ghost_wolf = true, show_floating_button = true }
    local ns = S.load({ class = class, known = known, saved = saved })
    return ns.getMacro(), ns
end

local function set(...)
    local result = {}
    for _, id in ipairs({ ... }) do result[id] = true end
    return result
end

-- Class macros.
equal(macroFor("DRUID", set(768, 1066, 783, 40120)),
    "/cast [swimming]!Spell 1066;[indoors]!Spell 768;[flyable,nocombat]!Spell 40120;!Spell 783",
    "druid: aquatic, cat, flight and travel")
equal(macroFor("DRUID", set(768, 1066, 783, 33943)),
    "/cast [swimming]!Spell 1066;[indoors]!Spell 768;[flyable,nocombat]!Spell 33943;!Spell 783",
    "druid: the older Flight Form")
equal(macroFor("DRUID", set(768, 783)), "/cast [indoors]!Spell 768;[flyable,nocombat]!Spell 783;!Spell 783",
    "druid: Travel Form doubles as the air form")
equal(macroFor("DRUID", set(768, 1066, 783), { enabled = true, druid_use_travel = false }),
    "/cast [swimming]!Spell 1066;!Spell 768", "druid: Travel Form off keeps aquatic and cat")
equal(macroFor("DRUID", set(1066)), "/cast [swimming]!Spell 1066", "druid: aquatic only")
equal(macroFor("DRUID", set(768)), "/cast !Spell 768", "druid: cat only")
equal(macroFor("DRUID", {}), "", "druid: nothing learned")
equal(macroFor("SHAMAN", set(2645)), "/cast !Spell 2645", "shaman: Ghost Wolf")
equal(macroFor("SHAMAN", set(2645), { enabled = true, shaman_use_ghost_wolf = false }), "", "shaman: Ghost Wolf off")
equal(macroFor("HUNTER", set(5118)), "/cast !Spell 5118", "hunter: Aspect of the Cheetah")
equal(macroFor("ROGUE", set(2983)), "/cast Spell 2983", "rogue: Sprint")
equal(macroFor("MAGE", set(1953)), "/cast Spell 1953", "mage: Blink")
equal(macroFor("WARRIOR", set(2983, 1953)), "", "warrior: other classes' spells don't count")
equal(macroFor("ROGUE", set(2983), { enabled = false }), "", "a disabled macro is empty")

-- The legacy spellbook checks still count on Forever.
do
    local ns = S.load({ class = "HUNTER", known = {} })
    IsPlayerSpell = function(id) return id == 5118 end
    equal(ns.getMacro(), "/cast !Spell 5118", "IsPlayerSpell is merged in")
    IsPlayerSpell = nil
    IsSpellKnown = function(id) return id == 5118 end
    equal(ns.getMacro(), "/cast !Spell 5118", "IsSpellKnown is merged in")
    C_SpellBook.IsSpellKnown = function() error("bad API") end
    equal(ns.getMacro(), "/cast !Spell 5118", "a failing modern API falls back")
    IsSpellKnown = nil
end

-- Extra movement actions: only known ones, self-cast where it matters.
do
    local ns = S.load({ class = "SHAMAN", known = set(546, 1044, 13159) })
    local byID = {}
    for _, action in ipairs(ns.getUtilityActions()) do byID[action.id] = action end
    equal(byID.shamanWaterWalking.macro, "/cast [@player] Spell 546", "Water Walking casts on yourself")
    equal(byID.paladinFreedom.macro, "/cast [@player] Spell 1044", "Freedom casts on yourself")
    equal(byID.hunterPack.macro, "/cast Spell 13159", "Aspect of the Pack is a plain cast")
    contains(byID.hunterPack.warning, "dazes", "Aspect of the Pack warns about dazes")
    equal(byID.druidDash, nil, "unknown actions are left out")
    equal(_G.Speedster_SpeedButton_shamanWaterWalking:GetAttribute("macrotext"), "/cast [@player] Spell 546",
        "the Water Walking key is ready")
    equal(_G.Speedster_SpeedButton_druidDash:GetAttribute("macrotext"), "", "an unknown action's key is empty")
end

-- The Current macro box follows changes made anywhere.
do
    local ns, HC = S.load({ class = "ROGUE", known = set(2983) })
    HC.Settings:Show("Speed")
    local box = wow.FindText("/cast Spell 2983")
    assert(box, "Current macro shows the macro")
    equal(box.kind, "EditBox", "in a copyable box")
    equal(box:GetHeight(), 40, "short generated macro fits a compact field")
    SlashCmdList.SPEEDSTER("toggle")
    ns.db.enabled = false
    ns.refreshSpeedButton()
    equal(box:GetText(), "Speed key disabled. Enable it above to use your speed key.", "turning the macro off updates the box")
    ns.db.enabled = true
    ns.refreshSpeedButton()
    equal(box:GetText(), "/cast Spell 2983", "turning it on fills it again")
    box:SetText("edited")
    box.scripts.OnEscapePressed(box)
    equal(box:GetText(), "/cast Spell 2983", "Escape puts the macro back")
end

-- The floating button: icon, tooltip, shift-drag and its saved spot.
do
    local ns, HC = S.load({ class = "ROGUE", known = set(2983) })
    local button = S.floating()
    local original = button.icon
    local groups = {}
    local masque = {}
    function masque:Group(addon, _, id)
        equal(addon, "Speedster", "skin groups belong to Speedster")
        local group = { AddButton = function() end, RemoveButton = function() end }
        groups[id] = group
        return group
    end
    HC.Masque.Library = function() return masque end
    equal(ns.db.floating_button_outline, "DEFAULT", "the floating button starts with Speedster's own edge")
    ns.db.floating_button_outline = "MASQUE"
    ns.refreshSpeedButton()
    equal(button.hcMasque.group, groups["floating-button"], "floating button uses the selected skin group")
    equal(button:GetAttribute("macrotext"), "/cast Spell 2983", "skinning keeps the speed action")
    equal(button.backdrop, nil, "the built-in outline is hidden when skinned")
    equal(ns.db.movement_reminder_style, "DEFAULT", "reminders start plain")
    ns.db.movement_reminder_style = "MASQUE"
    ns.toggleMovementReminderPreview()
    local reminder = _G.SpeedsterMovementReminderNiftyStopwatch
    equal(reminder.hcMasque.group, groups["movement-reminders"], "reminder preview uses its own skin group")
    ns.db.floating_button_outline = "DEFAULT"
    ns.refreshSpeedButton()
    equal(button.icon, original, "disabling the skin restores the original art")
    assert(button.backdrop.edgeFile, "the built-in outline is restored")
    equal(reminder.hcMasque.group, groups["movement-reminders"], "reminder skins are independent")
    ns.db.movement_reminder_style = "SOFT"
    ns.renderMovementReminders()
    equal(reminder.hcOutline, "SOFT", "reminders take an icon style of their own")
    equal(next(reminder.icon.masks) ~= nil, true, "Soft rounds the reminder icon")
    equal(button.hcOutline, "DEFAULT", "without touching the floating button")
    ns.db.floating_button_outline = "NONE"
    ns.refreshSpeedButton()
    equal(button.backdrop.edgeFile, nil, "None removes the edge")
    equal(button.icon.points[1][2], 0, "None lets the icon fill the button")
    local oldTexture = C_Texture
    C_Texture = { GetAtlasInfo = function() return {} end }
    ns.db.floating_button_outline = "BLIZZARD"
    ns.refreshSpeedButton()
    C_Texture = oldTexture
    equal(button.hcOutline, "BLIZZARD", "the Blizzard-style outline is drawn")
    equal(button.icon.points[1][2], 2, "the Blizzard frame insets the icon")
    equal(button.backdrop, nil, "the rounded slot replaces the square fill")
    equal(button.hcActionSlot:IsShown(), true, "the Blizzard slot is shown")
    equal(button.hcActionFrame.points[2][2], 1.5, "the frame art sits a pixel wider, like Blizzard's")
    ns.db.floating_button_outline = "DEFAULT"
    ns.refreshSpeedButton()
    equal(button.hcActionSlot:IsShown(), false, "leaving Blizzard-style hides its slot")
    equal(button.hcActionFrame:IsShown(), false, "leaving Blizzard-style hides its frame")
    local values = HC.Masque.OutlineChoices("Speedster")
    equal(values[#values], "MASQUE", "Masque is offered while it is loaded")
    HC.Masque.Library = function() end
    ns.db.floating_button_outline = "MASQUE"
    ns.refreshSpeedButton()
    equal(button.hcOutline, "DEFAULT", "without Masque the saved choice falls back to Speedster's edge")
    equal(ns.db.floating_button_outline, "MASQUE", "the fallback keeps the saved choice")
    equal(#HC.Masque.OutlineChoices("Speedster"), 9, "Masque is not offered when it is missing")
end

do
    local ns, HC, world = S.load({ class = "ROGUE", known = set(2983) })
    local button = S.floating()
    -- The headless client loads no textures, so the button falls back to the
    -- question mark; in game it shows Speedster's icon.
    equal(button.icon.texture, "Interface\\Icons\\INV_Misc_QuestionMark", "an icon when the texture is missing")
    equal(button:GetAttribute("macrotext"), "/cast Spell 2983", "the button carries the macro")
    local lines = {}
    GameTooltip.SetText = function(_, text) lines[#lines + 1] = text end
    GameTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
    button.scripts.OnEnter(button)
    equal(table.concat(lines, "|"), "Speedster|Left-click: use speed key|Shift + left-drag: move button", "tooltip")

    button.scripts.OnMouseDown(button, "LeftButton")
    equal(button._isDragging, nil, "a plain click doesn't drag")
    IsShiftKeyDown = function() return true end
    world.combat = true
    button.scripts.OnMouseDown(button, "LeftButton")
    equal(button._isDragging, nil, "no dragging in combat")
    world.combat = false
    button.scripts.OnMouseDown(button, "LeftButton")
    equal(button._isDragging, true, "shift-drag starts a move")
    button:ClearAllPoints()
    button:SetPoint("BOTTOM", UIParent, "BOTTOM", 12, 80)
    button.scripts.OnMouseUp(button)
    local spot = ns.db.floating_button_point
    equal(spot.point .. spot.relativePoint .. spot.x .. spot.y, "BOTTOMBOTTOM1280", "dropping saves the spot")
end

-- Reset position waits for combat to end.
do
    local ns, HC, world = S.load({ saved = { enabled = true, show_floating_button = true,
        floating_button_point = { point = "TOP", relativePoint = "TOP", x = 3, y = 4 } } })
    world.combat = true
    local ok, reason = ns.resetFloatingButtonPosition()
    equal(ok, false, "reset in combat is deferred")
    equal(reason, SPELL_FAILED_AFFECTING_COMBAT, "with the combat reason")
    equal(S.floating():GetPoint(), "TOP", "the button hasn't moved yet")
    S.regen(ns)
    equal(S.floating():GetPoint(), "CENTER", "it moves when combat ends")
end

-- Binding text: one key, two keys, none.
do
    local ns, HC, world = S.load({})
    equal(ns.getBindingText(), "Not bound", "nothing bound")
    world.bindings.F = ns.getPrimaryBindingCommand()
    equal(ns.getBindingText(), "F", "one key")
    world.bindings.G = ns.getPrimaryBindingCommand()
    equal(ns.getBindingText(), "F, G", "two keys")
    contains(HC.spec.status(), "Key: F, G", "status shows both keys")
end

io.write("Speedster display tests passed\n")

do
    local ns = S.load({ class = "ROGUE", known = set(2983), saved = { masque_floating_button = true } })
    equal(ns.db.floating_button_outline, "MASQUE", "the old Masque checkbox carries over to the dropdown")
    equal(ns.db.masque_floating_button, nil, "the old checkbox key is removed")
end
