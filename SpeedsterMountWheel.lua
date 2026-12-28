local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The mount wheel (hold the speed key) and the small card shown when
-- Speedster picks for you somewhere new.
local W, Card = {}, {}
ns.MountWheel, ns.MountCard = W, Card

local ART = "Interface\\AddOns\\Speedster\\textures\\"
local STAR, DICE = 12, 13          -- cells in the emblem sheet, 4 x 4
local HUB = 70                     -- inside this the pointer picks nothing
local RING_R, RING_OUT = 112, 150  -- families
local FAN_R, FAN_OUT = 192, 230    -- the open family's mounts
local FAN_STEP = math.rad(14.5)
local FULL = math.pi * 2
local FEW = 8                      -- up to this many mounts skip the families
local SCOPE_ORDER = { "once", "zone", "group", "all" }
local SCOPE_NAMES = { once = "Just now", zone = "This zone", group = "In a group", all = "Everywhere" }
local SCOPE_HINTS = {
	once = "Ride it this time only.",
	zone = "Ride it whenever you're in this zone.",
	group = "Ride it whenever you're in a group, whatever the zone.",
	all = "Ride it wherever nothing else is remembered.",
}

local frame, hub, hit, nameText, reasonText, practiceText
local chips, ringNodes, fanNodes = {}, {}, {}
local entries, openFamily, fanFrom, selected, held, openedStill, openedAt, shownModel, spin

local function emblem(texture, cell)
	texture:SetTexture(ART .. "MountEmblems")
	local column, row = (cell - 1) % 4, math.floor((cell - 1) / 4)
	texture:SetTexCoord(column / 4, (column + 1) / 4, row / 4, (row + 1) / 4)
end

-- Shortest signed way round from one angle to another.
local function turn(from, to)
	return (to - from + math.pi) % FULL - math.pi
end

