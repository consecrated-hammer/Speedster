local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme
local M, Art = ns.Mounts, ns.MountArt

-- The Stable: the chosen mount on a stage and every mount as a card below
-- it. One of yours says how you ride it, and one you don't have says how to get
-- it, or why you can't. It looks like the mount wheel rather than a list of settings.
-- Every filter and order goes by something the Forever client or Speedster
-- records: family and speed from the mount's type, favourites and rides.
local Stable = {}
ns.MountStable = Stable

local STAGE_H, STRIP_H, STAGE_GAP, BAR_H = 276, 44, 12, 30
local GAP, TILE, CARD_W = 8, 52, 233 -- a card is at least that wide
local COLUMNS, CELL_H = 3, 64 -- the cards; Stable.Layout changes them for the grid
local STAR_ON, STAR_OFF, EYE_ON, EYE_OFF, PIN_ON, PIN_OFF, GEAR, INFO = 0, 1, 2, 3, 4, 5, 6, 7 -- cells in MountMarks
local VIEW_CARDS, VIEW_GRID, FOLD, UNFOLD = 0, 1, 2, 3 -- cells in MountViews
local LOCK, COIN, GIFT, SHOE, DIE, BOOK = 0, 1, 2, 3, 4, 5 -- cells in MountNotes

local SORTS = { "FAVOURITE", "RIDDEN", "FASTEST", "NAME" }
local SORT_NAMES = { "Favourites first", "Most ridden", "Fastest first", "By name" }
-- Every Retail mount is as fast as you are. Where it goes is what differs.
local RETAIL = ns.Client.retail
if RETAIL then SORTS[3], SORT_NAMES[3] = "KIND", "Flying first" end
local KIND_ORDER = { fly = 3, ground = 2, water = 1 }
local LINE = #M.families > 11 and 34 or 0 -- too many families get a line of their own

local family = {}
for _, entry in ipairs(M.families) do family[entry.id] = entry end

-- Filters last until you log out. Only the order is saved, so mounts never
-- seem to go missing because of something picked last week.
local filter = { text = "" }
-- `pools` keeps the cards and the grid's tiles; `cards` is the one in use.
local cards, shown, pools = {}, {}, nil
local pinned, body, stage, bar, panel, places, setup, empty, chosen
local strip -- Forever's next riding skill, above the stage
-- As wide as the window has room for. The words beside the mount stop at a
-- width that's easy to read.
local function room() return Stable.width or UI.CONTENT_WIDTH end
-- The mount you picked, while pointing at a tile puts another on the stage.
local kept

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
	{ id = "owned", title = "Collection", match = function(mount, value)
			return value == "every" or value == (mount.unreachable and "unreachable" or mount.missing and "missing" or "owned")
		end,
		-- With no mount yet there's more to see in the ones you could get.
		default = function() return #M.Collected() > 0 and "owned" or "missing" end,
		options = function() return { { value = "owned", label = "Owned" }, { value = "missing", label = "Not owned yet" },
			{ value = "unreachable", label = "Out of reach" }, { value = "every", label = "Every mount" } } end },
	{ id = "family", match = function(mount, value) return mount.family == value end },
	{ id = "starred", match = function(mount) return M.IsFavourite(mount) end },
	RETAIL and { id = "kind", title = "Kind", match = function(mount, value) return M.Kind(mount) == value end,
		options = function() return { { value = "fly", label = "Flying" }, { value = "ground", label = "Ground" }, { value = "water", label = "Aquatic" } } end }
	or { id = "speed", title = "Speed", match = function(mount, value) return M.Speed(mount) == value end,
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
		options = function() return { { value = "new", label = "Not ridden yet" }, { value = "hidden", label = "Benched" } } end },
}

local function current(entry)
	local pick = filter[entry.id]
	if pick == nil and entry.default then return entry.default() end
	return pick
end

local function mark(texture, cell, sheet)
	texture:SetTexture(Art.PATH .. (sheet or "MountMarks"))
	local cells = sheet == "MountViews" and 4 or 8
	texture:SetTexCoord(cell / cells, (cell + 1) / cells, 0, 1)
end

-- Whether a mount gets through the filters. `with` swaps in another choice for
-- one of them, to count what it would show.
local function passes(mount, with, value)
	local text = filter.text:lower()
	if text ~= "" and not mount.name:lower():find(text, 1, true)
		and not family[mount.family].name:lower():find(text, 1, true) then return false end
	for _, entry in ipairs(FILTERS) do
		local pick = current(entry)
		if entry.id == with then pick = value end
		if pick and not entry.match(mount, pick) then return false end
	end
	return true
end

local function count(id, value)
	local n = 0
	for _, mount in ipairs(M.Everyone()) do if passes(mount, id, value) then n = n + 1 end end
	return n
end

local function mounts(n) return ("%d mount%s"):format(n, n == 1 and "" or "s") end

