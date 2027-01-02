local _, ns = ...
local HC = ns.HammerCore
local M = ns.Mounts

-- Replace only the Mounts pane. Collections still owns its tabs, close
-- button and key bindings, including Shift-P.
local Link = {}
ns.MountJournalLink = Link

local button
local original -- asked for Blizzard's own, until the player leaves Mounts

local function mode()
	local cfg = M.cfg()
	return cfg and cfg.enabled and cfg.journal or "NONE"
end

local function closePane()
	if ns.MountStable.embedded then ns.MountStable.Close() end
end

-- The native Mounts pane is already open under the Stable. Only an
-- independent Stable needs to open Collections to get back to it.
function Link.Back()
	if InCombatLockdown() then return HC.Print("the mount journal can wait until after combat.") end
	original = true
	ns.MountStable.Close()
	if not (MountJournal and MountJournal:IsVisible()) and SetCollectionsJournalShown then
		SetCollectionsJournalShown(true, 1)
	end
	if not (MountJournal and MountJournal:IsVisible()) then original = nil end
end

local function takeOver()
	if original or mode() ~= "STABLE" or InCombatLockdown() or #M.Collected() == 0 then return end
	C_Timer.After(0, function()
		if original or mode() ~= "STABLE" or InCombatLockdown() or not MountJournal:IsVisible() or not CollectionsJournal:IsShown() then return end
		ns.MountStable.Open("Stable", true)
	end)
end

function Link.Refresh()
	if not button then return end
	button:SetShown(mode() ~= "NONE")
	if mode() ~= "STABLE" then closePane()
	elseif MountJournal:IsVisible() then takeOver() end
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
		ns.MountStable.Open("Stable", true)
	end)
	Link.button = button -- for the tests
	MountJournal:HookScript("OnShow", Link.Refresh)
	CollectionsJournal:HookScript("OnShow", Link.Refresh)
	local function left()
		original = nil
		closePane()
	end
	MountJournal:HookScript("OnHide", left)
	CollectionsJournal:HookScript("OnHide", left)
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