local function createNode(parent, size, level)
	local node = CreateFrame("Frame", nil, parent)
	node:SetSize(size, size)
	node:SetFrameLevel(level)
	node.size, node.grow = size, 0
	node.glow = node:CreateTexture(nil, "BACKGROUND")
	node.glow:SetTexture(ART .. "MountGlow")
	node.glow:SetBlendMode("ADD")
	node.glow:SetPoint("CENTER")
	node.glow:SetSize(size * 2, size * 2)
	node.icon = node:CreateTexture(nil, "ARTWORK")
	node.icon:SetPoint("TOPLEFT", 3, -3)
	node.icon:SetPoint("BOTTOMRIGHT", -3, 3)
	node.mask = node:CreateMaskTexture()
	node.mask:SetTexture(T.Media("Circle"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	node.mask:SetAllPoints(node.icon)
	node.border = node:CreateTexture(nil, "OVERLAY")
	node.border:SetTexture(ART .. "MountIconRing")
	node.border:SetAllPoints(node)
	node.emblem = node:CreateTexture(nil, "ARTWORK")
	node.emblem:SetPoint("CENTER")
	node.emblem:SetSize(size * 1.25, size * 1.25)
	node.star = node:CreateTexture(nil, "OVERLAY", nil, 2)
	emblem(node.star, STAR)
	node.star:SetSize(16, 16)
	node.star:SetPoint("TOPRIGHT", 3, 3)
	return node
end

local function setNode(node, entry)
	node.entry, node.grow = entry, 0
	local mount = entry.kind == "mount" and entry.mount
	node.icon:SetShown(mount and true or false)
	node.border:SetShown(mount and true or false)
	node.emblem:SetShown(not mount)
	node.star:SetShown(mount and M.IsFavourite(mount) or false)
	if mount then
		node.icon:SetTexture(mount.icon)
		if not node.masked then node.masked = true; node.icon:AddMaskTexture(node.mask) end
	else
		emblem(node.emblem, entry.emblem)
	end
	node:Show()
end

local function saveScope(scope)
	M.cfg().scope = scope
	for key, chip in pairs(chips) do
		local on = key == scope
		T.Surface(chip, on and "menuActive" or "menu", on and "accent" or "edge")
		T.Text(chip.label, on and "accent" or "text")
	end
end

local function cycleScope(delta)
	for index, scope in ipairs(SCOPE_ORDER) do
		if scope == M.cfg().scope then
			return saveScope(SCOPE_ORDER[(index - 1 - delta) % #SCOPE_ORDER + 1])
		end
	end
end

local function commit()
	local entry = selected
	W.Close()
	if entry then M.Choose(entry.choice, M.cfg().scope) end
end

local function build()
	frame = CreateFrame("Frame", "SpeedsterMountWheel", UIParent)
	frame:SetSize(FAN_OUT * 2, FAN_OUT * 2)
	frame:SetFrameStrata("FULLSCREEN") -- above the settings window, for Try the wheel
	frame:Hide()
	local base = frame:GetFrameLevel()

	local dark = frame:CreateTexture(nil, "BACKGROUND")
	dark:SetTexture(T.Media("Circle"))
	dark:SetVertexColor(0.05, 0.045, 0.04, 0.88)
	dark:SetSize(RING_OUT * 1.86, RING_OUT * 1.86)
	dark:SetPoint("CENTER")

	-- The mount itself, drawn by the game. The ring hides the square corners.
	hub = CreateFrame("PlayerModel", nil, frame)
	hub:SetSize(HUB * 2, HUB * 2)
	hub:SetPoint("CENTER")
	hub:SetFrameLevel(base + 1)
	hub:EnableMouse(false)
	frame.hubEmblem = frame:CreateTexture(nil, "ARTWORK")
	frame.hubEmblem:SetSize(110, 110)
	frame.hubEmblem:SetPoint("CENTER")

	local band = CreateFrame("Frame", nil, frame)
	band:SetAllPoints()
	band:SetFrameLevel(base + 2)
	local ring = band:CreateTexture(nil, "BACKGROUND")
	ring:SetTexture(ART .. "MountRing")
	ring:SetSize(RING_OUT * 2, RING_OUT * 2)
	ring:SetPoint("CENTER")
	frame.pointer = band:CreateTexture(nil, "ARTWORK")
	frame.pointer:SetTexture(ART .. "MountPointer")
	frame.pointer:SetBlendMode("ADD")
	frame.pointer:SetSize(RING_OUT * 2, RING_OUT * 2)
	frame.pointer:SetPoint("CENTER")
	frame.band = band

	-- One button covers the wheel; the angle decides what was clicked.
	-- Druids and shamans leave their form with the same click, which only a
	-- secure button may do, so for them the wheel never shows in combat.
	local _, class = UnitClass("player")
	local shifts = class == "DRUID" or class == "SHAMAN"
	hit = CreateFrame("Button", nil, frame, shifts and "SecureActionButtonTemplate" or nil)
	hit:SetAllPoints()
	hit:SetFrameLevel(base + 20)
	hit:RegisterForClicks("AnyUp")
	if shifts then
		hit:SetAttribute("useOnKeyDown", false)
		hit:SetAttribute("type1", "macro")
		hit:SetAttribute("macrotext1", "/cancelform")
	end
	hit:SetScript("PostClick", function(_, button)
		if button == "LeftButton" and selected then commit() else W.Close() end
	end)
	hit:EnableMouseWheel(true)
	hit:SetScript("OnMouseWheel", function(_, delta) cycleScope(delta) end)

	local plate = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	plate:SetSize(372, 88)
	plate:SetPoint("TOP", frame, "BOTTOM", 0, -2)
	plate:SetFrameLevel(base + 21)
	T.Surface(plate, "outer", "menuEdge")
	plate:EnableMouse(true)
	nameText = UI.FontString(plate, "GameFontNormalLarge", "accent")
	nameText:SetPoint("TOP", 0, -8)
	reasonText = UI.FontString(plate, "GameFontHighlightSmall", "muted")
	reasonText:SetPoint("TOP", nameText, "BOTTOM", 0, -3)
	practiceText = UI.FontString(frame, "GameFontHighlightSmall", "accent")
	practiceText:SetPoint("TOP", plate, "BOTTOM", 0, -6)
	practiceText:SetText("Practice: nothing is ridden or saved")
	for index, scope in ipairs(SCOPE_ORDER) do
		local chip = CreateFrame("Button", nil, plate, "BackdropTemplate")
		chip:SetSize(86, 24)
		chip:SetPoint("BOTTOMLEFT", 9 + (index - 1) * 90, 9)
		chip.label = UI.FontString(chip, "GameFontHighlightSmall")
		chip.label:SetPoint("CENTER")
		chip.label:SetText(SCOPE_NAMES[scope])
		UI.AttachHint(chip, SCOPE_NAMES[scope], SCOPE_HINTS[scope] .. " Scroll on the wheel to switch.")
		chip:SetScript("OnClick", function() saveScope(scope) end)
		chips[scope] = chip
	end

	frame:SetScript("OnUpdate", function(_, elapsed) W.Update(elapsed) end)
	frame:SetScript("OnHide", function()
		held, selected, openFamily = false, nil, nil
	end)
	frame:RegisterEvent("PLAYER_STARTED_MOVING")
	frame:SetScript("OnEvent", function()
		if frame:IsShown() and openedStill and not InCombatLockdown() then W.Close() end
	end)
	UISpecialFrames[#UISpecialFrames + 1] = "SpeedsterMountWheel"
end

-- Inner ring: random favourite, then families in a fixed order so each keeps
-- its place, then random. A few mounts sit on the ring themselves.
local function gather()
	local list = M.Usable()
	local ranked = M.Rank(list)
	local groups, out = {}, {}
	for _, mount in ipairs(list) do
		groups[mount.family] = groups[mount.family] or {}
		table.insert(groups[mount.family], mount)
	end
	if M.HasFavourites(list) then
		out[1] = { kind = "random", choice = M.FAVOURITE, emblem = STAR, name = "Random favourite", reason = "Any of your favourites" }
	end
	for _, family in ipairs(M.families) do
		local mounts = groups[family.id]
		if mounts and (#list <= FEW or #mounts == 1) then
			for _, mount in ipairs(mounts) do
				out[#out + 1] = { kind = "mount", mount = mount, choice = mount.id, name = mount.name }
			end
		elseif mounts then
			local best
			for _, mount in ipairs(ranked) do
				if mount.family == family.id then best = mount; break end
			end
			out[#out + 1] = { kind = "family", mounts = mounts, mount = best, choice = best.id,
				emblem = family.emblem, name = family.name, reason = best.name }
		end
	end
	out[#out + 1] = { kind = "random", choice = M.RANDOM, emblem = DICE, name = "Random", reason = "Any mount you can ride" }
	for index, entry in ipairs(out) do entry.angle = (index - 1) * FULL / #out end
	return out, ranked[1]
end

local function openFan(entry)
	if openFamily == entry then return end
	openFamily, fanFrom = entry, GetTime()
	local mounts = entry and entry.mounts or {}
	local step = math.min(FAN_STEP, FULL / math.max(1, #mounts))
	for index, mount in ipairs(mounts) do
		if not fanNodes[index] then fanNodes[index] = createNode(frame, 42, frame:GetFrameLevel() + 6) end
		setNode(fanNodes[index], { kind = "mount", mount = mount, choice = mount.id, name = mount.name,
			angle = entry.angle + (index - (#mounts + 1) / 2) * step, reach = step * 0.6 })
	end
	for index = #mounts + 1, #fanNodes do fanNodes[index]:Hide(); fanNodes[index].entry = nil end
end

local function ringEntryAt(angle)
	local best, gap
	for _, entry in ipairs(entries) do
		local distance = math.abs(turn(entry.angle, angle))
		if not gap or distance < gap then best, gap = entry, distance end
	end
	return best
end

-- What the pointer is on, from its distance and clockwise angle.
function W.Point(distance, angle)
	if distance < HUB or distance > FAN_OUT then selected = nil; return end
	if distance > RING_OUT and openFamily then
		local best, gap
		for _, node in ipairs(fanNodes) do
			local entry = node.entry
			local away = entry and math.abs(turn(entry.angle, angle))
			if away and away <= entry.reach and (not gap or away < gap) then best, gap = entry, away end
		end
		if best then selected = best; return end
	end
	selected = ringEntryAt(angle)
	openFan(selected.kind == "family" and selected or nil)
end

local function showModel(entry)
	local mount = entry and entry.mount or (not entry and frame.suggestion) or nil
	local key = mount and mount.display or (entry and entry.emblem) or 0
	if key == shownModel then return end
	shownModel = key
	local drawn = mount and mount.display and true or false
	hub:SetShown(drawn)
	frame.hubEmblem:SetShown(not drawn)
	if drawn then
		hub:ClearModel()
		hub:SetDisplayInfo(mount.display)
		hub:SetPortraitZoom(0)
		hub:SetCamDistanceScale(1.15)
	else
		emblem(frame.hubEmblem, entry and entry.emblem or 11)
	end
end

local function place(node, radius, grown, alpha)
	local entry = node.entry
	node:ClearAllPoints()
	node:SetPoint("CENTER", frame, "CENTER", math.sin(entry.angle) * radius, math.cos(entry.angle) * radius)
	node.grow = node.grow + ((entry == selected and 1 or 0) - node.grow) * grown
	local size = node.size * (1 + 0.28 * node.grow)
	node:SetSize(size, size)
	node.emblem:SetSize(size * 1.25, size * 1.25)
	node.glow:SetAlpha(node.grow * 0.9)
	node:SetAlpha(alpha)
end

local function ease(from, length)
	local t = math.min(1, math.max(0, (GetTime() - from) / length))
	return 1 - (1 - t) ^ 3
end

function W.Update(elapsed)
	local x, y = GetCursorPosition()
	local cx, cy = frame:GetCenter()
	if x and cx and not (issecretvalue and (issecretvalue(x) or issecretvalue(cx))) then
		local scale = frame:GetEffectiveScale()
		local dx, dy = x / scale - cx, y / scale - cy
		W.Point(math.sqrt(dx * dx + dy * dy), math.atan2(dx, dy) % FULL)
	end
	local out, grown = ease(openedAt, 0.18), math.min(1, elapsed * 16)
	for _, node in ipairs(ringNodes) do
		if node.entry then place(node, RING_R * (0.45 + 0.55 * out), grown, out) end
	end
	local fan = openFamily and ease(fanFrom, 0.16) or 0
	for _, node in ipairs(fanNodes) do
		if node.entry then place(node, RING_R + (FAN_R - RING_R) * fan, grown, fan) end
	end
	frame.pointer:SetShown(selected ~= nil)
	if selected then frame.pointer:SetRotation(-selected.angle) end
	spin = (spin + elapsed * 0.7) % FULL
	hub:SetRotation(spin)
	W.Describe()
end

function W.Describe()
	showModel(selected)
	if selected then
		nameText:SetText(selected.name)
		reasonText:SetText(selected.reason or M.Reason(selected.mount))
	else
		nameText:SetText("Which mount?")
		reasonText:SetText(held and "Point and let go" or "Point and click, right-click to close")
	end
end

function W.IsOpen() return frame ~= nil and frame:IsShown() end

function W.Open(fromKey)
	if InCombatLockdown() then return false end
	if #M.Usable() == 0 then
		HC.Print("no mount you can ride here.")
		return false
	end
	if not frame then build() end
	ns.MountCard.Hide()
	entries, frame.suggestion = gather()
	selected, shownModel, openedAt, spin = nil, nil, GetTime(), 0.6
	held, openedStill = fromKey and true or false, not M.Moving()
	openFamily = false
	openFan(nil)
	for index, entry in ipairs(entries) do
		if not ringNodes[index] then ringNodes[index] = createNode(frame.band, 44, frame:GetFrameLevel() + 5) end
		setNode(ringNodes[index], entry)
	end
	for index = #entries + 1, #ringNodes do ringNodes[index]:Hide(); ringNodes[index].entry = nil end
	practiceText:SetShown(M.InPractice())
	saveScope(M.cfg().scope)

	local scale = M.cfg().wheel_scale
	frame:SetScale(scale)
	local width, height = UIParent:GetWidth() / scale, UIParent:GetHeight() / scale
	local x, y = width / 2, height / 2
	if M.cfg().wheel_at == "CURSOR" then
		local cursorX, cursorY = GetCursorPosition()
		local ui = UIParent:GetEffectiveScale() * scale
		x, y = cursorX / ui, cursorY / ui
	end
	-- Keep all of it on screen, name plate included.
	x = math.max(FAN_OUT, math.min(width - FAN_OUT, x))
	y = math.max(FAN_OUT + 112, math.min(height - FAN_OUT, y))
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
	frame:Show()
	W.Update(0)
	return true
end

function W.Close()
	if frame and frame:IsShown() then frame:Hide() end
end

-- The speed key came up. Letting go in the middle of a hold leaves the wheel
-- open for the mouse; a second press there closes it.
function W.Release(wasHold)
	if not W.IsOpen() then return end
	if selected then commit()
	elseif wasHold and held then held = false; W.Describe()
	else W.Close() end
end

function W.Selected() return selected end
function W.Entries() return entries end

-- The card ---------------------------------------------------------------

local card, pips, hideAt
pips = {}

local function saveCardPoint()
	local point, _, relative, x, y = card:GetPoint(1)
	if point then M.cfg().card_point = { point, relative, x or 0, y or 0 } end
end

local function placeCard()
	local at = M.cfg().card_point
	card:ClearAllPoints()
	if type(at) == "table" and at[1] then card:SetPoint(at[1], UIParent, at[2], at[3], at[4])
	else card:SetPoint("CENTER", UIParent, "CENTER", 0, -210) end
end

function Card.ResetPosition()
	if M.cfg() then M.cfg().card_point = nil end
	if card then placeCard() end
end

local function buildCard()
	card = CreateFrame("Frame", "SpeedsterMountCard", UIParent, "BackdropTemplate")
	card:SetSize(330, 58)
	card:SetFrameStrata("MEDIUM")
	card:SetClampedToScreen(true)
	card:SetMovable(true)
	card:EnableMouse(true)
	card:RegisterForDrag("LeftButton")
	card:SetScript("OnDragStart", card.StartMoving)
	card:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); saveCardPoint() end)
	T.Surface(card, "outer", "menuEdge")
	card.icon = card:CreateTexture(nil, "ARTWORK")
	card.icon:SetSize(38, 38)
	card.icon:SetPoint("LEFT", 10, 0)
	card.title = UI.FontString(card, "GameFontNormal", "accent")
	card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -2)
	card.title:SetWidth(134)
	card.title:SetJustifyH("LEFT")
	card.title:SetWordWrap(false)
	card.sub = UI.FontString(card, "GameFontHighlightSmall", "muted")
	card.sub:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 10, 3)
	card.sub:SetWidth(134)
	card.sub:SetJustifyH("LEFT")
	card.sub:SetWordWrap(false)
	card.keep = UI.Button(card, 60, 24)
	card.keep:SetPoint("RIGHT", -72, 0)
	card.keep:SetText("Keep")
	card.change = UI.Button(card, 60, 24)
	card.change:SetPoint("RIGHT", -8, 0)
	card.change:SetText("Change")
	-- The dots are tiny, so the hover area is a little bigger than they are.
	card.learning = CreateFrame("Frame", nil, card)
	card.learning:SetPoint("BOTTOMLEFT", 52, 0)
	card.learning:SetHeight(15)
	card.learning:EnableMouse(true)
	UI.AttachHint(card.learning, "Learning", function()
		local n, after = card.rides or 0, M.cfg().learn_after
		local place, left = M.ZoneName((M.Zone())), math.max(1, after - n)
		return ("%d of %d rides in a row. Ride %s %s in %s and Speedster remembers it there."):format(
			n, after, card.mount.name, left == 1 and "once more" or left .. " more times", place)
	end)
	UI.AttachHint(card.keep, "Keep", function() return "Always ride this in " .. M.ZoneName((M.Zone())) .. "." end)
	UI.AttachHint(card.change, "Change", "Open the mount wheel. Holding the speed key does the same.")
	card.keep:SetScript("OnClick", function()
		local key = M.ScopeKey("zone")
		if key then M.SetRule(key, card.mount.id) end
		card.sub:SetText("Remembered")
		for _, pip in ipairs(pips) do pip:Hide() end
		card.learning:Hide()
		card.keep:Hide()
		hideAt = GetTime() + 1.5
	end)
	card.change:SetScript("OnClick", function() W.Open(false) end)
	card:SetScript("OnUpdate", function(self, elapsed) Card.Update(self, elapsed) end)
	placeCard()
end

-- Names vary a lot in length, so the card widens to fit rather than cutting
-- them off beside the buttons.
local function fitCard()
	local wide = 134
	for _, text in ipairs({ card.title, card.sub }) do
		text:SetWidth(0)
		wide = math.max(wide, math.ceil(text:GetStringWidth() or 0) + 2)
	end
	wide = math.min(wide, 340)
	card.title:SetWidth(wide)
	card.sub:SetWidth(wide)
	-- 58 for the icon, 144 for the buttons and the gap before them.
	card:SetWidth(58 + wide + 144)
end

-- Dots under the card fill up as Speedster gets closer to remembering.
local function showPips()
	local after = M.cfg().learn_after
	local key = M.ScopeKey("zone")
	local streak = key and M.data().streaks[key]
	local n = streak and streak.id == card.mount.id and streak.n or 0
	local learning = M.cfg().new_place == "LEARNED"
	card.rides = n
	card.learning:SetWidth(math.max(1, after) * 10 + 8)
	card.learning:SetShown(learning and after > 0)
	for index = 1, math.max(#pips, after) do
		if not pips[index] then
			pips[index] = card:CreateTexture(nil, "OVERLAY")
			pips[index]:SetTexture(T.Media("Circle"))
			pips[index]:SetSize(6, 6)
			pips[index]:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 58 + (index - 1) * 10, 4)
		end
		pips[index]:SetShown(learning and index <= after)
		pips[index]:SetVertexColor(T.Unpack(index <= n and "accent" or "edge"))
	end
end

function Card.Update(self)
	local left = hideAt - GetTime()
	if self:IsMouseOver() then
		hideAt = math.max(hideAt, GetTime() + 2)
		left = 2
	end
	if left <= 0 then self:Hide() else self:SetAlpha(math.min(1, left / 0.4)) end
end

function Card.Show(mount)
	if not card then buildCard() end
	card.mount = mount
	card.icon:SetTexture(mount.icon)
	card.title:SetText(mount.name)
	card.sub:SetText(M.ZoneName((M.Zone())))
	fitCard()
	card.keep:Show()
	showPips()
	-- Up through the cast, then for the full time once mounted.
	hideAt = GetTime() + M.cfg().card_seconds + (M.InPractice() and 0 or 3)
	card:SetAlpha(1)
	card:Show()
end

function Card.Mounted()
	if not card or not card:IsShown() then return end
	hideAt = GetTime() + M.cfg().card_seconds
	showPips()
end

function Card.Hide() if card then card:Hide() end end
function Card.IsShown() return card ~= nil and card:IsShown() end
