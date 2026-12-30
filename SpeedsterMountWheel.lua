local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M = ns.Mounts

-- The mount wheel (hold the speed key) and the small card shown when
-- Speedster picks for you somewhere new.
local W, Card = {}, {}
ns.MountWheel, ns.MountCard = W, Card

local Art = ns.MountArt
local ART, STAR, DICE, LUCK = Art.PATH, Art.STAR, Art.DICE, Art.LUCK
local emblem, createNode, plaque = Art.Emblem, Art.Node, Art.Plaque
local HUB = 70                     -- inside this the pointer picks nothing
local RING_R, RING_OUT = 112, 150  -- families
local FAN_R, FAN_OUT = 192, 230    -- the open family's mounts
local FAR_R, FAR_OUT = 244, 282    -- Retail: a second row, for the ones that fly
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
		if M.Diving() then return "Underwater, from now on" end
		local zone = M.Zone()
		return zone and ("In %s, from now on"):format(M.ZoneName(zone)) or "Nowhere to remember it here"
	end
	return scope == "group" and "In any party or raid, whatever the zone"
		or scope == "all" and "Where no zone or group mount is set" or "Ride it now, change nothing else"
end

local frame, model, tip, hit, idle, closeButton, cogButton, hovered
local scopeRows, ringNodes, fanNodes = {}, {}, {}
local entries, openFamily, fanFrom, selected, held, openedStill, openedAt

local familyEmblem = {}
for _, family in ipairs(M.families) do familyEmblem[family.id] = family.emblem end

