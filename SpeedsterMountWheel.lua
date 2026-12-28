local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The mount wheel (hold the speed key) and the small card shown when
-- Speedster picks for you somewhere new.
local W, Card = {}, {}
ns.MountWheel, ns.MountCard = W, Card

local ART = "Interface\\AddOns\\Speedster\\textures\\"
local STAR, DICE, LUCK = 12, 13, 14 -- cells in the emblem sheet, 4 x 4
local HUB = 70                     -- inside this the pointer picks nothing
local RING_R, RING_OUT = 112, 150  -- families
local FAN_R, FAN_OUT = 192, 230    -- the open family's mounts
local FAN_STEP = math.rad(14.5)
local FULL = math.pi * 2
local TIP_WIDTH = 244
local FOOT = 50                    -- the remember strip along its bottom
local FEW = 8                      -- up to this many mounts skip the families
local SCOPE_ORDER = { "once", "zone", "group", "all" }
local SCOPE_NAMES = {
	once = "Just this once", zone = "Always in this zone",
	group = "Always in groups", all = "Everywhere else",
}
local SCROLL = "Scroll for options"

-- What each of those does, in the zone you're standing in.
local function scopeWhy(scope)
	if scope == "zone" then
		local zone = M.Zone()
		return zone and ("In %s, from now on"):format(M.ZoneName(zone)) or "Nowhere to remember it here"
	end
	return scope == "group" and "In any party or raid, whatever the zone"
		or scope == "all" and "Where no zone or group mount is set" or "Ride it now, change nothing else"
end

local frame, model, tip, hit, idle, closeButton, cogButton, hovered
local scopeRows, ringNodes, fanNodes = {}, {}, {}
local entries, openFamily, fanFrom, selected, held, openedStill, openedAt, shownModel, spin

local function emblem(texture, cell)
	texture:SetTexture(ART .. "MountEmblems")
	local column, row = (cell - 1) % 4, math.floor((cell - 1) / 4)
	texture:SetTexCoord(column / 4, (column + 1) / 4, row / 4, (row + 1) / 4)
end

-- The leather and gold of the wheel as a panel of any size: nine pieces of one
-- texture, so the trim and corner studs never stretch.
local function plaque(parent)
	local corner, u, v = 24, 48 / 512, 48 / 256
	local across = { { 0, u }, { u, 1 - u }, { 1 - u, 1 } }
	local down = { { 0, v }, { v, 1 - v }, { 1 - v, 1 } }
	for column, x in ipairs(across) do
		for row, y in ipairs(down) do
			local piece = parent:CreateTexture(nil, "BACKGROUND")
			piece:SetTexture(ART .. "MountPlaque")
			piece:SetTexCoord(x[1], x[2], y[1], y[2])
			local left, right = column == 3 and "RIGHT" or "LEFT", column == 1 and "LEFT" or "RIGHT"
			local top, bottom = row == 3 and "BOTTOM" or "TOP", row == 1 and "TOP" or "BOTTOM"
			piece:SetPoint("TOPLEFT", parent, top .. left,
				column == 1 and 0 or column == 2 and corner or -corner, row == 1 and 0 or row == 2 and -corner or corner)
			piece:SetPoint("BOTTOMRIGHT", parent, bottom .. right,
				column == 1 and corner or column == 2 and -corner or 0, row == 1 and -corner or row == 2 and corner or 0)
		end
	end
end

local familyEmblem = {}
for _, family in ipairs(M.families) do familyEmblem[family.id] = family.emblem end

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
	node.icon:SetShown(not entry.emblem)
	node.border:SetShown(not entry.emblem)
	node.emblem:SetShown(entry.emblem ~= nil)
	node.star:SetShown(mount and M.IsFavourite(mount) or false)
	if not entry.emblem then
		node.icon:SetTexture(mount.icon)
		if not node.masked then node.masked = true; node.icon:AddMaskTexture(node.mask) end
	else
		emblem(node.emblem, entry.emblem)
	end
	node:Show()
end

