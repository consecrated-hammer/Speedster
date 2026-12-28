local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M, Art = ns.Mounts, ns.MountArt

-- The Stable page: the chosen mount on a stage, and every mount you own as a
-- card below it. It looks like the mount wheel rather than a list of settings.
-- Every filter and order goes by something the Forever client or Speedster
-- records: family and speed from the mount's type, favourites and rides.
local Stable = {}
ns.MountStable = Stable

local STAGE_H, BAR_Y, BAR_H = 212, -226, 30
local COLUMNS, CARD_H, GAP = 3, 74, 8
local STAR_ON, STAR_OFF, EYE_ON, EYE_OFF = 0, 1, 2, 3 -- cells in MountMarks

local SORTS = { "FAVOURITE", "RIDDEN", "FASTEST", "NAME" }
local SORT_NAMES = { "Favourites first", "Most ridden", "Fastest first", "By name" }

local family = {}
for _, entry in ipairs(M.families) do family[entry.id] = entry end

-- Filters last until you log out. Only the order is saved, so mounts never
-- seem to go missing because of something picked last week.
local filter = { text = "" }
local cards, shown = {}, {}
local pinned, body, stage, bar, panel, empty, chosen

local function zoneData(id)
	local data = M.data()
	return data.counts["zone:" .. id] or {}, data.rules["zone:" .. id]
end

