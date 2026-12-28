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
local filter = { family = nil, speed = nil, starred = false, text = "" }
local cards, shown = {}, {}
local pinned, body, stage, bar, empty, chosen

local function mark(texture, cell)
	texture:SetTexture(Art.PATH .. "MountMarks")
	texture:SetTexCoord(cell / 4, (cell + 1) / 4, 0, 1)
end

-- What the filters leave, in the chosen order. Hidden mounts go last.
function Stable.List()
	local list, sort = {}, M.cfg().stable_sort
	local text = filter.text:lower()
	for _, mount in ipairs(M.Collected()) do
		if (not filter.family or mount.family == filter.family)
			and (not filter.speed or M.Speed(mount) == filter.speed)
			and (not filter.starred or M.IsFavourite(mount))
			and (text == "" or mount.name:lower():find(text, 1, true)
				or family[mount.family].name:lower():find(text, 1, true)) then
			list[#list + 1] = mount
		end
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

local function filtering() return filter.family ~= nil or filter.speed ~= nil or filter.starred or filter.text ~= "" end

local function paintSwitch(button, on)
	button:SetBackdropColor(T.Unpack(on and "menuActive" or "raised"))
	T.Border(button, on and "accent" or "edge")
end

local function paintBar()
	local owned, speeds, x = {}, {}, 37
	for _, mount in ipairs(M.Collected()) do
		owned[mount.family] = (owned[mount.family] or 0) + 1
		speeds[M.Speed(mount)] = (speeds[M.Speed(mount)] or 0) + 1
	end
	-- Only families you own. With just one there's nothing to choose between.
	local kinds = 0
	for _ in pairs(owned) do kinds = kinds + 1 end
	for _, button in ipairs(bar.families) do
		local count = owned[button.id]
		button:SetShown(count ~= nil and kinds > 1)
		if button:IsShown() then
			button.count = count
			button:SetPoint("LEFT", bar, "LEFT", x, 0)
			x = x + 30
			local on = filter.family == button.id
			button.lit:SetShown(on)
			button.art:SetAlpha((on or not filter.family) and 1 or 0.45)
		end
	end
	bar.star:SetPoint("LEFT", bar, "LEFT", x, 0)
	x = x + 32
	-- The same goes for speeds: with only one there's nothing to choose.
	for _, button in ipairs(bar.speeds) do
		button.count = speeds[button.speed]
		button:SetShown(speeds[60] ~= nil and speeds[100] ~= nil)
		if button:IsShown() then
			button:SetPoint("LEFT", bar, "LEFT", x, 0)
			x = x + button:GetWidth() + 4
			paintSwitch(button, filter.speed == button.speed)
		end
	end
	-- Search takes what's left, up to a sensible width.
	bar.search:SetWidth(math.min(150, UI.CONTENT_WIDTH - 132 - 6 - x - 4))
	mark(bar.star.art, filter.starred and STAR_ON or STAR_OFF)
	paintSwitch(bar.all, not filtering())
	bar.search.prompt:SetShown(filter.text == "" and not bar.search:HasFocus())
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
	filter.family, filter.speed, filter.starred, filter.text = nil, nil, false, ""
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

	-- It turns by itself, or with the mouse while you drag it.
	local turner = CreateFrame("Frame", nil, stage)
	turner:SetAllPoints(stage.model)
	turner:SetFrameLevel(stage:GetFrameLevel() + 3)
	turner:EnableMouse(true)
	turner:SetScript("OnMouseDown", function(self) self.from = GetCursorPosition() end)
	turner:SetScript("OnMouseUp", function(self) self.from = nil end)
	turner:SetScript("OnHide", function(self) self.from = nil end)
	turner:SetScript("OnUpdate", function(self, elapsed)
		if not self.from then return Art.Turn(stage.model, elapsed * 0.35) end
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
		UI.AttachHint(button, entry.name, function()
			return ("%d mount%s"):format(button.count or 0, button.count == 1 and "" or "s")
		end)
		bar.families[index] = button
	end
	bar.star = iconButton(24, function() Stable.SetFilter("starred", not filter.starred) end)
	UI.AttachHint(bar.star, "Favourites only", "Show only your favourites.")
	bar.speeds = {}
	for index, speed in ipairs({ 60, 100 }) do
		local button = UI.Button(bar, speed == 60 and 40 or 46, BAR_H)
		button.speed = speed
		button:SetText(speed .. "%")
		button:SetScript("OnClick", function()
			Stable.SetFilter("speed", filter.speed ~= speed and speed or nil)
		end)
		button:HookScript("OnLeave", paintBar)
		UI.AttachHint(button, ("+%d%% speed"):format(speed), function()
			return ("%d mount%s"):format(button.count or 0, button.count == 1 and "" or "s")
		end)
		bar.speeds[index] = button
	end

	local sort = UI.CompactSelect(bar, "Sort mounts", "Rides are counted since you started using Speedster's mounts.", 0, 0, 132,
		SORTS, SORT_NAMES, function() return M.cfg().stable_sort end,
		function(value) M.cfg().stable_sort = value; refilter() end)
	sort.hcTitle:Hide() -- the choice says what it does
	sort:SetHeight(BAR_H)
	sort:ClearAllPoints()
	sort:SetPoint("RIGHT")
	UI.RegisterRow(bar, sort, "Sort mounts")
	bar.sort = sort

	local search = CreateFrame("EditBox", nil, bar, "BackdropTemplate")
	search:SetSize(130, BAR_H)
	search:SetPoint("RIGHT", sort, "LEFT", -6, 0)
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
function Stable.Build(panel)
	body, cards, chosen = panel, {}, nil
	pinned = panel.hcCreatePinned(-BAR_Y + BAR_H + 8)
	pinned.hcColumns = 1
	buildStage()
	buildBar()
	empty = UI.FontString(body, "GameFontHighlight", "muted")
	empty:SetPoint("TOPLEFT", UI.PAD + 4, -18)
	empty:SetText("Nothing matches. All brings every mount back.")
	UI.OnRefresh(panel, arrange)
	return arrange()
end

-- For the tests.
function Stable.Parts() return stage, bar, cards, shown, chosen, empty end
