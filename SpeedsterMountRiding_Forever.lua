local _, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme

-- The next riding skill, in a slim strip above the Stable's stage. It goes once
-- both are learned. Paladins and warlocks see their class quest first, with the
-- usual trainer a click away.
local Riding = {}
ns.MountRiding = Riding

local H, EDGE, ROW = 52, 14, 18
Riding.GAP = 8
local LOCK, GIFT, TICK = 0, 2, 6 -- cells in MountNotes
local PIN = 4 -- a cell in MountMarks

function Riding.Shown() return ns.Mounts.cfg().stable_riding and ns.MountLore.Riding() ~= nil end

-- How much of the window it takes up.
function Riding.Height() return Riding.Shown() and H + Riding.GAP or 0 end

local function long(text) return text:GetStringWidth() or 0 end

-- `changed` runs when the strip comes or goes, such as on learning to ride.
function Riding.Build(parent, changed)
	local strip = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	strip:SetHeight(H)
	T.Surface(strip, "raised", "edge")
	strip.name = T.Font(UI.FontString(strip, "GameFontHighlight"), 14)
	strip.name:SetPoint("LEFT", strip, "TOPLEFT", EDGE, -16)
	local bar = CreateFrame("Frame", nil, strip, "BackdropTemplate")
	bar:SetHeight(12)
	bar:SetPoint("LEFT", strip.name, "RIGHT", 16, 0)
	T.Surface(bar, "field", "edge")
	bar.fill = bar:CreateTexture(nil, "ARTWORK")
	bar.fill:SetPoint("TOPLEFT", 1, -1)
	bar.fill:SetPoint("BOTTOMLEFT", 1, 1)
	bar.fill:SetColorTexture(0.91, 0.69, 0.29)
	bar.label = UI.FontString(strip, "GameFontHighlight", "accent")
	bar.label:SetPoint("RIGHT", strip, "TOPRIGHT", -EDGE, -16)
	strip.bar = bar

	-- An icon and a few words each, one after the other.
	local function fact(sheet, cell)
		local text = UI.FontString(strip, "GameFontHighlightSmall")
		text.icon = strip:CreateTexture(nil, "ARTWORK")
		text.icon:SetSize(14, 14)
		text:SetPoint("LEFT", text.icon, "RIGHT", 5, 0)
		text.Icon = function(_, to) ns.MountChoices.Icon(text.icon, sheet, to) end
		text:Icon(cell)
		return text
	end
	strip.level, strip.quest, strip.trainer = fact("MountNotes", LOCK), fact("MountNotes", GIFT), fact("MountMarks", PIN)
	strip.price = UI.FontString(strip, "GameFontHighlightSmall", "accent")
	strip.trainer:SetPoint("RIGHT", strip.price, "LEFT", -12, 0)
	strip.trainer:SetJustifyH("LEFT")
	if strip.trainer.SetWordWrap then strip.trainer:SetWordWrap(false) end

	local training, previous
	function strip.paint()
		local skill = ns.MountLore.Riding()
		if not skill then return end
		local quest = skill.quest
		if previous ~= (quest and quest.from) then training = false end
		previous = quest and quest.from
		local route = not training and quest
		strip.name:SetText(skill.name)
		local part, label
		if route then
			part = route.progress and route.progress / skill.level
			label = part and ("Level %d / %d"):format(route.progress, skill.level)
		elseif skill.part then
			part = skill.part
			label = part >= 1 and skill.price .. " saved" or skill.saved:gsub(" gold$", "") .. " / " .. skill.price
		end
		bar:SetShown(part ~= nil)
		bar.label:SetText(label or "")
		if part then
			bar:SetWidth(math.max(40, strip:GetWidth() - EDGE * 2 - 32 - long(strip.name) - long(bar.label)))
			bar.fill:SetShown(part > 0)
			bar.fill:SetWidth(math.max(1, (bar:GetWidth() - 2) * part))
		end
		-- The bar already has the price, unless the client won't say what you've saved.
		local price = part == nil and skill.price
		if price and skill.offer then price = price .. "  \194\183  " .. skill.offer end
		strip.price:SetText(route and route.price or price or skill.offer or "")
		strip.level:SetText(route and "" or (skill.young and "|cffff8c7aNeeds level %d|r" or "Level %d"):format(skill.level))
		strip.level:Icon(skill.young and LOCK or TICK)
		strip.quest:SetText(route and route.label or "")
		strip.trainer:SetText(route and route.from or skill.trainer or "")
		strip.train:SetShown(quest ~= nil)
		strip.train:SetText(training and "Class quest" or "Train instead")
		strip.price:ClearAllPoints()
		if quest then strip.price:SetPoint("RIGHT", strip.train, "LEFT", -12, 0)
		else strip.price:SetPoint("RIGHT", strip, "BOTTOMRIGHT", -EDGE, ROW - 2) end
		local before
		for _, text in ipairs({ strip.level, strip.quest, strip.trainer }) do
			local shown = (text:GetText() or "") ~= ""
			text:SetShown(shown)
			text.icon:SetShown(shown)
			if shown then
				text.icon:ClearAllPoints()
				if before then text.icon:SetPoint("LEFT", before, "RIGHT", 16, 0)
				else text.icon:SetPoint("LEFT", strip, "BOTTOMLEFT", EDGE, ROW - 2) end
				before = text
			end
		end
	end
	strip.train = UI.Link(strip, "Train instead", function()
		training = not training
		strip.paint()
	end)
	strip.train:SetPoint("RIGHT", strip, "BOTTOMRIGHT", -EDGE, ROW - 2)
	strip:EnableMouse(true)
	UI.AttachHint(strip, "Riding skill", function()
		local skill = ns.MountLore.Riding()
		if not skill then return "You can ride every mount you own." end
		return skill.quest and not training and skill.quest.hint or skill.hint
	end)
	for _, event in ipairs({ "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "UPDATE_FACTION" }) do pcall(strip.RegisterEvent, strip, event) end
	strip:SetScript("OnEvent", function(self)
		if not parent:IsVisible() then return end
		if self:IsShown() ~= Riding.Shown() then changed() end
		if self:IsShown() then self.paint() end
	end)
	return strip
end