-- The zone you're in, then the rest by how much you've ridden there.
local function zoneOptions()
	local here, rides, list = M.Zone(), {}, {}
	if here then rides[here] = 0 end
	if filter.zone then rides[filter.zone] = 0 end
	for _, source in ipairs({ M.data().counts, M.data().rules }) do
		for key in pairs(source) do
			local id = tonumber(key:match("^zone:(%d+)$"))
			if id then rides[id] = 0 end
		end
	end
	for id in pairs(rides) do
		for _, count in pairs((zoneData(id))) do rides[id] = rides[id] + count end
		list[#list + 1] = { value = id, label = M.ZoneName(id) .. (id == here and " (here)" or "") }
	end
	table.sort(list, function(a, b)
		if (a.value == here) ~= (b.value == here) then return a.value == here end
		if rides[a.value] ~= rides[b.value] then return rides[a.value] > rides[b.value] end
		if a.label ~= b.label then return a.label < b.label end
		return a.value < b.value
	end)
	return list
end

-- Everything mounts can be filtered by, one choice from each. Family and
-- favourites have icons on the page. Anything with options gets a line of its
-- own in the Filters panel, so a new filter only needs an entry here.
local FILTERS = {
	{ id = "family", match = function(mount, value) return mount.family == value end },
	{ id = "starred", match = function(mount) return M.IsFavourite(mount) end },
	{ id = "speed", title = "Speed", match = function(mount, value) return M.Speed(mount) == value end,
		options = function() return { { value = 60, label = "60%" }, { value = 100, label = "100%" } } end },
	{ id = "zone", title = "Ridden or set in", few = 5, options = zoneOptions,
		match = function(mount, value)
			local counts, rule = zoneData(value)
			return (counts[mount.id] or 0) > 0 or rule == mount.id
		end },
	{ id = "status", title = "Only", match = function(mount, value)
			if value == "new" then return M.Rides(mount) == 0 end
			return M.IsHidden(mount)
		end,
		options = function() return { { value = "new", label = "Not ridden yet" }, { value = "hidden", label = "Never picked" } } end },
}

local function mark(texture, cell)
	texture:SetTexture(Art.PATH .. "MountMarks")
	texture:SetTexCoord(cell / 4, (cell + 1) / 4, 0, 1)
end

-- Whether a mount gets through the filters. `with` swaps in another choice for
-- one of them, to count what it would show.
local function passes(mount, with, value)
	local text = filter.text:lower()
	if text ~= "" and not mount.name:lower():find(text, 1, true)
		and not family[mount.family].name:lower():find(text, 1, true) then return false end
	for _, entry in ipairs(FILTERS) do
		local pick = filter[entry.id]
		if entry.id == with then pick = value end
		if pick and not entry.match(mount, pick) then return false end
	end
	return true
end

local function count(id, value)
	local n = 0
	for _, mount in ipairs(M.Collected()) do if passes(mount, id, value) then n = n + 1 end end
	return n
end

local function mounts(n) return ("%d mount%s"):format(n, n == 1 and "" or "s") end

-- What the filters leave, in the chosen order. Hidden mounts go last.
function Stable.List()
	local list, sort = {}, M.cfg().stable_sort
	for _, mount in ipairs(M.Collected()) do
		if passes(mount) then list[#list + 1] = mount end
	end
	local rank = {}
	for index, mount in ipairs(list) do
		rank[mount] = { M.IsHidden(mount) and 0 or 1,
			sort == "FAVOURITE" and (M.IsFavourite(mount) and 1 or 0)
				or sort == "RIDDEN" and M.Rides(mount)
				or sort == "FASTEST" and M.Speed(mount) or 0,
			-index } -- already by name
	end
	table.sort(list, function(a, b)
		local x, y = rank[a], rank[b]
		for index = 1, 3 do
			if x[index] ~= y[index] then return x[index] > y[index] end
		end
		return false
	end)
	return list
end

-- Colours and icons only. Changing a favourite repaints without sorting, so a
-- card never jumps away from the pointer.
local function paintCard(card)
	local mount = card.mount
	local hidden, favourite, picked = M.IsHidden(mount), M.IsFavourite(mount), mount == chosen
	mark(card.star.art, favourite and STAR_ON or STAR_OFF)
	card.star.art:SetAlpha((favourite or card.star.over) and 1 or 0.6)
	card:SetBackdropColor(T.Unpack(picked and "menuActive" or card.over and "hover" or "raised"))
	T.Border(card, picked and "accent" or card.over and "menuEdge" or "edge")
	card.node.glow:SetShown(picked)
	card.node:SetAlpha(hidden and 0.4 or 1)
	card.node.icon:SetDesaturated(hidden)
	T.Text(card.name, hidden and "muted" or picked and "accent" or "text")
	local rides = M.Rides(mount)
	card.meta:SetText(family[mount.family].name .. "\n" .. (hidden and "Never picked"
		or rides == 0 and "Not ridden yet" or ("%d ride%s"):format(rides, rides == 1 and "" or "s")))
	card.text:SetHeight((card.name:GetStringHeight() or 12) + 3 + (card.meta:GetStringHeight() or 22))
end

local function paintTurn()
	local turning = M.cfg().stable_turn
	stage.turn.art:SetTexture(Art.PATH .. "MountMotion")
	stage.turn.art:SetTexCoord(turning and 0 or 0.5, turning and 0.5 or 1, 0, 1) -- pause, play
	Art.Still(stage.model, not turning)
end

local function paintStage()
	local mount = chosen
	Art.Show(stage.model, mount)
	stage.shadow:SetShown(mount ~= nil)
	stage.info:SetShown(mount ~= nil)
	stage.none:SetShown(mount == nil)
	if not mount then return end
	local speed, lines = M.Details(mount)
	if M.IsFavourite(mount) then table.remove(lines, 1) end -- the star says so
	Art.Emblem(stage.emblem, family[mount.family].emblem)
	stage.name:SetText(mount.name)
	stage.kind:SetText(family[mount.family].name .. "  \194\183  " .. speed)
	stage.lines:SetText(table.concat(lines, "\n"))
	local favourite, hidden = M.IsFavourite(mount), M.IsHidden(mount)
	mark(stage.favourite.art, favourite and STAR_ON or STAR_OFF)
	stage.favourite.text:SetText(favourite and "Favourite" or "Make favourite")
	mark(stage.hide.art, hidden and EYE_OFF or EYE_ON)
	stage.hide.text:SetText(hidden and "Never picked" or "Can be picked")
end

local function paint()
	for index = 1, #shown do paintCard(cards[index]) end
	paintStage()
end

local function choose(mount)
	chosen = mount
	paint()
end

local function toggleFavourite(mount)
	M.SetFavourite(mount, not M.IsFavourite(mount))
	paint()
end

local function favouriteHint(mount)
	return mount and M.IsFavourite(mount) and "Click to take it off your favourites." or "Favourites are picked more often."
end

local function buildCard(index)
	local width = math.floor((UI.CONTENT_WIDTH - (COLUMNS - 1) * GAP) / COLUMNS)
	local card = CreateFrame("Button", nil, body, "BackdropTemplate")
	card:SetSize(width, CARD_H)
	card:SetPoint("TOPLEFT", UI.PAD + (index - 1) % COLUMNS * (width + GAP),
		-4 - math.floor((index - 1) / COLUMNS) * (CARD_H + GAP))
	T.Surface(card, "raised", "edge")
	card.node = Art.Node(card, 46, card:GetFrameLevel() + 1)
	card.node:SetPoint("LEFT", 10, 0)
	card.node.icon:AddMaskTexture(card.node.mask)
	card.node.emblem:Hide()
	card.node.star:Hide()
	card.node.glow:SetAlpha(0.6)
	-- The name takes two lines when it needs them. Family and rides have a line
	-- each below it, and the lot stays centred.
	local text = CreateFrame("Frame", nil, card)
	text:SetPoint("LEFT", 66, 0)
	text:SetSize(width - 66 - 34, 1)
	card.text = text
	card.name = UI.FontString(text, "GameFontHighlight")
	card.name:SetPoint("TOPLEFT")
	card.name:SetWidth(width - 66 - 34)
	card.name:SetJustifyH("LEFT")
	if card.name.SetMaxLines then card.name:SetMaxLines(2) end
	card.meta = UI.FontString(text, "GameFontHighlightSmall", "muted")
	card.meta:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
	card.meta:SetWidth(width - 66 - 8)
	card.meta:SetJustifyH("LEFT")
	card:SetScript("OnEnter", function(self) self.over = true; paintCard(self) end)
	card:SetScript("OnLeave", function(self) self.over = false; paintCard(self) end)
	card:SetScript("OnClick", function(self) choose(self.mount) end)

	local star = CreateFrame("Button", nil, card)
	star:SetSize(28, 28)
	star:SetPoint("TOPRIGHT", -3, -3)
	star.art = star:CreateTexture(nil, "ARTWORK")
	star.art:SetPoint("CENTER")
	star.art:SetSize(20, 20)
	star:SetScript("OnEnter", function(self) self.over = true; self.art:SetSize(23, 23); paintCard(card) end)
	star:SetScript("OnLeave", function(self) self.over = false; self.art:SetSize(20, 20); paintCard(card) end)
	star:SetScript("OnClick", function() toggleFavourite(card.mount) end)
	UI.AttachHint(star, "Favourite", function() return favouriteHint(card.mount) end)
	card.star = star
	return card
end

local function filtering()
	if filter.text ~= "" then return true end
	for _, entry in ipairs(FILTERS) do if filter[entry.id] then return true end end
	return false
end

local function paintSwitch(button, on, over)
	button:SetBackdropColor(T.Unpack(on and "menuActive" or over and "hover" or "raised"))
	T.Border(button, on and "accent" or over and "menuEdge" or "edge")
end

local function paintBar()
	local owned, x = {}, 37
	for _, mount in ipairs(M.Collected()) do owned[mount.family] = true end
	-- Only families you own. With just one there's nothing to choose between.
	local several = next(owned) ~= nil and next(owned, (next(owned))) ~= nil
	for _, button in ipairs(bar.families) do
		button:SetShown(several and owned[button.id] == true)
		if button:IsShown() then
			button:SetPoint("LEFT", bar, "LEFT", x, 0)
			x = x + 30
			local on = filter.family == button.id
			button.lit:SetShown(on)
			button.art:SetAlpha((on or not filter.family) and 1 or 0.45)
		end
	end
	bar.star:SetPoint("LEFT", bar, "LEFT", x, 0)
	mark(bar.star.art, filter.starred and STAR_ON or STAR_OFF)
	x = x + 34
	-- How many of the panel's filters are on shows on its button.
	local on = 0
	for _, entry in ipairs(FILTERS) do if entry.options and filter[entry.id] then on = on + 1 end end
	bar.filters:SetText(on > 0 and ("Filters (%d)"):format(on) or "Filters")
	T.Border(bar.filters, (on > 0 or panel:IsShown()) and "accent" or "edge")
	-- Search takes what's left, up to a sensible width.
	bar.search:SetWidth(math.min(150, UI.CONTENT_WIDTH - 132 - 6 - bar.filters:GetWidth() - 6 - x))
	paintSwitch(bar.all, not filtering())
	bar.search.prompt:SetShown(filter.text == "" and not bar.search:HasFocus())
end

local PANEL_W, EDGE = 330, 18

local function paintChip(chip)
	local on = chip.more == nil and filter[chip.group.id] == chip.value
	paintSwitch(chip, on, chip.over)
	T.Text(chip.label, on and "accent" or "text")
	chip:SetAlpha((on or chip.more or chip.count > 0) and 1 or 0.45)
end

local function buildChip(index)
	local chip = CreateFrame("Button", nil, panel, "BackdropTemplate")
	T.Surface(chip, "raised", "edge")
	chip.label = UI.FontString(chip, "GameFontHighlightSmall")
	chip.label:SetPoint("LEFT", 9, 0)
	chip.label:SetPoint("RIGHT", -9, 0)
	if chip.label.SetWordWrap then chip.label:SetWordWrap(false) end
	chip:SetScript("OnEnter", function(self) self.over = true; paintChip(self) end)
	chip:SetScript("OnLeave", function(self) self.over = false; paintChip(self) end)
	chip:SetScript("OnClick", function(self)
		if self.more then
			panel.all = true
			return Stable.PaintPanel()
		end
		local id = self.group.id
		Stable.SetFilter(id, filter[id] ~= self.value and self.value or nil)
	end)
	UI.AttachHint(chip, function() return chip.more and "More" or chip.name end, function()
		return chip.more and "Show every zone you've ridden in." or mounts(chip.count)
	end)
	panel.chips[index] = chip
	return chip
end

-- A heading for each filter, with its choices flowing below it.
function Stable.PaintPanel()
	if not panel:IsShown() then return end
	local used, y = 0, -EDGE
	for _, entry in ipairs(FILTERS) do
		if entry.options then
			local title = panel.titles[entry.id]
			if not title then
				title = UI.FontString(panel, "GameFontNormalSmall", "accent")
				title:SetText(entry.title)
				panel.titles[entry.id] = title
			end
			title:SetPoint("TOPLEFT", EDGE, y)
			y = y - 18
			local options, x = entry.options(), EDGE
			local limit = not panel.all and entry.few and #options > entry.few + 1 and entry.few or #options
			-- A choice made from the longer list stays in view.
			for index = limit + 1, #options do
				if options[index].value == filter[entry.id] then options[limit] = options[index] end
			end
			for index = 1, math.min(#options, limit + 1) do
				used = used + 1
				local chip, option = panel.chips[used] or buildChip(used), options[index]
				chip.group, chip.more = entry, index > limit and #options - limit or nil
				chip.value, chip.name = option.value, option.label
				chip.count = chip.more and 0 or count(entry.id, option.value)
				chip.label:SetText(chip.more and ("%d more"):format(chip.more)
					or ("%s  |cff9a9184%d|r"):format(option.label, chip.count))
				local text = chip.label.GetUnboundedStringWidth and chip.label:GetUnboundedStringWidth() or chip.label:GetStringWidth()
				local width = math.min(PANEL_W - EDGE * 2, math.ceil(text or 60) + 20)
				if x > EDGE and x + width > PANEL_W - EDGE then x, y = EDGE, y - 28 end
				chip:SetSize(width, 24)
				chip:ClearAllPoints()
				chip:SetPoint("TOPLEFT", x, y)
				chip:Show()
				paintChip(chip)
				x = x + width + 5
			end
			y = y - 36
		end
	end
	for index = used + 1, #panel.chips do panel.chips[index]:Hide() end
	panel:SetSize(PANEL_W, -y + EDGE - 12)
end

-- Click anywhere else to close it, like the menus.
local function buildPanel()
	local dismiss = CreateFrame("Button", nil, pinned)
	dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
	dismiss:SetFrameLevel(100)
	dismiss:SetAllPoints(UIParent)
	dismiss:Hide()
	panel = CreateFrame("Frame", "SpeedsterMountFilters", pinned)
	panel:SetFrameStrata("FULLSCREEN_DIALOG")
	panel:SetFrameLevel(110)
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	panel:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -4)
	panel:Hide()
	Art.Plaque(panel)
	panel.chips, panel.titles, panel.dismiss = {}, {}, dismiss
	dismiss:SetScript("OnClick", function() panel:Hide() end)
	panel:SetScript("OnHide", function(self) self:Hide(); self.all = nil; dismiss:Hide(); paintBar() end)
end

-- Sort and lay the cards out again.
local function arrange()
	if not (stage and body) then return end
	shown = Stable.List()
	local still
	for index, mount in ipairs(shown) do
		cards[index] = cards[index] or buildCard(index)
		local card = cards[index]
		card.mount = mount
		card.node.icon:SetTexture(mount.icon)
		card.name:SetText(mount.name)
		card:Show()
		if chosen and mount.id == chosen.id then still = mount end
	end
	for index = #shown + 1, #cards do cards[index]:Hide() end
	-- Keep the mount on the stage while it's in the list.
	chosen = still or shown[1] or chosen and M.Find(chosen.id) or nil
	empty:SetShown(#shown == 0 and #M.Collected() > 0)
	paintBar()
	Stable.PaintPanel()
	paint()
	local bottom = -4 - math.max(1, math.ceil(#shown / COLUMNS)) * (CARD_H + GAP)
	if body.hcSetBottom then body.hcSetBottom(bottom) end
	return bottom
end

-- Back to the top as well: the first match may be above what's on screen.
local function refilter()
	arrange()
	local scroll = body:GetParent()
	if scroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
end

function Stable.SetFilter(key, value)
	filter[key] = value
	refilter()
end

function Stable.ClearFilters()
	for _, entry in ipairs(FILTERS) do filter[entry.id] = nil end
	filter.text = ""
	bar.search:SetText("")
	bar.search:ClearFocus()
	refilter()
end

local function stageButton(parent, x, width, press)
	local button = UI.Button(parent, width, 28)
	button:SetPoint("BOTTOMLEFT", x, 18)
	button.art = button:CreateTexture(nil, "ARTWORK")
	button.art:SetSize(20, 20)
	button.art:SetPoint("LEFT", 8, 0)
	button.text = UI.FontString(button, "GameFontHighlight")
	button.text:SetPoint("LEFT", 34, 0)
	button:SetScript("OnClick", function() if chosen then press(chosen) end end)
	return button
end

local function buildStage()
	stage = CreateFrame("Frame", "SpeedsterMountStage", pinned)
	stage:SetPoint("TOPLEFT", UI.PAD, 0)
	stage:SetSize(UI.CONTENT_WIDTH, STAGE_H)
	local scene = stage:CreateTexture(nil, "BACKGROUND")
	scene:SetTexture(Art.PATH .. "MountStage")
	scene:SetAllPoints()
	stage.shadow = stage:CreateTexture(nil, "BORDER")
	stage.shadow:SetTexture(Art.PATH .. "MountGlow")
	stage.shadow:SetVertexColor(0, 0, 0, 0.8)
	stage.shadow:SetSize(210, 40)
	stage.shadow:SetPoint("CENTER", stage, "TOPLEFT", 172, -190)
	stage.model = Art.Model(stage, 200, true)
	stage.model:SetPoint("TOPLEFT", 72, -2)
	stage.model:SetFrameLevel(stage:GetFrameLevel() + 1)

	-- It turns by itself unless paused, or with the mouse while you drag it.
	local turner = CreateFrame("Frame", nil, stage)
	turner:SetAllPoints(stage.model)
	turner:SetFrameLevel(stage:GetFrameLevel() + 3)
	turner:EnableMouse(true)
	turner:SetScript("OnMouseDown", function(self) self.from = GetCursorPosition() end)
	turner:SetScript("OnMouseUp", function(self) self.from = nil end)
	turner:SetScript("OnHide", function(self) self.from = nil end)
	turner:SetScript("OnUpdate", function(self, elapsed)
		if not self.from then
			if M.cfg().stable_turn then Art.Turn(stage.model, elapsed * 0.35) end
			return
		end
		local x = GetCursorPosition()
		Art.Turn(stage.model, (x - self.from) * 0.012)
		self.from = x
	end)
	stage.turner = turner

	local info = CreateFrame("Frame", nil, stage)
	info:SetPoint("TOPLEFT", 334, 0)
	info:SetPoint("BOTTOMRIGHT", -14, 0)
	info:SetFrameLevel(stage:GetFrameLevel() + 2)
	stage.info = info
	local wide = UI.CONTENT_WIDTH - 334 - 24
	stage.name = UI.FontString(info, "GameFontNormalLarge", "accent")
	stage.name:SetPoint("TOPLEFT", 0, -26)
	stage.name:SetWidth(wide)
	stage.name:SetJustifyH("LEFT")
	if stage.name.SetWordWrap then stage.name:SetWordWrap(false) end
	stage.emblem = info:CreateTexture(nil, "ARTWORK")
	stage.emblem:SetSize(32, 32)
	stage.emblem:SetPoint("TOPLEFT", -3, -48)
	stage.kind = UI.FontString(info, "GameFontHighlight")
	stage.kind:SetPoint("LEFT", stage.emblem, "RIGHT", 6, 0)
	local rule = info:CreateTexture(nil, "ARTWORK")
	rule:SetTexture(Art.PATH .. "MountDivider")
	rule:SetSize(wide, 14)
	rule:SetPoint("TOPLEFT", 0, -84)
	stage.lines = UI.FontString(info, "GameFontHighlightSmall")
	stage.lines:SetPoint("TOPLEFT", 0, -106)
	stage.lines:SetWidth(wide)
	stage.lines:SetJustifyH("LEFT")
	if stage.lines.SetSpacing then stage.lines:SetSpacing(4) end
	stage.turn = stageButton(info, -36, 28, function()
		M.cfg().stable_turn = not M.cfg().stable_turn
		paintTurn()
	end)
	stage.turn.art:ClearAllPoints()
	stage.turn.art:SetPoint("CENTER")
	UI.AttachHint(stage.turn, function() return M.cfg().stable_turn and "Pause" or "Turn around" end,
		"Turn slowly, or stand in one spot. Drag a mount to turn it yourself.")
	UI.RegisterRow(info, stage.turn, "Turn the mount")
	paintTurn()
	stage.favourite = stageButton(info, 0, 142, toggleFavourite)
	UI.AttachHint(stage.favourite, "Favourite", function() return favouriteHint(chosen) end)
	stage.hide = stageButton(info, 150, 142, function(mount)
		M.SetHidden(mount, not M.IsHidden(mount))
		paint()
	end)
	UI.AttachHint(stage.hide, "Can be picked", "Click to keep a mount off the wheel and out of every pick, or to let it back in.")

	stage.none = UI.FontString(stage, "GameFontNormalLarge", "accent")
	stage.none:SetPoint("LEFT", 334, 0)
	stage.none:SetWidth(wide)
	stage.none:SetJustifyH("LEFT")
	stage.none:SetText("Your mounts will appear here once you have one.")
end

local function iconButton(size, press)
	local button = CreateFrame("Button", nil, bar)
	button:SetSize(30, BAR_H)
	button.art = button:CreateTexture(nil, "ARTWORK")
	button.art:SetPoint("CENTER")
	button.art:SetSize(size, size)
	button:SetScript("OnEnter", function(self) self.art:SetSize(size + 4, size + 4) end)
	button:SetScript("OnLeave", function(self) self.art:SetSize(size, size) end)
	button:SetScript("OnClick", press)
	return button
end

local function buildBar()
	bar = CreateFrame("Frame", nil, pinned)
	bar:SetPoint("TOPLEFT", UI.PAD, BAR_Y)
	bar:SetSize(UI.CONTENT_WIDTH, BAR_H)
	bar.all = UI.Button(bar, 34, BAR_H)
	bar.all:SetPoint("LEFT")
	bar.all:SetText("All")
	bar.all:SetScript("OnClick", Stable.ClearFilters)
	bar.all:HookScript("OnLeave", paintBar)
	UI.AttachHint(bar.all, "All", "Clear the filters and show every mount.")
	bar.families = {}
	for index, entry in ipairs(M.families) do
		local button = iconButton(29, function(self)
			Stable.SetFilter("family", filter.family ~= self.id and self.id or nil)
		end)
		button.id = entry.id
		button.lit = button:CreateTexture(nil, "BACKGROUND")
		button.lit:SetTexture(Art.PATH .. "MountGlow")
		button.lit:SetBlendMode("ADD")
		button.lit:SetPoint("CENTER")
		button.lit:SetSize(54, 54)
		Art.Emblem(button.art, entry.emblem)
		UI.AttachHint(button, entry.name, function() return mounts(count("family", button.id)) end)
		bar.families[index] = button
	end
	bar.star = iconButton(24, function() Stable.SetFilter("starred", not filter.starred or nil) end)
	UI.AttachHint(bar.star, "Favourites only", "Show only your favourites.")

	local sort = UI.CompactSelect(bar, "Sort mounts", "Rides are counted since you started using Speedster's mounts.", 0, 0, 132,
		SORTS, SORT_NAMES, function() return M.cfg().stable_sort end,
		function(value) M.cfg().stable_sort = value; refilter() end)
	sort.hcTitle:Hide() -- the choice says what it does
	sort:SetHeight(BAR_H)
	sort:ClearAllPoints()
	sort:SetPoint("RIGHT")
	UI.RegisterRow(bar, sort, "Sort mounts")
	bar.sort = sort

	local filters = UI.SelectButton(bar, 98, BAR_H)
	filters:SetPoint("RIGHT", sort, "LEFT", -6, 0)
	filters:SetScript("OnClick", function()
		panel:Show()
		panel.dismiss:Show()
		paintBar()
		Stable.PaintPanel()
	end)
	filters:HookScript("OnLeave", paintBar)
	UI.AttachHint(filters, "Filters", "Narrow your mounts by speed, zone and more.")
	UI.RegisterRow(bar, filters, "Filter mounts")
	bar.filters = filters
	_G.SpeedsterMountFilterButton = filters

	local search = CreateFrame("EditBox", nil, bar, "BackdropTemplate")
	search:SetSize(130, BAR_H)
	search:SetPoint("RIGHT", filters, "LEFT", -6, 0)
	search:SetAutoFocus(false)
	search:SetFontObject(ChatFontNormal)
	search:SetTextInsets(10, 8, 0, 0)
	T.Surface(search, "field", "edge")
	search.prompt = UI.FontString(search, "GameFontHighlightSmall", "muted")
	search.prompt:SetPoint("LEFT", 10, 0)
	search.prompt:SetText("Search")
	search:SetScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or "")
		if text ~= filter.text then Stable.SetFilter("text", text) end
	end)
	search:SetScript("OnEditFocusGained", paintBar)
	search:SetScript("OnEditFocusLost", paintBar)
	search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
	UI.AttachHint(search, "Search", "A mount's name or its family.")
	bar.search = search
end

-- The stage and filters stay put while the cards scroll below them.
function Stable.Build(content)
	body, cards, chosen = content, {}, nil
	pinned = content.hcCreatePinned(-BAR_Y + BAR_H + 8)
	pinned.hcColumns = 1
	buildStage()
	buildBar()
	buildPanel()
	empty = UI.FontString(body, "GameFontHighlight", "muted")
	empty:SetPoint("TOPLEFT", UI.PAD + 4, -18)
	empty:SetText("Nothing matches. All brings every mount back.")
	UI.OnRefresh(content, arrange)
	return arrange()
end

-- For the tests.
function Stable.Parts() return stage, bar, cards, shown, chosen, empty, panel end
