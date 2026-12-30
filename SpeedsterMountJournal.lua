local _, ns = ...
local HC = ns.HammerCore
local M = ns.Mounts

-- Blizzard's mount journal. By default it gets a button to the Stable, and
-- the Stable can stand in for it. The rest of Collections stays as it was, and
-- nothing here runs in combat.
local Link = {}
ns.MountJournalLink = Link

local button
local original -- asked for Blizzard's own, until Collections closes

local function mode()
	local cfg = M.cfg()
	return cfg and cfg.enabled and cfg.journal or "NONE"
end

local function openStable() HC.Settings:Show("Mounts", "Stable") end

local function stableOpen()
	local settings = HC.Settings
	local page = settings.pages and settings.pages.Mounts
	return settings.window ~= nil and settings.window:IsShown() and settings.selected == "Mounts"
		and page ~= nil and page.selectedTab == "Stable"
end

-- From the Stable back to Blizzard's journal.
function Link.Back()
	if InCombatLockdown() then return HC.Print("the mount journal can wait until after combat.") end
	original = true
	HC.Settings:Hide()
	if SetCollectionsJournalShown then SetCollectionsJournalShown(true, 1) end
	if not (CollectionsJournal and CollectionsJournal:IsShown()) then original = nil end
end

function Link.Refresh()
	if button then button:SetShown(mode() ~= "NONE") end
end

-- A moment later, so Blizzard has finished opening its window first. With the
-- Stable already open the key closes it, like any other window's key.
local function takeOver()
	Link.Refresh()
	if original or mode() ~= "STABLE" or InCombatLockdown() or #M.Collected() == 0 then return end
	C_Timer.After(0, function()
		if original or InCombatLockdown() or not MountJournal:IsVisible() then return end
		HideUIPanel(CollectionsJournal)
		if stableOpen() then HC.Settings:Hide() else openStable() end
	end)
end

local function attach()
	if button or not (MountJournal and CollectionsJournal) then return end
	button = CreateFrame("Button", nil, MountJournal, "UIPanelButtonTemplate")
	button:SetSize(130, 22)
	if MountJournal.MountButton then button:SetPoint("LEFT", MountJournal.MountButton, "RIGHT", 4, 0)
	else button:SetPoint("BOTTOMLEFT", 166, 4) end
	button:SetText("Speedster Stable")
	button:SetScript("OnClick", function()
		if InCombatLockdown() then return HC.Print("the Stable can wait until after combat.") end
		HideUIPanel(CollectionsJournal)
		openStable()
	end)
	Link.button = button -- for the tests
	MountJournal:HookScript("OnShow", takeOver)
	CollectionsJournal:HookScript("OnHide", function() original = nil end)
	Link.Refresh()
end

-- Blizzard loads Collections the first time it's opened.
local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
if loaded and loaded("Blizzard_Collections") then attach()
else
	local watcher = CreateFrame("Frame")
	Link.watcher = watcher
	watcher:RegisterEvent("ADDON_LOADED")
	watcher:SetScript("OnEvent", function(self, _, name)
		if name ~= "Blizzard_Collections" then return end
		self:UnregisterEvent("ADDON_LOADED")
		attach()
	end)
end
