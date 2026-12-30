local addon, ns = ...

local core = CreateFrame("Frame", addon.."Core")

local function addonMetadata(key)
	local getter = C_AddOns and C_AddOns.GetAddOnMetadata
	local value = getter and getter(addon, key)
	if value ~= nil then return value end
	return GetAddOnMetadata and GetAddOnMetadata(addon, key)
end
ns.addonMetadata = addonMetadata

-- What differs between Retail and WoW Forever is in SpeedsterClient_*.lua.
ns.core = core

local buttonName = addon.."_SpeedButton"
local bindingCommand = "CLICK "..buttonName..":LeftButton"
local STOPWATCH_ID = 2820
local TRINKET_SLOTS = { 13, 14 }
local STOPWATCH_CONDITION = "[nocombat,noswimming,nomounted]"
local STOPWATCH_MACRO = "/use "..STOPWATCH_CONDITION.." item:"..STOPWATCH_ID
local utilityActions = ns.Client.UTILITIES
local db
local speedButton
local floatingButton
local movementBank
local movementDriver
local utilityButtons = {}
local pendingRefresh
local pendingFloatingReset
local onFlight
local reminderTimer
local FLOATING_BUTTON_SIZE = 36
local ICON_PATH = "Interface\\AddOns\\Speedster\\textures\\Speedster.tga"
local FALLBACK_ICON_PATH = "Interface\\Icons\\INV_Misc_QuestionMark"

local function trim(text)
	if type(text) ~= "string" then return "" end
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function isSpellKnownSafe(spellID)
	-- Forever can expose the modern API without reporting every learned
	-- form, so the legacy checks are merged in.
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
		local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID, bank)
		if ok and known then return true end
	end
	if IsSpellKnown then
		local ok, known = pcall(IsSpellKnown, spellID)
		if ok and known then return true end
	end
	if IsPlayerSpell then
		local ok, known = pcall(IsPlayerSpell, spellID)
		if ok and known then return true end
	end
	return false
end
ns.isSpellKnownSafe = isSpellKnownSafe

local function getSpellNameIfKnown(spellID)
	if not isSpellKnownSafe(spellID) then return end
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
	if not name then
		name = GetSpellInfo(spellID)
	end
	return name
end

-- The first of a class's movement spells this character knows.
function ns.getClassMove()
	local _, class = UnitClass("player")
	for _, move in ipairs(ns.Client.MOVES[class] or {}) do
		local name = getSpellNameIfKnown(move[1])
		if name then return name, move end
	end
end

-- Dash, or the talent that replaces it.
local function dashSpell()
	for _, spellID in ipairs(ns.Client.DASH) do
		local name = getSpellNameIfKnown(spellID)
		if name then return name, spellID end
	end
end

local function utilityActionFor(spec)
	for _, spellID in ipairs(spec.spellIDs) do
		local spellName = getSpellNameIfKnown(spellID)
		if spellName then
			local macro = "/cast "
			if spec.target then macro = macro.."["..spec.target.."] " end
			return spellName, macro..spellName, spellID
		end
	end
end

function ns.getUtilityActions(includeUnavailable)
	local actions = {}
	for _, spec in ipairs(utilityActions) do
		local spellName, macro, spellID = utilityActionFor(spec)
		if spellName or includeUnavailable then
			actions[#actions + 1] = {
				id = spec.id,
				label = spec.label,
				spellName = spellName,
				spellID = spellID or spec.spellIDs[1],
				macro = macro,
				warning = spec.warning,
				bindingCommand = "CLICK "..buttonName.."_"..spec.id..":LeftButton",
			}
		end
	end
	return actions
end