-- Shortest signed way round from one angle to another.
local function turn(from, to)
	return (to - from + math.pi) % FULL - math.pi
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
		row.text:SetText(scope == "zone" and M.Diving() and "Always under water" or SCOPE_NAMES[scope])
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
	model = Art.Model(frame, HUB * 2)
	model:SetPoint("CENTER", frame, "CENTER")
	model:SetFrameLevel(base + 1)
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

	cogButton = createButton(1, -13, "Your stable", function() W.Close(); HC.Settings:Show("Mounts", "Stable") end)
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
local split
local function gather()
	local most = ns.Client.retail and M.cfg().wheel_most
	-- Everything you could choose here, with the ones made for the place first.
	local list, suited, fits = M.Offered(), M.Usable(), {}
	for _, mount in ipairs(suited) do fits[mount] = true end
	local ranked = {}
	for _, want in ipairs({ true, false }) do
		for _, mount in ipairs((M.Rank(list))) do
			if (fits[mount] == true) == want then ranked[#ranked + 1] = mount end
		end
	end
	local groups, out = {}, {}
	for _, mount in ipairs(list) do
		groups[mount.family] = groups[mount.family] or {}
		table.insert(groups[mount.family], mount)
	end
	local starred = 0
	for _, mount in ipairs(suited) do if M.IsFavourite(mount) then starred = starred + 1 end end
	out[1] = { kind = "random", choice = M.RANDOM, emblem = LUCK, name = "Random", reason = "Any mount you can ride", picks = {
		{ kind = "random", choice = M.RANDOM, emblem = DICE, name = "Random", reason = "Any mount you can ride" },
		{ kind = "random", choice = M.FAVOURITE, emblem = STAR, name = "Favourites only", none = starred == 0,
			reason = starred == 0 and "No favourites yet" or starred == 1 and "Your one favourite" or ("Any of your %d favourites"):format(starred) },
	} }
	local place = {}
	for index, mount in ipairs(ranked) do place[mount] = index end
	for _, family in ipairs(M.families) do
		local mounts = groups[family.id]
		local total = mounts and #mounts
		local near
		if mounts and #list > FEW then mounts, near = split(mounts, most, place) end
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
			out[#out + 1] = { kind = "family", mounts = mounts, near = near, total = total, mount = best, choice = best.id,
				emblem = family.emblem, name = family.name, reason = best.name }
		end
	end
	for index, entry in ipairs(out) do entry.angle = (index - 1) * FULL / #out end
	return out
end

-- A family too big to fan out keeps its favourites, then the ones made for the
-- place, then the mounts you ride most, still in their usual order.
local function crop(mounts, most, place)
	if not most or #mounts <= most then return mounts end
	local best, keep, out = {}, {}, {}
	for index, mount in ipairs(mounts) do best[index] = mount end
	table.sort(best, function(a, b)
		local x, y = M.IsFavourite(a) and true or false, M.IsFavourite(b) and true or false
		if x ~= y then return x end
		return place[a] < place[b]
	end)
	for index = 1, most do keep[best[index]] = true end
	for _, mount in ipairs(mounts) do if keep[mount] then out[#out + 1] = mount end end
	return out
end

-- Ground mounts take the near row and flying ones the far row. A family with
-- only one kind keeps to one row, as does everybody with rows turned off.
-- Returns the mounts and, with two rows, how many are in the near one.
function split(mounts, most, place)
	local ground, flying = {}, {}
	if ns.Client.retail and M.cfg().wheel_rows then
		for _, mount in ipairs(mounts) do
			table.insert(ns.Client.Able(mount.type).fly and flying or ground, mount)
		end
	end
	if #ground == 0 or #flying == 0 then return crop(mounts, most, place) end
	local out = {}
	ground, flying = crop(ground, most, place), crop(flying, most, place)
	for _, mount in ipairs(ground) do out[#out + 1] = mount end
	for _, mount in ipairs(flying) do out[#out + 1] = mount end
	return out, #ground
end

-- Retail: a band behind each row of a fan, headed with what's in it, so ground
-- and flying mounts can't be mixed up. Blue flies or swims, brown stays down.
local BAND, BAND_LONG, BAND_STEP = 80, 56, 48 -- a tile, the art along it, and how far apart they go
local HEADS = {
	ground = { art = "Ground", text = "Ground", cell = 3 }, -- cells in MountNotes
	fly = { art = "Flying", text = "Flying", cell = 7 },
	water = { art = "Flying", text = "Water", emblem = 20 },
}
local bands = {}

local function bandTile(band, index, layer)
	local tile = band.tiles[index]
	if not tile then
		tile = band:CreateTexture(nil, "BACKGROUND", nil, layer)
		tile:SetSize(BAND, BAND)
		band.tiles[index] = tile
	end
	return tile
end

-- From one angle to another, with rounded ends.
local function layBand(index, kind, radius, from, to, headAt, reach, far)
	local band, head = bands[index], HEADS[kind]
	if not band then
		band = CreateFrame("Frame", nil, frame)
		band:SetAllPoints()
		band:SetFrameLevel(frame:GetFrameLevel() + 3)
		band.tiles = {}
		band.icon = band:CreateTexture(nil, "ARTWORK")
		band.text = UI.FontString(band, "GameFontNormalSmall", "accent")
		bands[index] = band
	end
	local function put(tile, art, angle, extra)
		tile:SetTexture(ART .. art .. head.art)
		tile:SetRotation(extra - angle)
		tile:ClearAllPoints()
		tile:SetPoint("CENTER", frame, "CENTER", math.sin(angle) * radius, math.cos(angle) * radius)
		tile:Show()
	end
	put(bandTile(band, 1, -2), "MountRowEnd", from, 0)
	put(bandTile(band, 2, -2), "MountRowEnd", to, math.pi)
	local half = math.min(BAND_LONG / 2 / radius, (to - from) / 2)
	local first, last = from + half, to - half
	local steps = math.ceil((last - first) * radius / BAND_STEP - 0.01)
	for step = 0, steps do
		put(bandTile(band, step + 3, -1), "MountRow", first + (last - first) * (steps > 0 and step / steps or 0), 0)
	end
	for extra = steps + 4, #band.tiles do band.tiles[extra]:Hide() end
	if head.emblem then
		emblem(band.icon, head.emblem)
	else
		band.icon:SetTexture(ART .. "MountNotes")
		band.icon:SetTexCoord(head.cell / 8, (head.cell + 1) / 8, 0, 1)
	end
	band.icon:SetSize(26, 26)
	local x, y = math.sin(headAt) * radius, math.cos(headAt) * radius
	band.icon:ClearAllPoints()
	band.icon:SetPoint("CENTER", frame, "CENTER", x, y + 7)
	band.text:ClearAllPoints()
	band.text:SetPoint("CENTER", frame, "CENTER", x, y - 11)
	band.text:SetText(head.text)
	band.angle, band.reach, band.far, band.kind, band.dim = headAt, reach, far, kind, nil
	band:Show()
end

-- What a row holds, when there's one word for it.
local function rowKind(mounts, from, to)
	local fly, ground, water
	for index = from, to do
		local kind = M.Kind(mounts[index])
		if kind == "fly" then fly = true elseif kind == "ground" then ground = true else water = true end
	end
	if fly then return not (ground or water) and "fly" or nil end
	return ground and "ground" or water and "water" or nil
end

-- The row you're pointing along stays lit, and the other one steps back.
local function paintBands(alpha)
	for _, band in ipairs(bands) do
		if band:IsShown() then
			band:SetAlpha(alpha)
			local dim = selected and selected ~= openFamily and (selected.far or false) ~= band.far or false
			if band.dim ~= dim then
				band.dim = dim
				local tone = dim and 0.55 or 1
				for _, tile in ipairs(band.tiles) do tile:SetVertexColor(tone, tone, tone) end
				band.icon:SetVertexColor(tone, tone, tone)
				band.text:SetAlpha(tone)
			end
		end
	end
end

-- How far out the open fan's last row sits.
local function fanReach() return openFamily and openFamily.near and FAR_R or FAN_R end

local function openFan(entry)
	if openFamily == entry then return end
	openFamily, fanFrom = entry, GetTime()
	local picks = entry and entry.picks
	local mounts = picks or entry and entry.mounts or {}
	local near = entry and entry.near or #mounts
	for _, band in ipairs(bands) do band:Hide() end
	-- The heading takes the first spot in its row: the left end, or the top one
	-- where the row runs down the side.
	local rows, last = {}, entry and math.sin(entry.angle - math.pi * 0.75) > 0
	for index, row in ipairs({ { 1, near }, { near + 1, #mounts } }) do
		local from, to, far = row[1], row[2], index == 2
		local kind = ns.Client.retail and not picks and to >= from and rowKind(mounts, from, to)
		local count = to - from + (kind and 2 or 1)
		local step = math.min(far and FAN_STEP * FAN_R / FAR_R or FAN_STEP, FULL / count)
		rows[index] = { count = count, step = step, shift = kind and not last and 1 or 0 }
		if kind then
			local half = (count - 1) / 2 * step
			layBand(index, kind, far and FAR_R or FAN_R, entry.angle - half, entry.angle + half,
				entry.angle + (last and half or -half), step * 0.6, far)
		end
	end
	for index, mount in ipairs(mounts) do
		local far = index > near
		local row = rows[far and 2 or 1]
		local count, step, spot = row.count, row.step, (far and index - near or index) + row.shift
		if not fanNodes[index] then fanNodes[index] = createNode(frame, 42, frame:GetFrameLevel() + 6) end
		local item = picks and mount or { kind = "mount", mount = mount, choice = mount.id, name = mount.name }
		item.angle, item.reach, item.far = entry.angle + (spot - (count + 1) / 2) * step, step * 0.6, far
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
	local two = openFamily and openFamily.near
	if distance < HUB or distance > (two and FAR_OUT or FAN_OUT) then selected = nil; return end
	if distance > RING_OUT and openFamily then
		-- The row you're in, or the other one where this row has nothing, so
		-- crossing to the end of a long row never lands on another family.
		local far = two and distance > (FAN_R + FAR_R) / 2 or false
		for _, row in ipairs({ far, not far }) do
			local best, gap
			for _, node in ipairs(fanNodes) do
				local entry = node.entry
				local away = entry and (entry.far or false) == row and math.abs(turn(entry.angle, angle))
				if away and away <= entry.reach and (not gap or away < gap) then best, gap = entry, away end
			end
			if best then selected = best; return end
			-- On the heading you're still on the family.
			for _, band in ipairs(bands) do
				if band:IsShown() and band.far == row and math.abs(turn(band.angle, angle)) <= band.reach then
					selected = openFamily
					return
				end
			end
		end
	end
	selected = ringEntryAt(angle)
	openFan((selected.picks or selected.kind == "family") and selected or nil)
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
		sub = entry.total > #entry.mounts and ("%d of %d mounts"):format(#entry.mounts, entry.total) or entry.total .. " mounts"
		lines = { "Let go here for " .. entry.mount.name }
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
	local reach, half = fan and fanReach() + 30 or RING_OUT + 6, tip:GetHeight() / 2
	local angle = (openFamily or entry).angle
	local y = math.cos(angle) * (fan and fanReach() or RING_R)
	y = math.max(half - FAN_OUT, math.min(FAN_OUT - half, y))
	local near = math.max(0, math.abs(y) - half)
	local away = math.sqrt(math.max(0, reach * reach - near * near))
	local side, cx = math.sin(angle) < -0.01 and -1 or 1, frame:GetCenter()
	if side > 0 and cx + away + TIP_WIDTH > UIParent:GetWidth() / frame:GetScale() then side = -1
	elseif side < 0 and cx - away - TIP_WIDTH < 0 then side = 1 end
	tip:ClearAllPoints()
	tip:SetPoint(side > 0 and "LEFT" or "RIGHT", frame, "CENTER", side * away, y)
end

-- The ring entry to light: the open family while the pointer is on one of its
-- mounts, since the end of a fan can sit beside another family.
local function litEntry() return selected and (openFamily or selected) end

local function place(node, radius, grown, alpha)
	local entry = node.entry
	node:ClearAllPoints()
	node:SetPoint("CENTER", frame, "CENTER", math.sin(entry.angle) * radius, math.cos(entry.angle) * radius)
	node.grow = node.grow + (((entry == selected or entry == litEntry()) and 1 or 0) - node.grow) * grown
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
		if node.entry then place(node, RING_R + ((node.entry.far and FAR_R or FAN_R) - RING_R) * fan, grown, fan) end
	end
	paintBands(fan)
	local lit = litEntry()
	frame.pointer:SetShown(lit ~= nil)
	if lit then frame.pointer:SetRotation(-lit.angle) end
	Art.Turn(model, elapsed * 0.6)
end

function W.Describe()
	local mount = selected and selected.mount or nil
	tip:SetShown(selected ~= nil)
	idle:SetShown(selected == nil)
	Art.Show(model, mount)
	-- An emblem fills the middle for random picks and while a model loads.
	frame.hubEmblem:SetShown(selected ~= nil and not model.ready)
	if selected then
		fillTip(selected)
		placeTip(selected)
		emblem(frame.hubEmblem, selected.emblem or mount and familyEmblem[mount.family] or 11)
	else
		idle.title:SetText(M.InPractice() and "Practice mode" or "Choose a mount")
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
	selected, model.mount, openedAt = nil, nil, GetTime()
	tip.entry = nil
	held, openedStill = fromKey and true or false, not M.Moving()
	openFamily = false
	openFan(nil)
	-- A full ring takes smaller icons, so they don't touch.
	local size = math.min(44, math.floor(FULL * RING_R / #entries * 0.9))
	for index, entry in ipairs(entries) do
		if not ringNodes[index] then ringNodes[index] = createNode(frame.band, 44, frame:GetFrameLevel() + 5) end
		ringNodes[index].size = size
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
	local out = FAN_OUT
	for _, entry in ipairs(entries) do if entry.near then out = FAR_OUT end end
	frame:SetSize(out * 2, out * 2) -- so a click on the far row lands
	x = math.max(out, math.min(width - out, x))
	y = math.max(out, math.min(height - out, y))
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
function W.Bands() return bands end
function W.Buttons() return closeButton, cogButton end
W.CycleScope = cycleScope
function W.Texts()
	local row = idle.scope
	return { scope = row.text:GetText(), why = row.why:GetText(), scroll = row.scroll:GetText(), note = tip.scope.scroll:GetText() }
end

-- The card ---------------------------------------------------------------

local card, pips, hideAt
pips = {}
local built = {} -- one card for each window theme it's been shown in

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
	card.title = UI.FontString(card, "GameFontNormal", "accent")
	card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -5)
	card.title:SetWidth(134)
	card.title:SetJustifyH("LEFT")
	card.title:SetWordWrap(false)
	card.sub = UI.FontString(card, "GameFontHighlight", "text")
	card.sub:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 10, 7)
	card.sub:SetWidth(134)
	card.sub:SetJustifyH("LEFT")
	card.sub:SetWordWrap(false)
	card.keep = UI.Button(card, 56, 24)
	card.keep:SetText("Yes")
	card.change = UI.Button(card, 98, 24)
	card.keep:SetPoint("RIGHT", card.change, "LEFT", -4, 0)
	card.change:SetText("Pick another")
	card.change:SetPoint("RIGHT", -40, 0)
	card.no = UI.CloseButton(card, function()
		local key, items = M.ScopeKey("zone"), {}
		if card.asks and key then
			items[1] = { text = "Don't ask " .. M.ScopeText(key), func = function() M.Answer(key); Card.Hide() end }
		end
		items[#items + 1] = { text = "Never show this card", func = function()
			M.cfg().card = false
			Card.Hide()
			ns.refreshOptions()
			HC.Print("mount card off. Show mount card in Mounts > Riding brings it back.")
		end }
		HC.Menu:Open(items, card.no, 210)
	end, 20)
	card.no:SetPoint("RIGHT", -14, 0)
	UI.AttachHint(card.no, "Hide the card", "Stop it asking here, or turn it off everywhere.")
	-- The dots are tiny, so the hover area is a little bigger than they are.
	card.learning = CreateFrame("Frame", nil, card)
	card.learning:SetPoint("BOTTOMLEFT", 64, 5)
	card.learning:SetHeight(15)
	card.learning:EnableMouse(true)
	UI.AttachHint(card.learning, "Learning", function()
		local n, after = card.rides or 0, M.cfg().learn_after
		local place, left = M.ScopeText(M.ScopeKey("zone")), math.max(1, after - n)
		return ("%d of %d rides in a row. Ride %s %s %s and Speedster remembers it there."):format(
			n, after, card.mount.name, left == 1 and "once more" or left .. " more times", place)
	end)
	UI.AttachHint(card.keep, "Yes", function()
		return ("Your speed key rides %s every time %s. Not sure? Leave it and nothing's set."):format(card.mount.name, M.ScopeText(M.ScopeKey("zone")))
	end)
	UI.AttachHint(card.change, "Pick another", "Open the mount wheel. Holding the speed key does the same.")
	card.keep:SetScript("OnClick", function()
		local key = M.ScopeKey("zone")
		if key then M.SetRule(key, card.mount.id) end
		card.asks = false
		card.title:SetText(("Set: your mount %s"):format(M.ScopeText(key)))
		for _, pip in ipairs(pips) do pip:Hide() end
		card.learning:Hide()
		card.keep:Hide()
		card.no:Hide()
		hideAt = GetTime() + 1.5
	end)
	card.change:SetScript("OnClick", function()
		if card.asks then M.Answer(M.ScopeKey("zone")) end
		W.Open(false)
	end)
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
	-- 70 for the emblem, the rest for the buttons and the gap before them.
	card:SetWidth(70 + wide + (card.asks and 212 or 152))
end

-- Dots under the card fill up as Speedster gets closer to remembering.
local function showPips()
	local after = M.cfg().learn_after
	local key = M.ScopeKey("zone")
	local streak = key and M.data().streaks[key]
	local n = streak and streak.id == card.mount.id and streak.n or 0
	local learning = M.cfg().new_place == "LEARNED" and card.asks and not card.copied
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

-- The card's buttons match the window theme, so each theme has its own.
local function useCard()
	local theme = HC.Skin.Key()
	if built[theme] and built[theme].card == card then return end
	if card then card:Hide() end
	if built[theme] then
		card, pips = built[theme].card, built[theme].pips
		placeCard()
	else
		pips = {}
		buildCard()
		built[theme] = { card = card, pips = pips }
	end
end

-- The card asks one question, whether this is your mount here from now on, with
-- the mount's name below it. `note` says why it was picked, such as a copy. With
-- `telling`, or once you've answered here, there's nothing to ask.
function Card.Show(mount, note, telling)
	useCard()
	card.mount, card.copied = mount, note ~= nil
	emblem(card.icon, familyEmblem[mount.family] or 11)
	local key = M.ScopeKey("zone")
	card.asks = not telling and key ~= nil and not M.Answered(key)
	if card.asks then
		card.title:SetText(("Always ride this %s?"):format(M.ScopeText(key)))
		card.sub:SetText(note and mount.name .. ", " .. note:sub(1, 1):lower() .. note:sub(2) or mount.name)
	else
		card.title:SetText(mount.name)
		card.sub:SetText(note or M.HereName())
	end
	fitCard()
	card.keep:SetShown(card.asks)
	card.no:Show()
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