-- What the filters leave, in the chosen order. Mounts you don't have
-- go after your own, then the ones you can't get, and hidden ones last.
function Stable.List()
	local list, sort = {}, M.cfg().stable_sort
	for _, mount in ipairs(M.Everyone()) do
		if passes(mount) then list[#list + 1] = mount end
	end
	local rank = {}
	for index, mount in ipairs(list) do
		rank[mount] = { M.IsHidden(mount) and 0 or mount.unreachable and 1 or mount.missing and 2 or 3,
			sort == "FAVOURITE" and (M.IsFavourite(mount) and 1 or 0)
				or sort == "RIDDEN" and M.Rides(mount)
				or sort == "FASTEST" and M.Speed and M.Speed(mount)
				or sort == "KIND" and KIND_ORDER[M.Kind(mount)] or 0,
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

local function grid() return M.cfg().stable_view == "GRID" end
local function folded() return M.cfg().stable_folded end

-- Just the icon, with a star on favourites and a lock on what you could get.
local function paintTile(tile)
	local mount = tile.mount
	local picked = mount == (kept or chosen)
	local faded = M.IsHidden(mount) or mount.missing == true
	tile.icon:SetDesaturated(faded)
	tile.icon:SetAlpha(faded and not (picked or tile.over) and 0.45 or 1)
	T.Border(tile, picked and "accent" or tile.over and "menuEdge" or "edge")
	tile.lit:SetShown(picked)
	tile.star:SetShown(M.IsFavourite(mount) and not mount.missing)
	local locked
	if mount.unreachable then locked = select(3, ns.MountLore.Why(mount)) == true
	else locked = not mount.borrowed and ns.MountLore.Get(mount).short ~= nil end
	tile.lock:SetShown(locked)
end

-- Colours and icons only. Changing a favourite repaints without sorting, so a
-- card never jumps away from the pointer.
local function paintCard(card)
	if card.tile then return paintTile(card) end
	local mount = card.mount
	local hidden, favourite, picked = M.IsHidden(mount), M.IsFavourite(mount), mount == chosen
	mark(card.star.art, favourite and STAR_ON or STAR_OFF)
	card.star.art:SetAlpha((favourite or card.star.over) and 1 or 0.8)
	card:SetBackdropColor(T.Unpack(picked and "menuActive" or card.over and "hover" or "raised"))
	T.Border(card, picked and "accent" or card.over and "menuEdge" or "edge")
	card.node.glow:SetShown(picked)
	local faded = hidden or mount.missing == true
	card.star:SetShown(not mount.missing)
	card.node:SetAlpha(faded and 0.4 or 1)
	card.node.icon:SetDesaturated(faded)
	T.Text(card.name, faded and not picked and "muted" or picked and "accent" or "text")
	-- A line under the name only when there's something to say.
	local rides, set, lines, lore = M.Rides(mount), M.Places(mount), {}, ns.MountLore.Get(mount)
	local why, locked = select(2, ns.MountLore.Why(mount))
	if mount.unreachable then lines[1] = why
	elseif mount.missing then lines[1] = lore.short or lore.simple
	elseif hidden then lines[1] = "Benched"
	elseif lore.short and not mount.borrowed then lines[1] = lore.short
	else
		if rides > 0 then lines[1] = ("%d ride%s"):format(rides, rides == 1 and "" or "s") end
		if set > 0 then lines[#lines + 1] = ("%d place%s"):format(set, set == 1 and "" or "s") end
	end
	-- A lock is for what someone could open, not for what nobody can get.
	if mount.unreachable then card.lock:SetShown(locked == true)
	else card.lock:SetShown(not mount.borrowed and lore.short ~= nil) end
	card.meta:SetText(table.concat(lines, ", "))
	card.meta:SetShown(#lines > 0)
	card.text:SetHeight((card.name:GetStringHeight() or 12) + (#lines > 0 and 4 + (card.meta:GetStringHeight() or 10) or 0))
end

local function paintTurn()
	local turning = M.cfg().stable_turn
	stage.turn.art:SetTexture(Art.PATH .. "MountMotion")
	stage.turn.art:SetTexCoord(turning and 0 or 0.5, turning and 0.5 or 1, 0, 1) -- pause, play
	Art.Still(stage.model, not turning)
end

-- What's behind the mount: its family's homeland, the stable, or nothing.
local SCENES = { "FAMILY", "STABLE", "NONE" }
local SCENE_NAMES = { STABLE = "Stable", FAMILY = "Family", NONE = "None" }
local function sceneArt(scene)
	if scene == "FAMILY" and chosen then return Art.PATH .. "MountScene_" .. chosen.family end
	return Art.PATH .. "MountStage"
end

-- The words beside the mount: Blizzard's quote, then a line each for what's
-- still to know. For one of yours that's how you ride it, and for one you don't
-- have it's how to get it, or why you can't. Practice lends you mounts, so those
-- show both.
local NOTES_Y, NOTES_END, BUTTONS_TOP, NOTE_GAP, QUOTE_GAP = -96, -262, -226, 7, 14
local NOTE_ICON = 16
local function paintNotes(mount)
	local lore, text, tip = ns.MountLore.Get(mount), {}, {}
	stage.at, stage.riding = nil, nil
	local lock = true
	if mount.unreachable then
		local why, _, locked = ns.MountLore.Why(mount)
		text.needs, lock = why, locked == true
	elseif mount.missing or mount.borrowed then
		stage.at, stage.riding = lore.at, ns.MountLore.Riding(mount)
		text.needs, text.price, text.free, text.from = lore.needs, lore.price, lore.free, lore.from
		tip.price = lore.priceHint
		if lore.at then tip.from = ("%s, %.1f, %.1f\nClick for a pin on your map."):format(M.ZoneName(lore.at[1]), lore.at[2], lore.at[3]) end
	end
	if not mount.missing then
		local use, chance = M.Usage(mount), M.Chance(mount)
		-- One you can't ride yet says why, and one you can always says something.
		if lore.needs and not mount.borrowed then text.needs, stage.riding = lore.needs, ns.MountLore.Riding(mount) end
		text.rides = use.rides or not text.needs and "Not ridden yet" or nil
		text.places, text.learning = use.places, use.learning
		text.chance = chance > 1 and ("%dx as likely when random"):format(chance) or nil
	end
	if stage.riding and text.needs then
		local riding = stage.riding
		if riding.quest then
			tip.needs = riding.name .. ". " .. riding.quest.hint
		else
			tip.needs = ("%s costs %s%s."):format(riding.name, riding.price,
				riding.saved and ", and you have " .. riding.saved or "")
		end
	end
	-- With no lock, the words start where the icon would have.
	local needs = stage.notes.needs
	needs.art:SetShown(lock)
	needs.text:SetPoint("TOPLEFT", lock and NOTE_ICON + 8 or 0, -1)
	local tall = 0
	for _, note in ipairs(stage.notes) do
		note:SetShown(text[note.id] ~= nil)
		note.tip = tip[note.id]
		note:EnableMouse(note.tip ~= nil)
		if text[note.id] then
			note.text:SetText(text[note.id])
			note:SetHeight(math.max(NOTE_ICON, note.text:GetStringHeight() or 13))
			tall = tall + note:GetHeight() + NOTE_GAP
		end
	end
	-- The quote gets the room that's left, smaller if it must be, and whole or
	-- not at all: half a quote is worse than none.
	local y, quote = NOTES_Y, stage.quote
	local room = NOTES_Y - tall - QUOTE_GAP - (mount.missing and NOTES_END or BUTTONS_TOP)
	local fits = false
	if lore.flavour then
		quote:SetText('"' .. lore.flavour:gsub('"', "'") .. '"') -- as on an item's tooltip
		for _, size in ipairs({ 14, 12 }) do
			T.Font(quote, size)
			fits = (quote:GetStringHeight() or size) <= room
			if fits then break end
		end
	end
	quote:SetShown(fits)
	if fits then y = y - quote:GetStringHeight() - QUOTE_GAP end
	for _, note in ipairs(stage.notes) do
		if text[note.id] then
			note:SetPoint("TOPLEFT", 0, y)
			y = y - note:GetHeight() - NOTE_GAP
		end
	end
	return lore
end

-- Bare icons like the rest of the stage's, a touch bigger under the pointer.
local ICON, ICON_GAP = 30, 4
local INFO_X = 322 -- where the words start, right of the mount
local DIVIDER_W = 370
local SCENE_W, SCENE_END = 716, 0.985 -- how wide the artwork is drawn, and where its dark end is cut
local function wordRoom() return math.min(540, room() - INFO_X - 24) end
local function sizeIcon(button)
	local size = (button.over or button.open) and 28 or 24
	button.art:SetSize(size, size)
end

local function paintStage()
	local mount, scene = chosen, M.cfg().stable_scene
	for _, piece in ipairs({ stage.scene, stage.more, stage.edge }) do
		piece:SetShown(scene ~= "NONE")
		piece:SetTexture(sceneArt(scene))
	end
	if not folded() then Art.Show(stage.model, mount) end
	stage.shadow:SetShown(mount ~= nil and not folded())
	stage.info:SetShown(mount ~= nil)
	stage.none:SetShown(mount == nil)
	if not mount then return end
	local speed = M.Details(mount)
	local lore = paintNotes(mount)
	if folded() then
		stage.quote:Hide()
		for _, note in ipairs(stage.notes) do note:Hide() end
	end
	Art.Emblem(stage.emblem, family[mount.family].emblem)
	stage.name:SetText(mount.name)
	-- Large, or a little less so for the longest names.
	T.Font(stage.name, folded() and 16 or 20)
	local long = stage.name.GetUnboundedStringWidth and stage.name:GetUnboundedStringWidth() or 0
	if folded() then stage.name:SetWidth(math.min(math.ceil(long) + 2, room() - 320))
	elseif long > stage.name:GetWidth() then T.Font(stage.name, 16) end
	stage.kind:SetText(table.concat({ family[mount.family].name, speed,
		M.IsHidden(mount) and "Benched" or lore.side }, "  \194\183  "))
	local favourite, hidden = M.IsFavourite(mount), M.IsHidden(mount)
	mark(stage.favourite.art, favourite and STAR_ON or STAR_OFF)
	mark(stage.where.art, M.Places(mount) > 0 and PIN_ON or PIN_OFF)
	mark(stage.hide.art, hidden and EYE_OFF or EYE_ON)
	for _, button in ipairs({ stage.favourite, stage.where, stage.hide }) do button:SetShown(not mount.missing) end
	stage.where.open = places:IsShown()
	sizeIcon(stage.where)
end

-- A pin on the seller, with the map open on it. The map opens behind the
-- Stable, so that steps aside.
local function showOnMap()
	local at = stage.at
	if not at then return end
	if InCombatLockdown() then return HC.Print("the map can wait until after combat.") end
	if not (C_Map.SetUserWaypoint and UiMapPoint and C_Map.CanSetUserWaypointOnMap(at[1])) then
		return HC.Print("that map doesn't take pins.")
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(at[1], at[2] / 100, at[3] / 100))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
	Stable.Close()
	if C_Map.OpenWorldMap then C_Map.OpenWorldMap(at[1]) end
end

local function paint()
	for _, card in ipairs(cards) do if card:IsShown() then paintCard(card) end end
	paintStage()
end

local function choose(mount)
	chosen, kept = mount, nil
	paint()
end

-- Pointing at a tile shows it on the stage, and moving off brings back the one
-- you picked. That waits a moment, so crossing to the next tile doesn't load it
-- in between.
local function preview(mount)
	if places:IsShown() or setup:IsShown() then return end
	kept = kept or chosen
	chosen = mount
	paintStage()
end

local function settle()
	if not kept then return end
	chosen, kept = kept, nil
	paintStage()
end

local openMenu -- a mount's right-click menu
local function pick(self, button)
	choose(self.mount)
	if button == "RightButton" then openMenu(self.mount) end
end

-- Drag one of yours to an action bar. Its spell goes there, so it works like
-- one dragged from Blizzard's journal.
local function lift(self)
	local mount = self.mount
	if not mount or mount.missing or not mount.spell then return end
	if InCombatLockdown() then return HC.Print("you can move mounts to your bars after combat.") end
	local take = C_Spell and C_Spell.PickupSpell or PickupSpell
	if take then take(mount.spell) end
end

local function wowhead(mount)
	return ("https://www.wowhead.com/%sspell=%d"):format(RETAIL and "" or "forever/", mount.spell)
end

-- WoW can't open a browser or fill the clipboard, so the link comes up
-- selected, ready for Ctrl+C.
local function showLink(mount)
	if mount.spell then HC.Dialog:Link({ title = mount.name .. " on Wowhead", url = wowhead(mount) }) end
end

-- Where a card or tile goes across the page. Tiles spread over the whole
-- width, so the last column meets the edge. Cards share it out.
local function across(card, index)
	local column = (index - 1) % COLUMNS
	if card.tile then
		card.x = UI.PAD + math.floor(column * (room() - TILE) / (COLUMNS - 1) + 0.5)
		return
	end
	local width = math.floor((room() - (COLUMNS - 1) * GAP) / COLUMNS)
	card.x = UI.PAD + column * (width + GAP)
	if card.wide == width then return end
	card.wide = width
	card:SetWidth(width)
	card.text:SetWidth(width - 66 - 34)
	card.name:SetWidth(width - 66 - 34)
	card.meta:SetWidth(width - 66 - 8)
end

local function buildTile()
	local tile = CreateFrame("Button", nil, body, "BackdropTemplate")
	tile.tile = true
	tile:SetSize(TILE, TILE)
	T.Surface(tile, "raised", "edge")
	tile.icon = tile:CreateTexture(nil, "ARTWORK")
	tile.icon:SetPoint("TOPLEFT", 2, -2)
	tile.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	tile.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	tile.lit = tile:CreateTexture(nil, "BACKGROUND", nil, -1)
	tile.lit:SetTexture(Art.PATH .. "MountGlow")
	tile.lit:SetBlendMode("ADD")
	tile.lit:SetPoint("CENTER")
	tile.lit:SetSize(TILE * 1.7, TILE * 1.7)
	tile.star = tile:CreateTexture(nil, "OVERLAY")
	tile.star:SetSize(18, 18)
	tile.star:SetPoint("TOPRIGHT", 2, 2)
	mark(tile.star, STAR_ON)
	tile.lock = tile:CreateTexture(nil, "OVERLAY")
	tile.lock:SetSize(18, 18)
	tile.lock:SetPoint("BOTTOMRIGHT", 1, -1)
	mark(tile.lock, LOCK, "MountNotes")
	tile:SetScript("OnEnter", function(self) self.over = true; preview(self.mount); paintTile(self) end)
	tile:SetScript("OnLeave", function(self)
		self.over = false
		paintTile(self)
		local from = chosen
		C_Timer.After(0.12, function() if chosen == from and not self.over then settle() end end)
	end)
	tile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	tile:SetScript("OnClick", pick)
	tile:RegisterForDrag("LeftButton")
	tile:SetScript("OnDragStart", lift)
	return tile
end

local function toggleFavourite(mount)
	M.SetFavourite(mount, not M.IsFavourite(mount))
	paint()
end

local function favouriteHint(mount)
	return mount and M.IsFavourite(mount) and "Click to take it off your favourites." or "Favourites are picked more often."
end

local function buildCard()
	local card = CreateFrame("Button", nil, body, "BackdropTemplate")
	card:SetHeight(CELL_H)
	T.Surface(card, "raised", "edge")
	card.node = Art.Node(card, 46, card:GetFrameLevel() + 1)
	card.node:SetPoint("LEFT", 10, 0)
	card.node.icon:AddMaskTexture(card.node.mask)
	card.node.emblem:Hide()
	card.node.star:Hide()
	card.node.glow:SetAlpha(0.6)
	card.lock = CreateFrame("Frame", nil, card)
	card.lock:SetSize(20, 20)
	card.lock:SetPoint("BOTTOMRIGHT", card.node, 5, -3)
	card.lock:SetFrameLevel(card.node:GetFrameLevel() + 4)
	card.lock.art = card.lock:CreateTexture(nil, "OVERLAY")
	card.lock.art:SetAllPoints()
	mark(card.lock.art, LOCK, "MountNotes")
	-- The name takes two lines when it needs them, and stays centred with
	-- whatever is below it.
	local text = CreateFrame("Frame", nil, card)
	text:SetPoint("LEFT", 66, 0)
	text:SetHeight(1)
	card.text = text
	card.name = UI.FontString(text, "GameFontHighlight")
	card.name:SetPoint("TOPLEFT")
	card.name:SetJustifyH("LEFT")
	if card.name.SetMaxLines then card.name:SetMaxLines(2) end
	card.meta = UI.FontString(text, "GameFontHighlightSmall", "muted")
	card.meta:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
	card.meta:SetJustifyH("LEFT")
	card:SetScript("OnEnter", function(self) self.over = true; paintCard(self) end)
	card:SetScript("OnLeave", function(self) self.over = false; paintCard(self) end)
	card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	card:SetScript("OnClick", pick)
	card:RegisterForDrag("LeftButton")
	card:SetScript("OnDragStart", lift)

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
	local owned, x, line, collection, many = {}, 37, 0, FILTERS[1], 0
	for _, mount in ipairs(M.Everyone()) do
		if collection.match(mount, current(collection)) then owned[mount.family] = true end
	end
	for _ in pairs(owned) do many = many + 1 end
	local pitch = many > 9 and 27 or 30 -- a full row sits closer, to leave room to search
	-- Only families there's something in. With just one there's nothing to choose between.
	local several = next(owned) ~= nil and next(owned, (next(owned))) ~= nil
	for _, button in ipairs(bar.families) do
		button:SetShown(several and owned[button.id] == true)
		if button:IsShown() then
			if LINE > 0 then
				button:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", line, -4)
				line = line + 30
			else
				button:SetPoint("LEFT", bar, "LEFT", x, 0)
				x = x + pitch
			end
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
	bar.search:SetWidth(math.min(220, room() - 34 - 132 - 6 - bar.filters:GetWidth() - 6 - x))
	mark(bar.view.art, grid() and VIEW_CARDS or VIEW_GRID, "MountViews")
	paintSwitch(bar.all, not filtering())
	bar.search.prompt:SetShown(filter.text == "" and not bar.search:HasFocus())
end

local PANEL_W, EDGE = 330, 18

local function paintChip(chip)
	local on = chip.more == nil and current(chip.group) == chip.value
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
		local group = self.group
		local clear = current(group) == self.value or (group.default and group.default() == self.value)
		Stable.SetFilter(group.id, not clear and self.value or nil)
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

-- A panel over the page. Click anywhere else to close it, like the menus.
local function popup(name, closed)
	local dismiss = CreateFrame("Button", nil, pinned)
	dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
	dismiss:SetFrameLevel(100)
	dismiss:SetAllPoints(UIParent)
	dismiss:Hide()
	local frame = CreateFrame("Frame", name, pinned)
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetFrameLevel(110)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:Hide()
	Art.Plaque(frame)
	frame.dismiss = dismiss
	dismiss:SetScript("OnClick", function() frame:Hide() end)
	frame:SetScript("OnShow", function() dismiss:Show() end)
	frame:SetScript("OnHide", function(self) self:Hide(); dismiss:Hide(); closed(self) end)
	return frame
end

local function buildPanel()
	panel = popup("SpeedsterMountFilters", function(self) self.all = nil; paintBar() end)
	panel:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -4)
	panel.chips, panel.titles = {}, {}
end

-- Where to ride: the places the mount on the stage is yours, each a switch.
-- Here, in a group and everywhere come first, then every zone in the world.
local ROW_H, LIST_ROWS = 24, 9

local function paintPlace(row)
	local set = M.data().rules[row.key]
	local on = chosen ~= nil and set == chosen.id
	row:SetBackdropColor(T.Unpack(on and "menuActive" or row.over and "hover" or "raised"))
	T.Border(row, on and "accent" or row.over and "menuEdge" or "edge")
	row.tick:SetShown(on)
	T.Text(row.label, on and "accent" or "text")
	row.now:SetText(on and "This mount" or set and M.Describe(set) or "")
end

local function paintPlaces()
	if not places:IsShown() then return end
	for _, row in ipairs(places.top) do if row:IsShown() then paintPlace(row) end end
	for _, row in ipairs(places.rows) do if row:IsShown() then paintPlace(row) end end
end

local function placeHint(row)
	local set = M.data().rules[row.key]
	if chosen and set == chosen.id then return "Click to stop riding it here." end
	local text = row.key == "all" and "Your mount wherever a zone or group has none of its own."
		or row.key == "group" and "Your mount in any party or raid, whatever the zone."
		or row.key == "water" and "Your mount under water, whatever else is set." or "Your mount in this zone."
	return set and ("%s Takes over from %s."):format(text, M.Describe(set)) or text
end

local function buildPlace(parent, width)
	local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
	row:SetSize(width, ROW_H - 2)
	T.Surface(row, "raised", "edge")
	row.tick = row:CreateTexture(nil, "ARTWORK")
	row.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	row.tick:SetSize(18, 18)
	row.tick:SetPoint("LEFT", 5, 0)
	row.now = UI.FontString(row, "GameFontHighlightSmall", "muted")
	row.now:SetPoint("RIGHT", -8, 0)
	row.now:SetWidth(math.floor(width * 0.4))
	row.now:SetJustifyH("RIGHT")
	row.label = UI.FontString(row, "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", 26, 0)
	row.label:SetPoint("RIGHT", row.now, "LEFT", -6, 0)
	row.label:SetJustifyH("LEFT")
	for _, text in ipairs({ row.now, row.label }) do if text.SetWordWrap then text:SetWordWrap(false) end end
	row:SetScript("OnEnter", function(self) self.over = true; paintPlace(self) end)
	row:SetScript("OnLeave", function(self) self.over = false; paintPlace(self) end)
	row:SetScript("OnClick", function(self)
		if not chosen then return end
		local on = M.data().rules[self.key] == chosen.id
		-- A mount kept out of every pick couldn't be ridden there.
		if not on then M.SetHidden(chosen, false) end
		M.SetRule(self.key, not on and chosen.id or nil)
		paintPlaces()
		paint()
	end)
	UI.AttachHint(row, function() return row.name end, function() return placeHint(row) end)
	return row
end

local function setPlace(row, key, name)
	row.key, row.name = key, name
	row.label:SetText(name)
	row:Show()
end

-- The mount's own zones lead, as they were when the panel opened, so nothing
-- moves while you click.
local function listPlaces()
	local query, used, width = strtrim(places.search:GetText() or ""):lower(), 0, places.width - 24
	for pass = 1, 2 do
		for _, zone in ipairs(places.zones) do
			if (places.first[zone.id] == true) == (pass == 1) and (query == "" or zone.name:lower():find(query, 1, true)) then
				used = used + 1
				local row = places.rows[used]
				if not row then
					row = buildPlace(places.content, width)
					row:SetPoint("TOPLEFT", 0, -(used - 1) * ROW_H)
					places.rows[used] = row
				end
				setPlace(row, "zone:" .. zone.id, zone.name)
			end
		end
	end
	for index = used + 1, #places.rows do places.rows[index]:Hide() end
	places.content:SetHeight(math.max(1, used * ROW_H))
	places.scroll:SetVerticalScroll(0)
	places.nothing:SetShown(used == 0)
	places.search.prompt:SetShown(query == "" and not places.search:HasFocus())
	paintPlaces()
end

local function openPlaces()
	local here = M.Zone()
	places.title:SetText("Ride " .. chosen.name)
	places.zones, places.first = M.Zones(), {}
	for _, zone in ipairs(places.zones) do places.first[zone.id] = M.data().rules["zone:" .. zone.id] == chosen.id or nil end
	places:Show()
	local y = -44
	local top = { { here and "zone:" .. here, here and "Here, in " .. M.ZoneName(here) }, { "group", "In a group" }, { "all", "Everywhere else" } }
	top[4] = RETAIL and { ns.Client.Able(chosen.type).water and "water", "Under water" } or nil
	for index, entry in ipairs(top) do
		local row = places.top[index]
		row:SetShown(entry[1] ~= nil and entry[1] ~= false)
		if entry[1] then
			setPlace(row, entry[1], entry[2])
			row:SetPoint("TOPLEFT", EDGE, y)
			y = y - ROW_H - 2
		end
	end
	places.search:SetPoint("TOPLEFT", EDGE, y - 8)
	places:SetHeight(-y + 8 + 28 + 8 + LIST_ROWS * ROW_H + EDGE)
	places.search:SetText("")
	listPlaces()
	paintStage()
end

local function searchBox(parent, height, hint)
	local search = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	search:SetHeight(height)
	search:SetAutoFocus(false)
	search:SetFontObject(ChatFontNormal)
	search:SetTextInsets(10, 24, 0, 0)
	T.Surface(search, "field", "edge")
	search.prompt = UI.FontString(search, "GameFontHighlightSmall", "muted")
	search.prompt:SetPoint("LEFT", 10, 0)
	search.prompt:SetText(hint)
	search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
	return search
end

local function buildPlaces()
	places = popup("SpeedsterMountPlaces", function() if stage then paintStage() end end)
	places:SetPoint("TOPRIGHT", stage.hide, "BOTTOMRIGHT", 0, -4)
	places:SetWidth(PANEL_W)
	places.width, places.top, places.rows = PANEL_W - EDGE * 2, {}, {}
	places.title = UI.FontString(places, "GameFontNormal", "accent")
	places.title:SetPoint("TOPLEFT", EDGE, -EDGE)
	places.title:SetWidth(places.width)
	places.title:SetJustifyH("LEFT")
	if places.title.SetWordWrap then places.title:SetWordWrap(false) end
	for index = 1, RETAIL and 4 or 3 do places.top[index] = buildPlace(places, places.width) end
	places.search = searchBox(places, 28, "Find a zone")
	places.search:SetWidth(places.width)
	for script, run in pairs({ OnTextChanged = listPlaces, OnEditFocusGained = function(self) self.prompt:Hide() end,
		OnEditFocusLost = function(self) self.prompt:SetShown((self:GetText() or "") == "") end }) do
		places.search:SetScript(script, function(self) if places:IsShown() then run(self) end end)
	end
	UI.ClearButton(places.search)
	places.scroll = CreateFrame("ScrollFrame", nil, places, "UIPanelScrollFrameTemplate")
	places.scroll:SetPoint("TOPLEFT", places.search, "BOTTOMLEFT", 0, -8)
	places.scroll:SetSize(places.width - 24, LIST_ROWS * ROW_H)
	places.content = CreateFrame("Frame", nil, places.scroll)
	places.content:SetSize(places.width - 24, 1)
	places.scroll:SetScrollChild(places.content)
	places.nothing = UI.FontString(places, "GameFontHighlightSmall", "muted")
	places.nothing:SetPoint("TOPLEFT", places.scroll, "TOPLEFT", 4, -6)
	places.nothing:SetText("No zone by that name.")
end

-- Only the cards on screen exist, with a few rows to spare either way. They
-- move along as you scroll, so a thousand mounts cost no more than thirty.
local ROWS, SPARE = 12, 2
local topRow
local function fill(again)
	local scroll = body:GetParent()
	local offset = scroll and scroll.GetVerticalScroll and tonumber(scroll:GetVerticalScroll()) or 0
	-- A tall window with the stage folded has room for more than usual.
	local tall = scroll and tonumber(scroll:GetHeight()) or 0
	local rows = math.max(ROWS, math.ceil(tall / (CELL_H + GAP)) + 1 + SPARE * 2)
	local last = math.max(0, math.ceil(#shown / COLUMNS) - rows)
	local first = math.max(0, math.min(last, math.floor(offset / (CELL_H + GAP)) - SPARE))
	if first == topRow and not again then return end
	topRow = first
	for index = 1, math.max(#cards, math.min(#shown, rows * COLUMNS)) do
		local mount = shown[first * COLUMNS + index]
		if mount then
			cards[index] = cards[index] or (grid() and buildTile or buildCard)()
			local card = cards[index]
			across(card, index)
			card.mount = mount
			card:SetPoint("TOPLEFT", card.x, -4 - (first + math.floor((index - 1) / COLUMNS)) * (CELL_H + GAP))
			;(card.icon or card.node.icon):SetTexture(mount.icon)
			if card.name then card.name:SetText(mount.name) end
			card:Show()
			-- Scrolling slides another mount under the pointer.
			if not again and card.tile and card.over then preview(mount) end
			if not again then paintCard(card) end
		elseif cards[index] then cards[index]:Hide() end
	end
end

local function bottomOf() return -4 - math.max(1, math.ceil(#shown / COLUMNS)) * (CELL_H + GAP) end

-- Sort and lay the cards out again.
local function arrange()
	if not (stage and body) then return end
	if kept then chosen, kept = kept, nil end
	shown = Stable.List()
	local still
	for _, mount in ipairs(shown) do
		if chosen and mount.id == chosen.id then still = mount end
	end
	fill(true)
	-- Keep the mount on the stage while it's in the list, or while you're
	-- choosing where to ride it.
	chosen = still or places:IsShown() and chosen or shown[1] or chosen and M.Find(chosen.id) or M.Everyone()[1]
	empty:SetShown(#shown == 0 and #M.Everyone() > 0)
	paintBar()
	Stable.PaintPanel()
	paint()
	paintPlaces()
	local bottom = bottomOf()
	if body.hcSetBottom then body.hcSetBottom(bottom) end
	return bottom
end

-- Back to the top as well: the first match may be above what's on screen.
local function refilter()
	arrange()
	local scroll = body:GetParent()
	if scroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
end

-- Cards or the grid, and the whole stage or just a strip of it.
function Stable.Layout()
	local tiles, folds = grid(), folded()
	cards = pools[tiles and "GRID" or "CARDS"]
	for _, card in ipairs(pools[tiles and "CARDS" or "GRID"]) do card.over = false; card:Hide() end
	local wide = room()
	COLUMNS = math.max(3, math.floor((wide + GAP) / ((tiles and TILE or CARD_W) + GAP)))
	CELL_H = tiles and TILE or 64
	topRow = nil

	local tall = folds and STRIP_H or STAGE_H
	body:SetWidth(wide + 2 * UI.PAD)
	pinned:SetWidth(wide + 2 * UI.PAD)
	bar:SetWidth(wide)
	local top = 0
	if strip then
		top = ns.MountRiding.Height()
		strip:SetShown(top > 0)
		strip:SetWidth(wide)
		if top > 0 then strip.paint() end
	end
	stage:SetPoint("TOPLEFT", UI.PAD, -top)
	stage:SetSize(wide, tall)
	-- The artwork stays one size. A wider window carries on its dark end.
	stage.scene:SetWidth(SCENE_W * SCENE_END)
	stage.edge:SetWidth(SCENE_W * (1 - SCENE_END))
	for piece, from in pairs({ [stage.scene] = { 0, SCENE_END }, [stage.more] = { SCENE_END - 0.01, SCENE_END }, [stage.edge] = { SCENE_END, 1 } }) do
		piece:SetTexCoord(from[1], from[2], folds and 0.42 or 0, folds and 0.58 or 1)
		piece:SetAlpha(folds and 0.35 or 1)
	end
	local words = wordRoom()
	stage.quote:SetWidth(words)
	stage.none:SetWidth(words)
	for _, note in ipairs(stage.notes) do
		note:SetWidth(words)
		note.text:SetWidth(words - NOTE_ICON - 8)
	end
	for _, part in ipairs({ stage.model, stage.turner, stage.rule, stage.facts, stage.link, stage.gear, stage.turn }) do part:SetShown(not folds) end
	if folds then setup:Hide() end
	local journal = M.cfg().journal == "STABLE" and not folds
	stage.journal:SetShown(journal)
	stage.info:SetPoint("TOPLEFT", folds and 14 or INFO_X, 0)
	for _, point in ipairs({ stage.name, stage.emblem, stage.kind }) do point:ClearAllPoints() end
	if folds then
		stage.emblem:SetPoint("LEFT", -3, 0)
		stage.name:SetPoint("LEFT", stage.emblem, "RIGHT", 6, 0)
		stage.kind:SetPoint("LEFT", stage.name, "RIGHT", 14, -1)
	else
		stage.name:SetPoint("TOPLEFT", 0, -14)
		stage.name:SetWidth(wide - INFO_X - 24 - (journal and 151 or 126)) -- clear of the corner icons
		stage.emblem:SetPoint("TOPLEFT", -3, -39)
		stage.kind:SetPoint("LEFT", stage.emblem, "RIGHT", 6, 0)
	end
	-- Folded, the three buttons make room for the one that unfolds.
	for index, button in ipairs({ stage.hide, stage.where, stage.favourite }) do
		button:SetPoint("BOTTOMRIGHT", (folds and -27 or -7) - (index - 1) * (ICON + ICON_GAP), folds and 7 or 14)
	end
	mark(stage.fold.art, folds and UNFOLD or FOLD, "MountViews")
	bar:SetPoint("TOPLEFT", UI.PAD, -(top + tall + STAGE_GAP))
	pinned.hcSetHeight(top + tall + STAGE_GAP + BAR_H + LINE + 8)
end

-- The journal setting adds or removes an icon on the stage.
function Stable.Relayout() if stage then Stable.Layout() end end

-- The window changed size: more or fewer columns and rows, each the same size
-- as before. The mounts themselves haven't changed.
function Stable.Resize(width)
	Stable.width = width
	if not (stage and stage:IsVisible()) then return end
	Stable.Layout()
	fill(true)
	for _, card in ipairs(cards) do if card:IsShown() then (card.tile and paintTile or paintCard)(card) end end
	if chosen and not folded() then paintNotes(chosen) end
	paintBar()
	body.hcSetBottom(bottomOf())
end

function Stable.SetView(view)
	M.cfg().stable_view = view
	Stable.Layout()
	refilter()
end

function Stable.SetFolded(on)
	M.cfg().stable_folded = on
	Stable.Layout()
	arrange()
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

local function stageButton(parent, fromRight, press)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(ICON, ICON)
	button:SetPoint("BOTTOMRIGHT", -7 - fromRight * (ICON + ICON_GAP), 14) -- level with the divider's end
	button.art = button:CreateTexture(nil, "ARTWORK")
	button.art:SetPoint("CENTER")
	sizeIcon(button)
	button:SetScript("OnEnter", function(self) self.over = true; sizeIcon(self) end)
	button:SetScript("OnLeave", function(self) self.over = nil; sizeIcon(self) end)
	button:SetScript("OnClick", function() if chosen then press(chosen) end end)
	return button
end

-- What the pin's tooltip says: the mount's places so far.
local MAX_PLACES = 5
local function placesHint()
	local zones, list = {}, {}
	for key, id in pairs(M.data().rules) do
		if chosen and id == chosen.id then
			local text = M.ScopeText(key)
			if key == "group" or key == "all" then list[#list + 1] = text else zones[#zones + 1] = text end
		end
	end
	table.sort(list, function(a, b) return a > b end) -- in a group, then everywhere else
	table.sort(zones)
	for _, text in ipairs(zones) do list[#list + 1] = text end
	if #list == 0 then return "Make this your mount for a zone, a group or everywhere." end
	local more = #list - MAX_PLACES
	if more > 0 then list[MAX_PLACES + 1] = ("and %d more"):format(more) end
	return "Yours " .. table.concat(list, ", ", 1, math.min(#list, MAX_PLACES + 1)) .. "."
end

-- The "i": the mount at a glance, your numbers with it, and where one of yours
-- came from.
local function showFacts(self)
	local mount = chosen
	if not mount then return end
	local lore, plain = ns.MountLore.Get(mount), { 1, 1, 1 }
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(mount.name, T.Unpack("accent"))
	local function fact(name, value)
		if value then GameTooltip:AddDoubleLine(name, value, 1, 0.82, 0, plain[1], plain[2], plain[3]) end
	end
	if RETAIL then fact("Type", M.KindText(mount))
	else
		fact("Type", mount.family == "qiraji" and "Ground, Ahn'Qiraj" or "Ground")
		fact("Speed", (M.Details(mount)))
	end
	fact("Family", family[mount.family].name)
	fact("Faction", lore.side or "Both")
	fact("Class", lore.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[lore.class] or lore.class))
	fact("Expansion", lore.era)
	if not mount.missing then
		local use, odds = M.Usage(mount), M.Odds(mount)
		GameTooltip:AddLine(" ")
		fact("Rides", tostring(use.total))
		fact("Rides here", tostring(use.here))
		fact("Remembered places", tostring(M.Places(mount)))
		fact("Random picks", odds and ("About %d%%"):format(math.floor(odds * 100 + 0.5)) or "Left out for now")
		GameTooltip:AddLine(" ")
		fact("Price", lore.price)
		fact("From", lore.from)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Right-click a mount to ride it, or drag it to an action bar.", 0.65, 0.65, 0.65)
	GameTooltip:Show()
end

-- The gear: what's behind the mount, and how often random picks this one.
local THUMB_W, THUMB_H = 93, 54
local function percent(part) return ("%d%%"):format(math.floor(part * 100 + 0.5)) end

local function paintSetup()
	if not setup:IsShown() then return end
	for _, button in ipairs(setup.scenes) do
		local on = M.cfg().stable_scene == button.value
		T.Border(button, on and "accent" or button.over and "menuEdge" or "edge")
		T.Text(button.label, on and "accent" or "text")
		if button.value ~= "NONE" then button.art:SetTexture(sceneArt(button.value)) end
	end
	local own = chosen ~= nil and not chosen.missing
	setup.chance:SetShown(own)
	setup:SetHeight(own and 222 or 132)
	if not own then return end
	for _, chip in ipairs(setup.chances) do
		local on = M.Chance(chosen) == chip.value
		paintSwitch(chip, on, chip.over)
		T.Text(chip.label, on and "accent" or "text")
	end
	local any, starred = M.Odds(chosen), M.IsFavourite(chosen) and M.Odds(chosen, true)
	setup.odds:SetText(not any and "Random leaves this one out for now."
		or starred and ("About %s of random picks, %s of favourites."):format(percent(any), percent(starred))
		or ("About %s of random picks."):format(percent(any)))
end

local function buildSetup()
	setup = popup("SpeedsterMountSetup", function() end)
	setup:SetPoint("TOPRIGHT", stage.gear, "BOTTOMRIGHT", 0, -4)
	setup:SetWidth(PANEL_W)
	local function heading(parent, text, y)
		local title = UI.FontString(parent, "GameFontNormalSmall", "accent")
		title:SetPoint("TOPLEFT", EDGE, y)
		title:SetText(text)
	end
	local function choice(parent, width, height, value, press)
		local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
		button:SetSize(width, height)
		T.Surface(button, "raised", "edge")
		button.value = value
		button.label = UI.FontString(button, "GameFontHighlightSmall")
		button:SetScript("OnEnter", function(self) self.over = true; paintSetup() end)
		button:SetScript("OnLeave", function(self) self.over = false; paintSetup() end)
		button:SetScript("OnClick", function(self) press(self.value); paint(); paintSetup() end)
		return button
	end
	heading(setup, "Background", -EDGE)
	setup.scenes = {}
	local hints = { STABLE = "The stable at sunset.", FAMILY = "Each family has its own homeland.", NONE = "Just the mount." }
	for index, value in ipairs(SCENES) do
		local button = choice(setup, THUMB_W, THUMB_H, value, function(pick) M.cfg().stable_scene = pick end)
		button:SetPoint("TOPLEFT", EDGE + (index - 1) * (THUMB_W + 7), -EDGE - 18)
		button.label:SetPoint("TOP", button, "BOTTOM", 0, -5)
		button.label:SetText(SCENE_NAMES[value])
		if value ~= "NONE" then
			button.art = button:CreateTexture(nil, "ARTWORK")
			button.art:SetPoint("TOPLEFT", 2, -2)
			button.art:SetPoint("BOTTOMRIGHT", -2, 2)
			button.art:SetTexCoord(0, 0.68, 0, 1) -- the lit end
		end
		UI.AttachHint(button, SCENE_NAMES[value], hints[value])
		setup.scenes[index] = button
	end
	local chance = CreateFrame("Frame", nil, setup)
	chance:SetPoint("TOPLEFT", 0, -122)
	chance:SetSize(PANEL_W, 90)
	setup.chance, setup.chances = chance, {}
	heading(chance, "Chance when random", 0)
	for index, value in ipairs(M.CHANCES) do
		local chip = choice(chance, 68, 24, value, function(pick) M.SetChance(chosen, pick) end)
		chip:SetPoint("TOPLEFT", EDGE + (index - 1) * 74, -18)
		chip.label:SetPoint("CENTER")
		chip.label:SetText(value == 1 and "Normal" or value .. "x")
		UI.AttachHint(chip, value == 1 and "Normal" or value .. "x as likely",
			value == 1 and "The same chance as the rest. It won't come up twice in a row."
				or ("Random picks it %d times as often as an ordinary mount, and it can come up twice in a row."):format(value))
		setup.chances[index] = chip
	end
	setup.odds = UI.FontString(chance, "GameFontHighlightSmall", "muted")
	setup.odds:SetPoint("TOPLEFT", EDGE, -50)
	setup.odds:SetWidth(PANEL_W - EDGE * 2)
	setup.odds:SetJustifyH("LEFT")
end

local function toggleHidden(mount)
	M.SetHidden(mount, not M.IsHidden(mount))
	paint()
end

function openMenu(mount)
	local cfg, items = M.cfg(), { { text = mount.name, title = true } }
	local function add(text, func, checked) items[#items + 1] = { text = text, func = func, checked = checked } end
	if mount.missing then
		if stage.at then add("Show the seller on your map", showOnMap)
		else items[2] = { text = mount.owned and select(2, ns.MountLore.Why(mount)) or "Not in your stable yet", disabled = true } end
	else
		add("Ride now", function() M.Ride(mount) end)
		items[#items + 1] = { separator = true }
		add("Favourite", function() toggleFavourite(mount) end, M.IsFavourite(mount))
		add("Benched", function() toggleHidden(mount) end, M.IsHidden(mount))
		if ns.Client.REPAIRS and ns.Client.REPAIRS[mount.id] then
			local on = cfg.repair and cfg.repair_mount == mount.id
			add("Use for repairs", function()
				if on then cfg.repair_mount = 0 else cfg.repair, cfg.repair_mount = true, mount.id end
				ns.refreshOptions()
			end, on)
		end
		items[#items + 1] = { separator = true }
		add("Set where to ride", function() choose(mount); openPlaces() end)
		add("More options", function() choose(mount); setup:Show(); paintSetup() end)
	end
	items[#items + 1] = { separator = true }
	if mount.spell then add("Wowhead link", function() showLink(mount) end) end
	if cfg.journal == "STABLE" then add("Blizzard's mount journal", ns.MountJournalLink.Back) end
	HC.Menu:Open(items, nil, 210)
end

local function buildStage()
	stage = CreateFrame("Frame", "SpeedsterMountStage", pinned)
	stage:SetPoint("TOPLEFT", UI.PAD, 0)
	stage:SetSize(room(), STAGE_H)
	stage.scene = stage:CreateTexture(nil, "BACKGROUND")
	stage.scene:SetPoint("TOPLEFT")
	stage.scene:SetPoint("BOTTOMLEFT")
	stage.edge = stage:CreateTexture(nil, "BACKGROUND")
	stage.edge:SetPoint("TOPRIGHT")
	stage.edge:SetPoint("BOTTOMRIGHT")
	stage.more = stage:CreateTexture(nil, "BACKGROUND")
	stage.more:SetPoint("TOPLEFT", stage.scene, "TOPRIGHT")
	stage.more:SetPoint("BOTTOMRIGHT", stage.edge, "BOTTOMLEFT")
	stage.shadow = stage:CreateTexture(nil, "BORDER")
	stage.shadow:SetTexture(Art.PATH .. "MountGlow")
	stage.shadow:SetVertexColor(0, 0, 0, 0.8)
	stage.shadow:SetSize(262, 50)
	stage.shadow:SetPoint("CENTER", stage, "TOPLEFT", 166, -247)
	stage.model = Art.Model(stage, 250, true)
	stage.model:SetPoint("TOPLEFT", 41, -12)
	stage.model:SetFrameLevel(stage:GetFrameLevel() + 1)

	-- It turns by itself unless paused, or with the mouse while you drag it.
	local turner = CreateFrame("Frame", nil, stage)
	turner:SetAllPoints(stage.model)
	turner:SetFrameLevel(stage:GetFrameLevel() + 3)
	turner:EnableMouse(true)
	turner:SetScript("OnMouseDown", function(self, button) if button ~= "RightButton" then self.from = GetCursorPosition() end end)
	turner:SetScript("OnMouseUp", function(self, button)
		self.from = nil
		if button == "RightButton" and chosen then openMenu(chosen) end
	end)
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
	info:SetPoint("TOPLEFT", INFO_X, 0)
	info:SetPoint("BOTTOMRIGHT", -14, 0)
	info:SetFrameLevel(stage:GetFrameLevel() + 2)
	stage.info = info
	stage.name = UI.FontString(info, "GameFontNormalLarge", "accent")
	stage.name:SetJustifyH("LEFT")
	if stage.name.SetWordWrap then stage.name:SetWordWrap(false) end
	stage.emblem = info:CreateTexture(nil, "ARTWORK")
	stage.emblem:SetSize(32, 32)
	stage.kind = UI.FontString(info, "GameFontHighlight")
	local rule = info:CreateTexture(nil, "ARTWORK")
	stage.rule = rule
	rule:SetTexture(Art.PATH .. "MountDivider")
	rule:SetSize(DIVIDER_W, 14)
	rule:SetPoint("TOPLEFT", 0, -72)
	stage.quote = UI.FontString(info, "GameFontNormal")
	stage.quote:SetTextColor(1, 0.82, 0.4)
	stage.quote:SetPoint("TOPLEFT", 0, NOTES_Y)
	stage.quote:SetJustifyH("LEFT")
	if stage.quote.SetSpacing then stage.quote:SetSpacing(3) end
	stage.notes = {}
	for index, spec in ipairs({
		{ "needs", LOCK, "What you still need" },
		{ "price", COIN, "Price" }, { "free", GIFT }, { "from", PIN_ON, "Where to get it", showOnMap },
		{ "rides", SHOE }, { "places", PIN_ON }, { "learning", BOOK }, { "chance", DIE },
	}) do
		local note = CreateFrame("Button", nil, info)
		note.id = spec[1]
		note:SetHeight(NOTE_ICON)
		note.art = note:CreateTexture(nil, "ARTWORK")
		note.art:SetSize(NOTE_ICON, NOTE_ICON)
		note.art:SetPoint("TOPLEFT")
		mark(note.art, spec[2], spec[2] ~= PIN_ON and "MountNotes" or nil)
		note.text = T.Font(UI.FontString(note, "GameFontHighlight"), 13)
		note.text:SetPoint("TOPLEFT", NOTE_ICON + 8, -1)
		note.text:SetJustifyH("LEFT")
		if note.text.SetSpacing then note.text:SetSpacing(2) end
		if spec[3] then
			UI.AttachHint(note, spec[3], function() return note.tip or "" end)
			if spec[4] then
				note:SetScript("OnClick", spec[4])
				note:HookScript("OnEnter", function(self) T.Text(self.text, "accent") end)
				note:HookScript("OnLeave", function(self) T.Text(self.text, "text") end)
			end
		end
		stage.notes[index], stage.notes[spec[1]] = note, note
	end
	-- Out of the way in the corner until you point at them.
	local function cornerButton(fromRight)
		local button = CreateFrame("Button", nil, info)
		button:SetSize(24, 24)
		button:SetPoint("TOPRIGHT", 2 - fromRight * 25, -10)
		button.art = button:CreateTexture(nil, "ARTWORK")
		button.art:SetPoint("CENTER")
		button.art:SetSize(16, 16)
		button:SetAlpha(0.4)
		button:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
		button:SetScript("OnLeave", function(self) self:SetAlpha(0.4) end)
		return button
	end
	stage.facts = cornerButton(4)
	mark(stage.facts.art, INFO)
	stage.facts:HookScript("OnEnter", showFacts)
	stage.facts:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
	stage.link = cornerButton(3)
	stage.link.art:SetSize(13, 13)
	T.Icon(stage.link.art, "LinkOut.tga", "accent")
	stage.link:SetScript("OnClick", function() if chosen then showLink(chosen) end end)
	UI.AttachHint(stage.link, "Wowhead link", "Opens the link ready to copy.")
	UI.RegisterRow(info, stage.link, "Wowhead link")
	stage.gear = cornerButton(2)
	mark(stage.gear.art, GEAR)
	stage.gear:SetScript("OnClick", function() setup:Show(); paintSetup() end)
	UI.AttachHint(stage.gear, "Stable options", "Change the background, or have random pick this mount more often.")
	UI.RegisterRow(info, stage.gear, "Stable background and random chance")
	-- Only while the Stable stands in for Blizzard's journal, as the way back.
	stage.journal = cornerButton(5)
	mark(stage.journal.art, BOOK, "MountNotes")
	stage.journal:SetScript("OnClick", function() ns.MountJournalLink.Back() end)
	UI.AttachHint(stage.journal, "Blizzard's mount journal", "Open the original, with your pets, toys and the rest of your collections.")
	stage.fold = cornerButton(0)
	stage.fold:SetScript("OnClick", function() Stable.SetFolded(not folded()) end)
	UI.AttachHint(stage.fold, function() return folded() and "Unfold the stage" or "Fold the stage" end,
		"Fold it down to a strip for a longer list.")
	UI.RegisterRow(info, stage.fold, "Fold the stage")
	stage.turn = cornerButton(1)
	stage.turn:SetScript("OnClick", function()
		M.cfg().stable_turn = not M.cfg().stable_turn
		paintTurn()
	end)
	UI.AttachHint(stage.turn, function() return M.cfg().stable_turn and "Pause" or "Turn around" end,
		"Turn slowly, or stand in one spot. Drag a mount to turn it yourself.")
	UI.RegisterRow(info, stage.turn, "Turn the mount")
	paintTurn()
	-- Three icons in the corner. Each shows how the mount is now, and its
	-- tooltip says what a click does.
	stage.favourite = stageButton(info, 2, toggleFavourite)
	UI.AttachHint(stage.favourite, function() return chosen and M.IsFavourite(chosen) and "Remove favourite" or "Make favourite" end,
		"Favourites are picked more often.")
	stage.where = stageButton(info, 1, openPlaces)
	UI.AttachHint(stage.where, "Set where to ride", placesHint)
	UI.RegisterRow(info, stage.where, "Set where to ride")
	stage.hide = stageButton(info, 0, toggleHidden)
	UI.AttachHint(stage.hide, function() return chosen and M.IsHidden(chosen) and "Unbench mount" or "Bench mount" end, function()
		return chosen and M.IsHidden(chosen) and "Put it back on the wheel, so Speedster can choose it for you again."
			or "Take it off the wheel, so Speedster never chooses it for you."
	end)
	stage.none = UI.FontString(stage, "GameFontNormalLarge", "accent")
	stage.none:SetPoint("LEFT", INFO_X, 0)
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
	bar:SetSize(room(), BAR_H)
	bar.all = UI.Button(bar, 34, BAR_H)
	bar.all:SetPoint("LEFT")
	bar.all:SetText("All")
	bar.all:SetScript("OnClick", Stable.ClearFilters)
	bar.all:HookScript("OnLeave", paintBar)
	UI.AttachHint(bar.all, "All", "Clear every filter.")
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
	sort:SetPoint("RIGHT", -34, 0)
	UI.RegisterRow(bar, sort, "Sort mounts")
	bar.sort = sort

	-- Shows the view a click would give you.
	bar.view = iconButton(20, function() Stable.SetView(grid() and "CARDS" or "GRID") end)
	bar.view:SetPoint("RIGHT", 2, 0)
	UI.AttachHint(bar.view, function() return grid() and "Show as cards" or "Show as icons" end,
		function() return grid() and "Names, rides and places at a glance." or "Many more mounts at once. Point at one to see it on the stage." end)
	UI.RegisterRow(bar, bar.view, "Icon grid or cards")

	local filters = UI.SelectButton(bar, 98, BAR_H)
	filters:SetPoint("RIGHT", sort, "LEFT", -6, 0)
	filters:SetScript("OnClick", function()
		panel:Show()
		paintBar()
		Stable.PaintPanel()
	end)
	filters:HookScript("OnLeave", paintBar)
	UI.AttachHint(filters, "Filters", "See mounts you don't own yet, or narrow the list by " .. (RETAIL and "kind" or "speed") .. ", zone and more.")
	UI.RegisterRow(bar, filters, "Filter mounts")
	bar.filters = filters
	_G.SpeedsterMountFilterButton = filters

	local search = searchBox(bar, BAR_H, "Search mounts")
	search:SetPoint("RIGHT", filters, "LEFT", -6, 0)
	search:SetScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or "")
		if text ~= filter.text then Stable.SetFilter("text", text) end
	end)
	search:SetScript("OnEditFocusGained", paintBar)
	search:SetScript("OnEditFocusLost", paintBar)
	UI.ClearButton(search)
	UI.AttachHint(search, "Search mounts", "A mount's name or its family.")
	bar.search = search
	-- Another theme's window may have left a search running.
	search:SetText(filter.text)
end

-- The stage and filters stay put while the cards scroll below them.
function Stable.Build(content)
	body, pools = content, { CARDS = {}, GRID = {} }
	pinned = content.hcCreatePinned(STAGE_H + STAGE_GAP + BAR_H + LINE + 8)
	pinned.hcColumns = 1
	strip = nil
	if ns.MountRiding then
		strip = ns.MountRiding.Build(pinned, function() Stable.Layout(); arrange() end)
		strip:SetPoint("TOPLEFT", UI.PAD, 0)
	end
	buildStage()
	stage.riding = strip
	buildBar()
	buildPanel()
	buildPlaces()
	buildSetup()
	empty = UI.FontString(body, "GameFontHighlight", "muted")
	empty:SetPoint("TOPLEFT", UI.PAD + 4, -18)
	empty:SetText("Nothing matches. All clears the filters.")
	Stable.Layout()
	-- The window may have changed size on another tab, or you've learned to ride.
	UI.OnRefresh(content, function() Stable.Layout(); arrange() end)
	local scroll = content:GetParent()
	if scroll and scroll.HookScript then scroll:HookScript("OnVerticalScroll", function() fill() end) end
	-- Each window theme builds its own Stable. When this one's window comes
	-- back, everything above goes back to its pieces. The mount on the stage,
	-- the filters and the search carry over.
	local own = { body, pools, pinned, stage, bar, panel, places, setup, empty, strip }
	content.hcRestore = function()
		body, pools, pinned, stage, bar, panel, places, setup, empty, strip = unpack(own, 1, 10)
		Stable.Layout()
		HC.NameFrame(stage)
		HC.NameFrame(panel)
		HC.NameFrame(places)
		HC.NameFrame(setup)
		_G.SpeedsterMountFilterButton = bar.filters
		bar.search:SetText(filter.text)
		paintTurn()
	end
	return arrange()
end

-- For the tests.
function Stable.Parts() return stage, bar, cards, shown, chosen, empty, panel, places, setup, strip end