function ns.getUtilityActionIDs()
	local ids = {}
	for _, spec in ipairs(utilityActions) do
		ids[#ids + 1] = spec.id
	end
	return ids
end

function ns.getPrimaryBindingCommand()
	return bindingCommand
end

-- Macro form numbers are spellbook slots, not fixed druid form IDs.
local function catFormIndex(catName)
	if type(GetNumShapeshiftForms) ~= "function" or type(GetShapeshiftFormInfo) ~= "function" then return end
	for index = 1, GetNumShapeshiftForms() do
		local _, name, _, spellID, legacySpellID = GetShapeshiftFormInfo(index)
		if spellID == 768 or legacySpellID == 768 or (type(name) == "string" and name == catName) then
			return index
		end
	end
end

local function buildClassMacro(skipDash)
	if not db or not db.enabled then return "" end

	local _, classFile = UnitClass("player")
	if classFile == "DRUID" then
		local cat = getSpellNameIfKnown(768)
		local aquatic = getSpellNameIfKnown(1066)
		local travel = db.druid_use_travel and getSpellNameIfKnown(783) or nil
		local flight = db.druid_use_travel and (getSpellNameIfKnown(40120) or getSpellNameIfKnown(33943)) or nil

		local clauses = {}
		local dash = db.druid_dash_in_cat and cat and dashSpell() or nil
		local catIndex = dash and catFormIndex(cat)
		-- Each payload chooses one action. A secure shared bank selects the
		-- Dash attempt or ordinary forms before the protected click.
		if aquatic then clauses[#clauses + 1] = "[swimming]!"..aquatic end
		if catIndex and not skipDash then clauses[#clauses + 1] = "[form:"..catIndex..",noswimming]"..dash end
		if travel then
			if cat then clauses[#clauses + 1] = "[indoors]!"..cat end
			if flight or not ns.Client.retail then clauses[#clauses + 1] = "[flyable,nocombat]!"..(flight or travel) end
			clauses[#clauses + 1] = "!"..travel
		elseif cat then
			clauses[#clauses + 1] = "!"..cat
		end
		if #clauses > 0 then return "/cast "..table.concat(clauses, ";") end
	end

	if classFile == "SHAMAN" then
		local ghostWolf = db.shaman_use_ghost_wolf and getSpellNameIfKnown(2645) or nil
		if ghostWolf then return "/cast !"..ghostWolf end
		return ""
	end
	local name, move = ns.getClassMove()
	if name then return "/cast "..(move.target and "["..move.target.."] " or "")..(move.form and "!" or "")..name end

	return ""
end

function ns.hasEquippedStopwatch()
	if ns.Client.retail or type(GetInventoryItemID) ~= "function" then return false end
	for _, slot in ipairs(TRINKET_SLOTS) do
		local item = GetInventoryItemID("player", slot)
		if not (issecretvalue and issecretvalue(item)) and item == STOPWATCH_ID then return true end
	end
	return false
end

local function stopwatchReady()
	if not db or not db.enabled or not db.use_nifty_stopwatch or onFlight or InCombatLockdown() then return false end
	if not ns.hasEquippedStopwatch() then return false end
	local isUsable = C_Item and C_Item.IsUsableItem or IsUsableItem
	if isUsable then
		local usable = isUsable(STOPWATCH_ID)
		if (issecretvalue and issecretvalue(usable)) or usable ~= true then return false end
	end

	local cooldown = C_Item and C_Item.GetItemCooldown or GetItemCooldown
	if not cooldown then return false end
	local start, duration, enabled = cooldown(STOPWATCH_ID)
	if issecretvalue and (issecretvalue(start) or issecretvalue(duration) or issecretvalue(enabled)) then return false end
	if enabled ~= 1 and enabled ~= true then return false end
	return type(start) == "number" and type(duration) == "number"
		and (start == 0 or start + duration <= GetTime())
end

local function buildMacro(skipDash, useStopwatch)
	local classMacro = buildClassMacro(skipDash)
	local itemMacro = classMacro
	if useStopwatch then
		itemMacro = STOPWATCH_MACRO
		if classMacro ~= "" then itemMacro = itemMacro.."\n/stopmacro "..STOPWATCH_CONDITION.."\n"..classMacro end
	end
	local racialMacro = ""
	if not db or not db.enabled or not db.walk_on_air_while_falling or InCombatLockdown()
		or type(IsFalling) ~= "function" or not IsFalling() then
		return #itemMacro <= 255 and itemMacro or classMacro
	end
	local walkOnAir = getSpellNameIfKnown(1259416)
	if walkOnAir then
		-- A frozen combat payload skips the racial without rewriting protected attributes.
		racialMacro = "/cast [nocombat] !"..walkOnAir.."\n/stopmacro [nocombat]"
	end
	if #itemMacro + #racialMacro + 1 > 255 then itemMacro = classMacro end
	if racialMacro == "" then return itemMacro end
	return itemMacro ~= "" and racialMacro.."\n"..itemMacro or racialMacro
end

function ns.getMacro()
	local ready = stopwatchReady()
	local macro = buildMacro(false, ready and not movementBank)
	if ready and movementBank and SecureCmdOptionParse(movementBank:GetAttribute("stopwatch-condition")) == "yes"
		and not macro:find("/stopmacro [nocombat]", 1, true) then
		return STOPWATCH_MACRO
	end
	return macro
end

-- Selection runs after the ordinary PreClick refresh and before the protected
-- action. GetCVarBool/cooldown APIs are deliberately absent from this snippet.
local BANK_SELECT = [[
local useDown = self:GetAttribute("useOnKeyDown") and true or false
if (down and true or false) ~= useDown then return end
local macro = control:GetAttribute("dash-macro") or self:GetAttribute("macrotext") or ""
local ride = control:GetAttribute("ride-macro")
if ride then self:SetAttribute("macrotext", ride) return end
local suppressed = self:GetAttribute("speedster-floating") and button == "LeftButton" and IsShiftKeyDown()
local outOfCombat = SecureCmdOptionParse("[nocombat] yes; no") == "yes"
local racial = control:GetAttribute("falling-racial") and outOfCombat
local stopwatch = control:GetAttribute("stopwatch-ready") and SecureCmdOptionParse(control:GetAttribute("stopwatch-condition")) == "yes"
local eligible = control:GetAttribute("dash-enabled") and SecureCmdOptionParse(control:GetAttribute("cat-condition")) == "yes"
if stopwatch and not suppressed and not racial then
    macro = control:GetAttribute("stopwatch-macro")
elseif eligible and not suppressed and not racial then
    if control:GetAttribute("dash-spent") or (outOfCombat and not control:GetAttribute("dash-ready")) then
        macro = control:GetAttribute("forms-macro") or macro
    else
        control:SetAttribute("dash-spent", true)
    end
end
self:SetAttribute("macrotext", macro)
]]

local function dashReady(requireKnown)
	local _, dash = dashSpell()
	dash = dash or ns.Client.DASH[1]
	local start, duration, enabled
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, info = pcall(C_Spell.GetSpellCooldown, dash)
		if ok and type(info) == "table" then start, duration, enabled = info.startTime, info.duration, info.isEnabled end
	elseif type(GetSpellCooldown) == "function" then
		local ok
		ok, start, duration, enabled = pcall(GetSpellCooldown, dash)
		if not ok then start, duration, enabled = nil, nil, nil end
	end
	-- Unknown cooldown state permits one attempt, never a permanent block.
	if start == nil or duration == nil then return not requireKnown end
	if issecretvalue and (issecretvalue(start) or issecretvalue(duration) or issecretvalue(enabled)) then return not requireKnown end
	if enabled == false or enabled == 0 then return false end
	if type(start) ~= "number" or type(duration) ~= "number" then return not requireKnown end
	-- Dash has a long real cooldown; short reports here are the global cooldown.
	if start == 0 or duration <= 1.5 then return true end
	return type(GetTime) == "function" and start + duration <= GetTime()
end

local function dashReminderReady()
	if not db.druid_dash_in_cat or not GetShapeshiftForm then return false end
	local cat = getSpellNameIfKnown(768)
	local index = cat and catFormIndex(cat)
	if not index or GetShapeshiftForm() ~= index or not dashSpell() then return false end
	if movementBank and movementBank:GetAttribute("dash-enabled") and movementBank:GetAttribute("dash-spent")
		and SecureCmdOptionParse(movementBank:GetAttribute("cat-condition")) == "yes" then return false end
	return dashReady(true)
end

local function movementRemindersAllowed()
	return db and db.enabled and db.show_movement_reminders and not onFlight and not InCombatLockdown()
		and not (IsMounted and IsMounted()) and not (IsSwimming and IsSwimming())
		and not (IsFalling and IsFalling()) and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
end

local function movementReminderAvailability()
	if not movementRemindersAllowed() then return false, false end
	local moving
	if IsPlayerMoving then
		moving = IsPlayerMoving()
		moving = not (issecretvalue and issecretvalue(moving)) and moving == true
	elseif GetUnitSpeed then
		local speed = GetUnitSpeed("player")
		moving = type(speed) == "number" and not (issecretvalue and issecretvalue(speed)) and speed > 0
	end
	return not not (moving and stopwatchReady()), not not (moving and dashReminderReady())
end

function ns.prepareMovementReminderClick(key)
	if not movementRemindersAllowed() then return end
	if key == "stopwatch" and stopwatchReady() then return STOPWATCH_MACRO end
	if key ~= "dash" or not dashReminderReady() then return end

	local name = dashSpell()
	if not name then return end
	if movementBank and movementBank:GetAttribute("dash-enabled")
		and SecureCmdOptionParse(movementBank:GetAttribute("cat-condition")) == "yes" then
		movementBank:SetAttribute("dash-spent", true)
	end
	return "/cast [nocombat,noswimming,nomounted] "..name
end

local function refreshMovementReminders()
	if not db then return end
	ns.renderMovementReminders(movementReminderAvailability())
end

local function updateMovementReminders()
	if db.enabled and db.show_movement_reminders and C_Timer and C_Timer.NewTicker then
		if not reminderTimer then reminderTimer = C_Timer.NewTicker(0.25, refreshMovementReminders) end
	elseif reminderTimer then
		reminderTimer:Cancel()
		reminderTimer = nil
	end
	refreshMovementReminders()
end

local function attachMovementBank(button, floating)
	if not movementBank then return end
	button:SetAttribute("speedster-floating", floating == true)
	button:SetAttribute("pressAndHoldAction", false)
	-- A non-nil message is required for the secure wrapper's post-body to run.
	SecureHandlerWrapScript(button, "PreClick", movementBank, "return nil, true", BANK_SELECT)
end

local function refreshPrimaryMacro()
	if not speedButton or InCombatLockdown() then return end
	local useStopwatch = stopwatchReady()
	local macro = buildMacro(false, not movementBank and useStopwatch)
	-- While a press belongs to a mount, the buttons only leave a form.
	local ride = ns.Mounts.Payload()
	if not movementBank then
		macro = ride or macro
		if speedButton:GetAttribute("macrotext") ~= macro then speedButton:SetAttribute("macrotext", macro) end
		if floatingButton and floatingButton:GetAttribute("macrotext") ~= macro then floatingButton:SetAttribute("macrotext", macro) end
		return
	end
	movementBank:SetAttribute("ride-macro", ride)
	local _, class = UnitClass("player")
	local cat = class == "DRUID" and getSpellNameIfKnown(768)
	local index = cat and catFormIndex(cat)
	if type(index) ~= "number" then index = nil end
	local enabled = db.enabled and db.druid_dash_in_cat and db.druid_use_travel and type(index) == "number"
		and dashSpell() ~= nil and getSpellNameIfKnown(783) ~= nil
	local driver = index and ("[form:"..index.."] cat; other") or "other"
	if driver ~= movementDriver then
		if movementDriver then UnregisterStateDriver(movementBank, "cat") end
		movementBank:SetAttribute("dash-spent", false)
		RegisterStateDriver(movementBank, "cat", driver)
		movementDriver = driver
	end
	if movementBank:GetAttribute("dash-enabled") ~= (enabled == true) then movementBank:SetAttribute("dash-spent", false) end
	movementBank:SetAttribute("dash-enabled", enabled == true)
	movementBank:SetAttribute("cat-condition", index and ("[form:"..index..",noswimming,outdoors] yes; no") or "no")
	movementBank:SetAttribute("dash-ready", dashReady())
	movementBank:SetAttribute("stopwatch-ready", useStopwatch)
	local forms = buildMacro(true)
	local changed = movementBank:GetAttribute("dash-macro") ~= macro or movementBank:GetAttribute("forms-macro") ~= forms
	movementBank:SetAttribute("dash-macro", macro)
	movementBank:SetAttribute("forms-macro", forms)
	movementBank:SetAttribute("falling-racial", macro:find("/stopmacro [nocombat]", 1, true) ~= nil)
	local useDown = type(GetCVarBool) == "function" and GetCVarBool("ActionButtonUseKeyDown") == true
	for _, button in ipairs({ speedButton, floatingButton }) do
		if button:GetAttribute("useOnKeyDown") ~= useDown then button:SetAttribute("useOnKeyDown", useDown) end
		-- Initial/configuration payload only. The secure selector owns each
		-- actual press; an ordinary refresh never resets its shared phase.
		if changed or button:GetAttribute("macrotext") == "" then button:SetAttribute("macrotext", macro) end
	end
end

ns.refreshPrimaryMacro = refreshPrimaryMacro

local function preparePrimaryClick(self, button, down)
	-- Mounts decide on key down and act on key up, whichever edge the secure
	-- button uses.
	if not InCombatLockdown() then
		ns.Mounts.Begin(self == floatingButton, button, down)
		if movementBank then movementBank:SetAttribute("ride-macro", ns.Mounts.Payload()) end
	end
	if movementBank and not InCombatLockdown() then
		local useDown = type(GetCVarBool) == "function" and GetCVarBool("ActionButtonUseKeyDown") == true
		if self:GetAttribute("useOnKeyDown") ~= useDown then self:SetAttribute("useOnKeyDown", useDown) end
		if (down and true or false) ~= useDown then return end
	end
	refreshPrimaryMacro()
end

-- HookScript callbacks can run after a wrapped script returns. Put our refresh
-- in the actual saved handler, preserving the template's original handler.
local function installPrimaryPreparation(button, floating)
	local previous = button:GetScript("PreClick")
	button:SetScript("PreClick", function(self, inputButton, down, ...)
		if previous then previous(self, inputButton, down, ...) end
		preparePrimaryClick(self, inputButton, down)
	end)
	local after = button:GetScript("PostClick")
	button:SetScript("PostClick", function(self, inputButton, down, ...)
		if after then after(self, inputButton, down, ...) end
		if down then return end
		ns.Mounts.Finish()
		refreshPrimaryMacro()
	end)
	attachMovementBank(button, floating)
end

local function applyFloatingButtonPosition()
	if not floatingButton or not db then return end

	floatingButton:ClearAllPoints()
	if type(db.floating_button_point) == "table" and db.floating_button_point.point and db.floating_button_point.relativePoint then
		floatingButton:SetPoint(
			db.floating_button_point.point,
			UIParent,
			db.floating_button_point.relativePoint,
			db.floating_button_point.x or 0,
			db.floating_button_point.y or 0
		)
	else
		floatingButton:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
	end
end

local function saveFloatingButtonPosition()
	if not floatingButton or not db then return end
	local point, _, relativePoint, x, y = floatingButton:GetPoint(1)
	if not point or not relativePoint then return end
	db.floating_button_point = {
		point = point,
		relativePoint = relativePoint,
		x = x or 0,
		y = y or 0,
	}
end

function ns.resetFloatingButtonPosition()
	if not db then
		return false, "settings are not ready yet"
	end

	db.floating_button_point = nil
	if not floatingButton then
		return true
	end
	if InCombatLockdown() then
		pendingFloatingReset = true
		return false, SPELL_FAILED_AFFECTING_COMBAT
	end

	applyFloatingButtonPosition()
	return true
end

local FLOATING_SKIN = { id = "floating-button", name = "Floating button", size = FLOATING_BUTTON_SIZE, secure = true }

local function styleFloatingButton()
	ns.HammerCore.Masque.Outline(floatingButton, db.floating_button_outline, FLOATING_SKIN)
	local icon = floatingButton.icon
	icon:SetTexture(ICON_PATH)
	if not icon:GetTexture() then icon:SetTexture(FALLBACK_ICON_PATH) end
end

-- What right-clicking the floating button opens, as its tooltip says it.
ns.RIGHT_CLICKS = { WHEEL = "mount wheel", STABLE = "Stable", SETTINGS = "settings", MENU = "menu" }
function ns.openFromButton(what)
	local HC = ns.HammerCore
	if what == "STABLE" then HC.Settings:Show("Mounts", "Stable")
	elseif what == "SETTINGS" then HC.Minimap.OpenSettings()
	else HC.Minimap:OpenMenu(floatingButton) end
end

local function createFloatingButton()
	floatingButton = CreateFrame("Button", addon.."FloatingButton", UIParent,
		"SecureActionButtonTemplate,SecureHandlerBaseTemplate,BackdropTemplate")
	floatingButton:SetSize(FLOATING_BUTTON_SIZE, FLOATING_BUTTON_SIZE)
	floatingButton:SetMovable(true)
	floatingButton:SetClampedToScreen(true)
	floatingButton:EnableMouse(true)
	floatingButton:RegisterForClicks("AnyUp", "AnyDown")
	floatingButton:SetAttribute("type", "macro")
	floatingButton:SetAttribute("macrotext", "")
	floatingButton:SetAttribute("shift-type1", "")
	installPrimaryPreparation(floatingButton, true)
	floatingButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	local icon = floatingButton:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", 1, -1)
	icon:SetPoint("BOTTOMRIGHT", -1, 1)
	floatingButton.icon = icon

	floatingButton:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		if InCombatLockdown() or not IsShiftKeyDown() then return end
		self._isDragging = true
		self:StartMoving()
	end)
	floatingButton:SetScript("OnMouseUp", function(self)
		if not self._isDragging then return end
		self._isDragging = nil
		self:StopMovingOrSizing()
		saveFloatingButtonPosition()
	end)
	floatingButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Speedster")
		GameTooltip:AddLine("Left-click: use speed key", 0.85, 0.85, 0.85)
		local what = ns.db.floating_right_click
		if what ~= "WHEEL" or ns.db.mounts.enabled and #ns.Mounts.Collected() > 0 then
			GameTooltip:AddLine("Right-click: " .. ns.RIGHT_CLICKS[what], 0.85, 0.85, 0.85)
		end
		GameTooltip:AddLine("Shift + left-drag: move button", 0.85, 0.85, 0.85)
		GameTooltip:Show()
	end)
	floatingButton:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	applyFloatingButtonPosition()
end

-- True while Hide on flights is keeping a shown floating button out of
-- the way between takeoff and landing.
function ns.hiddenForFlight()
	return onFlight and db and db.hide_on_flights and db.show_floating_button and true or false
end

-- HammerCore's takeoff and landing callbacks. The button is secure, so a
-- change in combat waits for PLAYER_REGEN_ENABLED like any other refresh.
function ns.setOnFlight(flying)
	onFlight = flying and true or nil
	ns.refreshSpeedButton()
end

function ns.refreshSpeedButton()
	if not speedButton then return end
	updateMovementReminders()
	if InCombatLockdown() then
		pendingRefresh = true
		return
	end
	pendingRefresh = nil
	refreshPrimaryMacro()
	for _, spec in ipairs(utilityActions) do
		local utilityButton = utilityButtons[spec.id]
		if utilityButton then
			local _, utilityMacro = utilityActionFor(spec)
			utilityButton:SetAttribute("macrotext", utilityMacro or "")
		end
	end
	if floatingButton then
		styleFloatingButton()
		floatingButton:SetShown(db.show_floating_button and not ns.hiddenForFlight() or false)
	end
	if ns.refreshOptions then
		ns.refreshOptions()
	end
end

function ns.getBindingText()
	return ns.getActionBindingText(bindingCommand)
end

function ns.getActionBindingText(command)
	local key1, key2 = GetBindingKey(command)
	if key1 and key2 then
		return ("%s, %s"):format(GetBindingText(key1, "KEY_") or key1, GetBindingText(key2, "KEY_") or key2)
	elseif key1 then
		return GetBindingText(key1, "KEY_") or key1
	end
	return NOT_BOUND
end

function ns.bindActionKey(command, keyText)
	if InCombatLockdown() then
		return false, SPELL_FAILED_AFFECTING_COMBAT
	end

	local key = trim(keyText)
	if key == "" then
		key = "NUMPADMINUS"
	end
	key = key:upper()

	local oldAction = GetBindingAction(key)
	local oldKey = GetBindingKey(command)
	if oldAction ~= "" and oldAction ~= command then
		ns.HammerCore.Print(("'%s' replaced previous binding '%s'."):format(key, GetBindingName(oldAction) or oldAction))
	end

	if not SetBinding(key, command) then
		return false, "failed to set binding"
	end

	if oldKey and oldKey ~= key then
		SetBinding(oldKey, nil)
	end

	SaveBindings(GetCurrentBindingSet())
	if ns.refreshOptions then
		ns.refreshOptions()
	end
	return true, key
end

-- Clears every key bound to command.
function ns.unbindAction(command)
	if InCombatLockdown() then
		return false, SPELL_FAILED_AFFECTING_COMBAT
	end
	local cleared = false
	local key = GetBindingKey(command)
	while key do
		if not SetBinding(key, nil) then return false, "failed to remove binding" end
		cleared = true
		local nextKey = GetBindingKey(command)
		if nextKey == key then return false, "failed to remove binding" end
		key = nextKey
	end
	if cleared then
		SaveBindings(GetCurrentBindingSet())
		if ns.refreshOptions then ns.refreshOptions() end
	end
	return true
end

function ns.bindKey(keyText)
	return ns.bindActionKey(bindingCommand, keyText)
end

-- Settings, commands, chat, the minimap button and the startup message come
-- from HammerCore (Libs/HammerCore); see Setup.lua.

core:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local addonName = ...
		if addonName ~= addon then return end

		ns.dbWasFresh = type(SpeedsterDB) ~= "table"
		if type(SpeedsterDB) ~= "table" then
			SpeedsterDB = nil
		end

		SpeedsterDB = SpeedsterDB or {
			enabled = true,
			druid_use_travel = true,
			shaman_use_ghost_wolf = true,
			show_floating_button = false,
		}
		db = SpeedsterDB
		ns.db = db
		if db.show_floating_button == nil then
			db.show_floating_button = false
		end
		-- Flight-master form cancelling was Retail-only and is gone.
		db.cancel_form_on_taxi = nil
		if db.shaman_use_ghost_wolf == nil then
			db.shaman_use_ghost_wolf = true
		end
		ns.Mounts.InitDB(db)
		if type(db.druid_dash_in_cat) ~= "boolean" then db.druid_dash_in_cat = true end
		if type(db.use_nifty_stopwatch) ~= "boolean" then db.use_nifty_stopwatch = false end
		if type(db.show_movement_reminders) ~= "boolean" then db.show_movement_reminders = false end
		if type(db.show_movement_reminder_handle) ~= "boolean" then db.show_movement_reminder_handle = true end
		if type(db.movement_reminder_size) ~= "number" or not (db.movement_reminder_size >= 24 and db.movement_reminder_size <= 64) then
			db.movement_reminder_size = 40
		end
		-- The 1.5.0 development Masque checkbox became the outline dropdown.
		if type(db.floating_button_outline) ~= "string" then
			db.floating_button_outline = db.masque_floating_button and "MASQUE" or "DEFAULT"
		end
		db.masque_floating_button = nil
		-- So did the reminders' own checkbox, in 1.7.0.
		if type(db.movement_reminder_style) ~= "string" then
			db.movement_reminder_style = db.masque_movement_reminders and "MASQUE" or "DEFAULT"
		end
		db.masque_movement_reminders = nil
		if not ns.RIGHT_CLICKS[db.floating_right_click] then db.floating_right_click = "WHEEL" end
		if type(db.hide_on_flights) ~= "boolean" then
			db.hide_on_flights = true
		end
		if type(db.walk_on_air_while_falling) ~= "boolean" then
			db.walk_on_air_while_falling = false
		end

		if select(2, UnitClass("player")) == "DRUID" and type(SecureHandlerWrapScript) == "function" and type(RegisterStateDriver) == "function" and type(UnregisterStateDriver) == "function" then
			movementBank = CreateFrame("Frame", addon.."MovementBank", UIParent, "SecureHandlerStateTemplate")
			movementBank:SetAttribute("dash-spent", false)
			movementBank:SetAttribute("stopwatch-condition", STOPWATCH_CONDITION.." yes; no")
			movementBank:SetAttribute("stopwatch-macro", STOPWATCH_MACRO)
			movementBank:SetAttribute("_onstate-cat", [[if newstate ~= "cat" then self:SetAttribute("dash-spent", false) end]])
		end
		ns.movementBank = movementBank
		speedButton = CreateFrame("Button", buttonName, UIParent, "SecureActionButtonTemplate")
		speedButton:RegisterForClicks("AnyUp", "AnyDown")
		speedButton:SetAttribute("type", "macro")
		speedButton:SetAttribute("macrotext", "")
		installPrimaryPreparation(speedButton, false)
		speedButton:Hide()
		for _, spec in ipairs(utilityActions) do
			local utilityButton = CreateFrame("Button", buttonName.."_"..spec.id, UIParent, "SecureActionButtonTemplate")
			utilityButton:RegisterForClicks("AnyUp", "AnyDown")
			utilityButton:SetAttribute("type", "macro")
			utilityButton:SetAttribute("macrotext", "")
			utilityButton:Hide()
			utilityButtons[spec.id] = utilityButton
			_G["BINDING_NAME_CLICK "..buttonName.."_"..spec.id..":LeftButton"] = spec.label
		end
		createFloatingButton()
		ns.HammerCore:Start()

		_G["BINDING_HEADER_SPEEDSTER"] = "Speedster"
		_G["BINDING_NAME_"..bindingCommand] = "Use speed key"

		ns.refreshSpeedButton()
	elseif event == "PLAYER_REGEN_DISABLED" then
		refreshMovementReminders()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pendingFloatingReset then
			pendingFloatingReset = nil
			applyFloatingButtonPosition()
		end
		if pendingRefresh then
			ns.refreshSpeedButton()
		else
			refreshMovementReminders()
		end
	elseif event == "CVAR_UPDATE" then
		local name = ...
		if type(name) == "string" and name:lower():gsub("_", "") == "actionbuttonusekeydown" then ns.refreshSpeedButton() end
	elseif event == "UPDATE_BINDINGS" then
		if ns.db and ns.RefreshSpeedKeyStatus then ns.RefreshSpeedKeyStatus() end
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		ns.refreshSpeedButton()
		if InCombatLockdown() and ns.refreshOptions then ns.refreshOptions() end
	elseif event == "UPDATE_SHAPESHIFT_FORMS"
	or event == "SPELLS_CHANGED"
	or event == "LEARNED_SPELL_IN_TAB"
	or event == "LEARNED_SPELL_IN_SPELLBOOK" then
		ns.refreshSpeedButton()
	end
end)

core:RegisterEvent("ADDON_LOADED")
core:RegisterEvent("PLAYER_REGEN_ENABLED")
core:RegisterEvent("PLAYER_REGEN_DISABLED")
core:RegisterEvent("SPELLS_CHANGED")
core:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
core:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
core:RegisterEvent("UPDATE_BINDINGS")
core:RegisterEvent("CVAR_UPDATE")
for _, eventName in ipairs({
	"LEARNED_SPELL_IN_TAB",
	"LEARNED_SPELL_IN_SPELLBOOK",
}) do
	pcall(core.RegisterEvent, core, eventName)
end
