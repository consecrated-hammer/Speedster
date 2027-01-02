local ns, eq, hooks = ...
local St, M = ns.MountStable, ns.Mounts
-- Blizzard's mount journal --------------------------------------------------------
local due = {}
C_Timer.After = function(_, fn) due[#due + 1] = fn end
local function later()
    local callbacks = due
    due = {}
    for _, fn in ipairs(callbacks) do fn() end
end
CollectionsJournal = CreateFrame("Frame"); CollectionsJournal:Hide()
MountJournal = CreateFrame("Frame", nil, CollectionsJournal)
MountJournal:Hide()
MountJournal.MountButton = CreateFrame("Button", nil, MountJournal)
local selected = 1
local function selectTab(tab)
    selected = tab
    MountJournal:SetShown(tab == 1)
end
CollectionsJournal_SetTab = function(journal, tab)
    selectTab(tab)
    hooks.CollectionsJournal_SetTab(journal, tab)
end
SetCollectionsJournalShown = function(shown, tab)
    CollectionsJournal:SetShown(shown)
    if not shown then MountJournal:Hide()
    elseif tab then CollectionsJournal_SetTab(CollectionsJournal, tab)
    else selectTab(selected) end
    hooks.SetCollectionsJournalShown(shown, tab)
end
ToggleCollectionsJournal = function(tab)
    SetCollectionsJournalShown(not CollectionsJournal:IsShown() or (tab and selected ~= tab), tab)
    hooks.ToggleCollectionsJournal(tab)
end
local Journal = ns.MountJournalLink
Journal.watcher.scripts.OnEvent(Journal.watcher, "ADDON_LOADED", "Blizzard_Collections")
St.Close()
M.cfg().stable_size = { 960, 800 }
ToggleCollectionsJournal(); later()
eq(St.IsShown(), false, "Shift-P opens Collections even when Mounts was last")
eq(CollectionsJournal:IsShown(), true, "Collections is available")
CollectionsJournal_SetTab(CollectionsJournal, 2); later()
eq(St.IsShown(), false, "Pets stays in Collections")
CollectionsJournal_SetTab(CollectionsJournal, 1); later()
eq(St.IsShown(), true, "clicking Mounts opens the Stable")
eq(CollectionsJournal:IsShown(), false, "Collections closes on handoff")
eq(St.window:GetWidth(), 960, "the saved width applies")
eq(St.window:GetHeight(), 800, "the saved height applies")
eq(select(2, St.window:GetPoint()), UIParent, "the Stable has its own anchor")
eq(St.window.resize:IsShown(), true, "the grip is available")
if St.window.skill then
    St.window.skill.scripts.OnClick()
    eq(St.tab, "Riding skill", "the skill stays in the Stable")
end
ToggleCollectionsJournal(); later()
eq(St.IsShown(), false, "Shift-P clears the Stable")
eq(CollectionsJournal:IsShown(), true, "and opens Collections")
CollectionsJournal_SetTab(CollectionsJournal, 1)
CollectionsJournal_SetTab(CollectionsJournal, 3); later()
eq(St.IsShown(), false, "switching to Toys cancels a pending handoff")
eq(CollectionsJournal:IsShown(), true, "Toys stays open")
ToggleCollectionsJournal(1); later()
eq(St.IsShown(), true, "the Mounts binding opens the Stable")
eq(St.tab, "Stable", "the gallery is the default")
ToggleCollectionsJournal(1); later()
eq(St.IsShown(), false, "the binding toggles it closed")
eq(CollectionsJournal:IsShown(), false, "both windows close")
ToggleCollectionsJournal(1); later()
Journal.Back(); later()
eq(CollectionsJournal:IsShown(), true, "Back opens Blizzard's journal")
eq(St.IsShown(), false, "and puts the Stable away")
CollectionsJournal_SetTab(CollectionsJournal, 2)
CollectionsJournal_SetTab(CollectionsJournal, 1); later()
eq(St.IsShown(), true, "the bypass lasts for one visit")
St.Close()
M.cfg().journal = "BUTTON"; Journal.Refresh()
SetCollectionsJournalShown(true, 1); later()
eq(St.IsShown(), false, "the button option leaves Blizzard's journal open")
eq(Journal.button:IsShown(), true, "with the button")
Journal.button.scripts.OnClick(Journal.button)
eq(St.IsShown(), true, "the button opens the Stable")
eq(CollectionsJournal:IsShown(), true, "without closing Collections")
St.Close()
M.cfg().journal = "STABLE"; Journal.Refresh()
CollectionsJournal_SetTab(CollectionsJournal, 1)
M.cfg().journal = "NONE"; Journal.Refresh(); later()
eq(St.IsShown(), false, "turning replacement off cancels the handoff")
eq(Journal.button:IsShown(), false, "turned off, the button goes")
M.cfg().journal = "STABLE"; SetCollectionsJournalShown(false)
InCombatLockdown = function() return true end
SetCollectionsJournalShown(true, 1); later()
eq(St.IsShown(), false, "in combat it's left alone"); InCombatLockdown = function() return false end
eq(CollectionsJournal:IsShown(), true, "and Blizzard's stays")
CollectionsJournal, MountJournal, CollectionsJournal_SetTab, ToggleCollectionsJournal, SetCollectionsJournalShown = nil, nil, nil, nil, nil