-- What letting go will remember, with a dot for each choice. The note and the
-- middle of the wheel each have one, and only one of them shows at a time.
local function createScopeRow(parent)
	local row = CreateFrame("Frame", nil, parent)
	row.text = UI.FontString(row, "GameFontHighlightSmall", "accent")
	row.why = UI.FontString(row, "GameFontHighlightSmall", "text")
	row.scroll = UI.FontString(row, "GameFontHighlightSmall", "muted")
	row.scroll:SetText(SCROLL)
	row.dots = {}
	for index = 1, #SCOPE_ORDER do
		row.dots[index] = row:CreateTexture(nil, "ARTWORK")
		row.dots[index]:SetTexture(T.Media("Circle"))
		row.dots[index]:SetSize(5, 5)
	end
	scopeRows[#scopeRows + 1] = row
	return row
end

local function saveScope(scope)
	M.SetScope(scope)
	for _, row in ipairs(scopeRows) do
		row.text:SetText(SCOPE_NAMES[scope])
		row.why:SetText(scopeWhy(scope))
		for index, dot in ipairs(row.dots) do
			dot:SetVertexColor(T.Unpack(SCOPE_ORDER[index] == scope and "accent" or "edge"))
		end
	end
end

local function cycleScope(delta)
	for index, scope in ipairs(SCOPE_ORDER) do
		if scope == M.Scope() then
			return saveScope(SCOPE_ORDER[(index - 1 - delta) % #SCOPE_ORDER + 1])
		end
	end
end

-- A round button in the bottom of the middle, where the pointer picks nothing.
-- Letting go of the speed key on one presses it, like anything on the wheel.
local function createButton(cell, x, label, press)
	local button = CreateFrame("Button", nil, frame)
	button:SetSize(22, 22)
	button:SetPoint("CENTER", x, -49)
	button:SetFrameLevel(frame:GetFrameLevel() + 24)
	button.label, button.press = label, press
	local art = button:CreateTexture(nil, "ARTWORK")
	art:SetTexture(ART .. "MountButtons")
	art:SetTexCoord(cell / 2, (cell + 1) / 2, 0, 1)
	art:SetPoint("CENTER")
	art:SetSize(22, 22)
	button:SetScript("OnEnter", function() hovered = button; art:SetSize(26, 26) end)
	button:SetScript("OnLeave", function()
		if hovered == button then hovered = nil end
		art:SetSize(22, 22)
	end)
	button:SetScript("OnClick", press)
	button:EnableMouseWheel(true)
	button:SetScript("OnMouseWheel", function(_, delta) cycleScope(delta) end)
	return button
end

local function commit()
	local entry = selected
	W.Close()
	if entry and entry.none then
		HC.Print("no favourites yet. Set some on the Mounts page, or in your mount journal.")
		return
	end
	if entry then M.Choose(entry.choice, M.Scope()) end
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

	-- The mount itself, drawn the way Blizzard's mount journal draws it. It
	-- turns in the middle, and the ring hides the square corners.
	model = CreateFrame("ModelScene", nil, frame, "NonInteractableModelSceneMixinTemplate")
	model:SetSize(HUB * 2, HUB * 2)
	model:SetPoint("CENTER", frame, "CENTER")
	model:SetFrameLevel(base + 1)
	model:EnableMouse(false)
	frame.hubEmblem = frame:CreateTexture(nil, "ARTWORK")
	frame.hubEmblem:SetSize(104, 104)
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
		-- Only a click that's about to ride leaves the form: not closing the
		-- wheel, remembering on the move or practising.
		hit:SetScript("PreClick", function(self)
			if InCombatLockdown() then return end
			local rides = selected and not selected.none and not M.InPractice() and not M.Moving()
			self:SetAttribute("macrotext1", rides and "/cancelform" or "")
		end)
	end
	hit:SetScript("PostClick", function(_, button)
		if button == "LeftButton" and selected then commit() else W.Close() end
	end)
	hit:EnableMouseWheel(true)
	hit:SetScript("OnMouseWheel", function(_, delta) cycleScope(delta) end)

	-- With nothing picked the pointer is in the middle, so the prompt is too.
	-- A click there switches what's remembered, for anyone without a wheel.
	idle = CreateFrame("Button", nil, frame)
	idle:SetSize(124, 104)
	idle:SetPoint("CENTER")
	idle:SetFrameLevel(base + 21)
	idle:RegisterForClicks("AnyUp")
	idle:SetScript("OnClick", function(_, button)
		if button == "LeftButton" then cycleScope(-1) else W.Close() end
	end)
	idle:EnableMouseWheel(true)
	idle:SetScript("OnMouseWheel", function(_, delta) cycleScope(delta) end)
	idle.title = UI.FontString(idle, "GameFontNormal", "accent")
	idle.title:SetPoint("TOP", 0, -1)
	idle.scope = createScopeRow(idle)
	idle.scope:SetSize(124, 68)
	idle.scope:SetPoint("TOP", 0, -20)
	idle.scope.text:SetPoint("TOP")
	T.Text(idle.scope.text, "text")
	idle.scope.why:SetPoint("TOP", 0, -14)
	idle.scope.why:SetWidth(122)
	T.Text(idle.scope.why, "muted")
	for index, dot in ipairs(idle.scope.dots) do dot:SetPoint("TOP", (index - 2.5) * 9, -42) end
	idle.scope.scroll:SetPoint("TOP", 0, -50)
	T.Text(idle.scope.scroll, "accent")

	cogButton = createButton(1, -13, "Mount settings", function() W.Close(); HC.Settings:Show("Mounts") end)
	closeButton = createButton(0, 13, "Close", function() W.Close() end)

	frame:SetScript("OnUpdate", function(_, elapsed) W.Update(elapsed) end)
	frame:SetScript("OnHide", function()
		held, selected, openFamily = false, nil, nil
		if hovered then hovered:GetScript("OnLeave")(hovered) end
	end)
	frame:RegisterEvent("PLAYER_STARTED_MOVING")
	frame:SetScript("OnEvent", function()
		if frame:IsShown() and openedStill and not InCombatLockdown() then W.Close() end
	end)
	UISpecialFrames[#UISpecialFrames + 1] = "SpeedsterMountWheel"
end

-- Inner ring: random at the top, then families in a fixed order so each keeps
-- its place. Random opens like a family, into any mount or favourites only.
-- A few mounts sit on the ring themselves. So does the only one of its family,
-- wearing the family's emblem to match its neighbours.
local function gather()
	local list = M.Usable()
	local ranked = M.Rank(list)
	local groups, out = {}, {}
	for _, mount in ipairs(list) do
		groups[mount.family] = groups[mount.family] or {}
		table.insert(groups[mount.family], mount)
	end
	local starred = 0
	for _, mount in ipairs(list) do if M.IsFavourite(mount) then starred = starred + 1 end end
	out[1] = { kind = "random", choice = M.RANDOM, emblem = LUCK, name = "Random", reason = "Any mount you can ride", picks = {
		{ kind = "random", choice = M.RANDOM, emblem = DICE, name = "Random", reason = "Any mount you can ride" },
		{ kind = "random", choice = M.FAVOURITE, emblem = STAR, name = "Favourites only", none = starred == 0,
			reason = starred == 0 and "No favourites yet" or starred == 1 and "Your one favourite" or ("Any of your %d favourites"):format(starred) },
	} }
	for _, family in ipairs(M.families) do
		local mounts = groups[family.id]
		if mounts and (#list <= FEW or #mounts == 1) then
			for _, mount in ipairs(mounts) do
				out[#out + 1] = { kind = "mount", mount = mount, choice = mount.id, name = mount.name,
					emblem = #list > FEW and family.emblem or nil }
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
	for index, entry in ipairs(out) do entry.angle = (index - 1) * FULL / #out end
	return out
end

local function openFan(entry)
	if openFamily == entry then return end
	openFamily, fanFrom = entry, GetTime()
	local picks = entry and entry.picks
	local mounts = picks or entry and entry.mounts or {}
	local step = math.min(FAN_STEP, FULL / math.max(1, #mounts))
	for index, mount in ipairs(mounts) do
		if not fanNodes[index] then fanNodes[index] = createNode(frame, 42, frame:GetFrameLevel() + 6) end
		local item = picks and mount or { kind = "mount", mount = mount, choice = mount.id, name = mount.name }
		item.angle, item.reach = entry.angle + (index - (#mounts + 1) / 2) * step, step * 0.6
		setNode(fanNodes[index], item)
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
	openFan((selected.picks or selected.kind == "family") and selected or nil)
end

-- Turn the mount about its middle. Models stand on their origin, so without
-- the shift the feet sit in the centre and the head leaves the wheel.
local function turnModel(actor, yaw)
	local x, y = model.midX, model.midY
	local cos, sin = math.cos(yaw), math.sin(yaw)
	actor:SetYaw(yaw)
	actor:SetPosition(y * sin - x * cos, -x * sin - y * cos, -model.midZ)
end

-- Fit the camera to the mount. Blizzard's scene is set up for the journal's
-- much bigger window, where small mounts look small and big ones get cropped.
local function frameModel(actor)
	local x1, y1, z1, x2, y2, z2 = actor:GetActiveBoundingBox()
	local camera = model:GetActiveCamera()
	if not (x1 and y1 and z1 and x2 and y2 and z2 and camera) then return end
	local long, high = math.max(x2 - x1, y2 - y1), z2 - z1
	model.midX, model.midY, model.midZ = (x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2
	turnModel(actor, model.yaw + spin)
	-- The field of view runs corner to corner, and the frame is square. The
	-- extra length leaves room for the head as it turns towards the camera.
	local side = math.max(long, high) * 1.08
	local distance = side / (math.sqrt(2) * math.tan(model:GetCameraFieldOfView() / 2)) + long * 0.25
	camera:SetTarget(0, 0, 0)
	-- The journal's camera also dips and turns as it zooms in, which would
	-- leave every mount too high in the hub.
	camera:SetTargetSpline(nil)
	camera:SetOrientationSpline(nil)
	camera:SetMinZoomDistance(distance)
	camera:SetMaxZoomDistance(distance)
	camera:SetZoomDistance(distance)
	camera:SnapAllInterpolatedValues()
	model.ready = true
	actor:Show()
end

local function showModel(mount)
	mount = mount and mount.display and mount.scene and mount or nil
	model:SetShown(mount ~= nil)
	if mount == shownModel then return end
	shownModel, spin, model.ready, model.actor = mount, 0, false, nil
	if not mount then return end
	model:TransitionToModelSceneID(mount.scene, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, true)
	local actor = model:GetActorByTag("unwrapped")
	if not actor then return end
	model.actor, model.yaw = actor, actor:GetYaw() or 0
	actor:Hide()
	-- The client only centres a model while loading it, so turnModel does it.
	actor:SetUseCenterForOrigin(false, false, false)
	actor:SetNormalizedScaleAggressiveness(0)
	actor:SetRequestedScale(1)
	actor:SetOnModelLoadedCallback(function()
		if shownModel == mount then frameModel(actor) end
	end)
	actor:SetModelByCreatureDisplayID(mount.display, true)
	actor:SetAnimationBlendOperation(Enum.ModelBlendOperation.None)
	actor:SetAnimation(0)
	if not model.ready and actor:IsLoaded() then frameModel(actor) end
end

local function buildTip()
	tip = CreateFrame("Frame", nil, frame)
	tip:SetWidth(TIP_WIDTH)
	tip:SetFrameLevel(frame:GetFrameLevel() + 22)
	tip:SetClampedToScreen(true)
	plaque(tip)
	tip.emblem = tip:CreateTexture(nil, "ARTWORK")
	tip.emblem:SetSize(42, 42)
	tip.emblem:SetPoint("TOPLEFT", 16, -16)
	tip.title = UI.FontString(tip, "GameFontNormalLarge", "accent")
	tip.title:SetPoint("TOPLEFT", 66, -18)
	tip.title:SetWidth(TIP_WIDTH - 82)
	tip.title:SetJustifyH("LEFT")
	tip.sub = UI.FontString(tip, "GameFontHighlightSmall", "muted")
	tip.sub:SetPoint("TOPLEFT", tip.title, "BOTTOMLEFT", 0, -3)
	tip.sub:SetWidth(TIP_WIDTH - 82)
	tip.sub:SetJustifyH("LEFT")
	tip.divider = tip:CreateTexture(nil, "ARTWORK")
	tip.divider:SetTexture(ART .. "MountDivider")
	tip.divider:SetSize(212, 13)
	tip.body = UI.FontString(tip, "GameFontHighlightSmall")
	tip.body:SetPoint("TOPLEFT", tip.divider, "BOTTOMLEFT", 4, -4)
	tip.body:SetWidth(TIP_WIDTH - 40)
	tip.body:SetJustifyH("LEFT")
	tip.body:SetSpacing(3)
	tip.scope = createScopeRow(tip)
	tip.scope:SetHeight(FOOT)
	tip.scope:SetPoint("BOTTOMLEFT", 16, 14)
	tip.scope:SetPoint("BOTTOMRIGHT", -16, 14)
	local strip = tip.scope:CreateTexture(nil, "BACKGROUND")
	strip:SetAllPoints()
	strip:SetColorTexture(0.05, 0.045, 0.04, 0.8)
	tip.scope.text:SetPoint("TOPLEFT", 8, -5)
	tip.scope.why:SetPoint("TOPLEFT", 8, -19)
	tip.scope.why:SetPoint("RIGHT", -4, 0)
	tip.scope.why:SetJustifyH("LEFT")
	tip.scope.why:SetWordWrap(false)
	tip.scope.scroll:SetPoint("TOPLEFT", 8, -33)
	for index, dot in ipairs(tip.scope.dots) do dot:SetPoint("TOPRIGHT", (index - 4) * 9 - 10, -8) end
	tip:Hide()
end

local function fillTip(entry)
	if tip.entry == entry then return end
	tip.entry = entry
	local mount, sub, lines = entry.kind == "mount" and entry.mount, entry.reason, {}
	if mount then
		sub, lines = M.Details(mount)
	elseif entry.none then
		lines = { "Set some on the Mounts page" }
	elseif entry.picks then
		lines = { "Move out for favourites only" }
	elseif entry.kind == "family" then
		sub, lines = #entry.mounts .. " mounts", { "Let go here for " .. entry.mount.name }
	end
	if not M.cfg().details then lines = {} end
	emblem(tip.emblem, entry.emblem or familyEmblem[mount.family] or 11)
	tip.title:SetText(entry.name)
	tip.sub:SetText(sub)
	tip.body:SetText(table.concat(lines, "\n"))
	local head = math.max(42, 5 + tip.title:GetStringHeight() + tip.sub:GetStringHeight())
	tip.divider:SetPoint("TOPLEFT", 16, -(16 + head + 3))
	local tall = 16 + head + 3 + 13 + 4 + FOOT + 14
	if #lines > 0 then tall = tall + 6 + tip.body:GetStringHeight() end
	tip:SetHeight(math.ceil(tall))
end

-- Beside the family you're in and outside the wheel, so it never hides a mount
-- you might point at next. It holds still while you sweep along a fan, and
-- swaps sides rather than leave the screen.
local function placeTip(entry)
	local fan = openFamily and true or false
	local reach, half = fan and FAN_R + 30 or RING_OUT + 6, tip:GetHeight() / 2
	local angle = (openFamily or entry).angle
	local y = math.cos(angle) * (fan and FAN_R or RING_R)
	y = math.max(half - FAN_OUT, math.min(FAN_OUT - half, y))
	local near = math.max(0, math.abs(y) - half)
	local away = math.sqrt(math.max(0, reach * reach - near * near))
	local side, cx = math.sin(angle) < -0.01 and -1 or 1, frame:GetCenter()
	if side > 0 and cx + away + TIP_WIDTH > UIParent:GetWidth() / frame:GetScale() then side = -1
	elseif side < 0 and cx - away - TIP_WIDTH < 0 then side = 1 end
	tip:ClearAllPoints()
	tip:SetPoint(side > 0 and "LEFT" or "RIGHT", frame, "CENTER", side * away, y)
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
	W.Describe()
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
	spin = (spin + elapsed * 0.6) % FULL
	if model.ready then turnModel(model.actor, model.yaw + spin) end
end

function W.Describe()
	local mount = selected and selected.mount or nil
	tip:SetShown(selected ~= nil)
	idle:SetShown(selected == nil)
	showModel(mount)
	-- An emblem fills the middle for random picks and while a model loads.
	frame.hubEmblem:SetShown(selected ~= nil and not model.ready)
	if selected then
		fillTip(selected)
		placeTip(selected)
		emblem(frame.hubEmblem, selected.emblem or mount and familyEmblem[mount.family] or 11)
	else
		idle.title:SetText(M.InPractice() and "Practice mode" or held and "Point and let go" or "Point and click")
		idle.scope.scroll:SetText(hovered and hovered.label or SCROLL)
	end
end

function W.IsOpen() return frame ~= nil and frame:IsShown() end

function W.Open(fromKey)
	if InCombatLockdown() then return false end
	if #M.Usable() == 0 then
		HC.Print(M.InPractice() and "practice: this character has no mounts yet." or "no mount you can ride here.")
		return false
	end
	if not frame then build(); buildTip() end
	ns.MountCard.Hide()
	entries = gather()
	selected, shownModel, openedAt, spin = nil, nil, GetTime(), 0
	tip.entry = nil
	held, openedStill = fromKey and true or false, not M.Moving()
	openFamily = false
	openFan(nil)
	for index, entry in ipairs(entries) do
		if not ringNodes[index] then ringNodes[index] = createNode(frame.band, 44, frame:GetFrameLevel() + 5) end
		setNode(ringNodes[index], entry)
	end
	for index = #entries + 1, #ringNodes do ringNodes[index]:Hide(); ringNodes[index].entry = nil end
	saveScope(M.Scope())

	local scale = M.cfg().wheel_scale
	frame:SetScale(scale)
	local width, height = UIParent:GetWidth() / scale, UIParent:GetHeight() / scale
	local x, y = width / 2, height / 2
	if M.cfg().wheel_at == "CURSOR" then
		local cursorX, cursorY = GetCursorPosition()
		local ui = UIParent:GetEffectiveScale() * scale
		x, y = cursorX / ui, cursorY / ui
	end
	-- Keep all of it on screen.
	x = math.max(FAN_OUT, math.min(width - FAN_OUT, x))
	y = math.max(FAN_OUT, math.min(height - FAN_OUT, y))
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
	elseif hovered then hovered.press()
	elseif wasHold and held then held = false; W.Describe()
	else W.Close() end
end

function W.Selected() return selected end
function W.Entries() return entries end
function W.Buttons() return closeButton, cogButton end
W.CycleScope = cycleScope
function W.Texts()
	local row = idle.scope
	return { scope = row.text:GetText(), why = row.why:GetText(), scroll = row.scroll:GetText(), note = tip.scope.scroll:GetText() }
end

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
	card = CreateFrame("Frame", "SpeedsterMountCard", UIParent)
	card:SetSize(350, 72)
	card:SetFrameStrata("MEDIUM")
	card:SetClampedToScreen(true)
	card:SetMovable(true)
	card:EnableMouse(true)
	card:RegisterForDrag("LeftButton")
	card:SetScript("OnDragStart", card.StartMoving)
	card:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); saveCardPoint() end)
	plaque(card)
	card.icon = card:CreateTexture(nil, "ARTWORK")
	card.icon:SetSize(44, 44)
	card.icon:SetPoint("LEFT", 16, 0)
	card.title = UI.FontString(card, "GameFontNormalLarge", "accent")
	card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -4)
	card.title:SetWidth(134)
	card.title:SetJustifyH("LEFT")
	card.title:SetWordWrap(false)
	card.sub = UI.FontString(card, "GameFontHighlightSmall", "muted")
	card.sub:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 10, 7)
	card.sub:SetWidth(134)
	card.sub:SetJustifyH("LEFT")
	card.sub:SetWordWrap(false)
	card.keep = UI.Button(card, 60, 24)
	card.keep:SetPoint("RIGHT", -82, 0)
	card.keep:SetText("Keep")
	card.change = UI.Button(card, 60, 24)
	card.change:SetPoint("RIGHT", -18, 0)
	card.change:SetText("Change")
	-- The dots are tiny, so the hover area is a little bigger than they are.
	card.learning = CreateFrame("Frame", nil, card)
	card.learning:SetPoint("BOTTOMLEFT", 64, 5)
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
	-- 70 for the emblem, 154 for the buttons and the gap before them.
	card:SetWidth(70 + wide + 154)
end

-- Dots under the card fill up as Speedster gets closer to remembering.
local function showPips()
	local after = M.cfg().learn_after
	local key = M.ScopeKey("zone")
	local streak = key and M.data().streaks[key]
	local n = streak and streak.id == card.mount.id and streak.n or 0
	local learning = M.cfg().new_place == "LEARNED" and not card.copied
	card.rides = n
	card.learning:SetWidth(math.max(1, after) * 10 + 8)
	card.learning:SetShown(learning and after > 0)
	for index = 1, math.max(#pips, after) do
		if not pips[index] then
			pips[index] = card:CreateTexture(nil, "OVERLAY")
			pips[index]:SetTexture(T.Media("Circle"))
			pips[index]:SetSize(6, 6)
			pips[index]:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 70 + (index - 1) * 10, 10)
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

-- `note` replaces the zone under the name, for a mount copied from somebody.
function Card.Show(mount, note)
	if not card then buildCard() end
	card.mount, card.copied = mount, note ~= nil
	emblem(card.icon, familyEmblem[mount.family] or 11)
	card.title:SetText(mount.name)
	card.sub:SetText(note or M.ZoneName((M.Zone())))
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
