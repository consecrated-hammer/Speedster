local _, ns = ...
local HC = ns.HammerCore
local M = ns.Mounts

-- Both clients select the remembered tab on show without calling SetTab.
-- Only explicit Mounts requests should hand off to the standalone Stable.
local Link = {}
ns.MountJournalLink = Link

local button
local pending, returning
local mounts = COLLECTIONS_JOURNAL_TAB_INDEX_MOUNTS or 1

local function mode()
	local cfg = M.cfg()
	return cfg and cfg.enabled and cfg.journal or "NONE"
end

function Link.Back()
	if InCombatLockdown() then return HC.Print("the mount journal can wait until after combat.") end
	pending = nil
	ns.MountStable.Close()
	if not (MountJournal and MountJournal:IsVisible()) and SetCollectionsJournalShown then
		returning = true
		SetCollectionsJournalShown(true, mounts)
		returning = nil
	end
end

local function selected(journal, tab)
	if journal ~= CollectionsJournal then return end
	pending = nil
	if returning or tab ~= mounts or mode() ~= "STABLE" or InCombatLockdown() then return end
	local request = {}
	pending = request
	C_Timer.After(0, function()
		if pending ~= request then return end
		pending = nil
		if mode() ~= "STABLE" or InCombatLockdown() or not CollectionsJournal:IsShown() or not MountJournal:IsVisible() then return end
		if #M.Collected() == 0 then return end
		if ns.MountStable.Open("Stable") then SetCollectionsJournalShown(false) end
	end)
end

function Link.Refresh()
	if not button then return end
	button:SetShown(mode() ~= "NONE")
	if mode() ~= "STABLE" then pending = nil end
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
		if ns.MountStable.Open("Stable") and mode() == "STABLE" and SetCollectionsJournalShown then
			SetCollectionsJournalShown(false)
		end
	end)
	Link.button = button -- for the tests
	if hooksecurefunc and CollectionsJournal_SetTab and SetCollectionsJournalShown then
		hooksecurefunc("CollectionsJournal_SetTab", selected)
		hooksecurefunc("SetCollectionsJournalShown", function(shown, tab)
			if shown and tab ~= mounts and mode() == "STABLE" then ns.MountStable.Close() end
		end)
		-- A second press of the Mounts binding should toggle the Stable off.
		if ToggleCollectionsJournal then
			hooksecurefunc("ToggleCollectionsJournal", function(tab)
				if tab == mounts and pending and ns.MountStable.IsShown() then
					pending = nil
					ns.MountStable.Close()
					SetCollectionsJournalShown(false)
				end
			end)
		end
	end
	CollectionsJournal:HookScript("OnHide", function() pending = nil end)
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
