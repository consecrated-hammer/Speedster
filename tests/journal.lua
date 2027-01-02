local ns, eq = ...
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
MountJournal:SetSize(703, 606)
MountJournal:Hide()
MountJournal.MountButton = CreateFrame("Button", nil, MountJournal)
local selected = 1
local function selectTab(tab)
    selected = tab
    MountJournal:SetShown(tab == 1)
end
SetCollectionsJournalShown = function(shown, tab)
    CollectionsJournal:SetShown(shown)
    if shown then selectTab(tab or selected) else MountJournal:Hide() end
end
local Journal = ns.MountJournalLink
Journal.watcher.scripts.OnEvent(Journal.watcher, "ADDON_LOADED", "Blizzard_Collections")
St.Close()
M.cfg().stable_size = { 960, 800 }
SetCollectionsJournalShown(true); later()
eq(St.IsShown(), true, "the Stable opens on the default Mounts pane")
eq(CollectionsJournal:IsShown(), true, "Shift-P keeps the Collections frame open")
eq(St.window.resize:IsShown(), false, "Collections controls the embedded size")
eq(St.window:GetWidth() * St.window:GetScale() < MountJournal:GetWidth(), true, "the tabs stay clear")
eq(St.window:GetHeight() * St.window:GetScale() < MountJournal:GetHeight(), true, "the title stays clear")
if St.window.skill then
    St.window.skill.scripts.OnClick()
    eq(St.tab, "Riding skill", "the skill stays within Mounts")
    eq(St.embedded, true, "still fitted to the pane")
end
eq(select(2, St.window:GetPoint()), MountJournal, "the replacement is anchored to the Mounts pane")
selectTab(2); later()
eq(St.IsShown(), false, "the Stable clears the Pets pane")
eq(CollectionsJournal:IsShown(), true, "Pets is still in Collections")
selectTab(3); later()
eq(St.IsShown(), false, "Toys stays clear")
selectTab(1); later()
eq(St.IsShown(), true, "back on Mounts")
eq(St.tab, "Stable", "the gallery is the default")
Journal.Back(); later()
eq(CollectionsJournal:IsShown(), true, "Back reveals Blizzard's journal")
eq(St.IsShown(), false, "and puts the Stable away")
selectTab(2); selectTab(1); later()
eq(St.IsShown(), true, "the bypass lasts for one visit")
SetCollectionsJournalShown(false)
eq(St.IsShown(), false, "closing Collections closes the embedded Stable")
St.Open()
eq(St.window:GetWidth(), 960, "the standalone width returns")
eq(St.window:GetHeight(), 800, "the standalone height returns")
eq(St.window.resize:IsShown(), true, "the grip returns outside Collections")
St.Close()
SetCollectionsJournalShown(true); selectTab(3); later()
eq(St.IsShown(), false, "switching tabs before the timer fires cancels takeover")
M.cfg().journal = "BUTTON"; selectTab(1); later()
eq(St.IsShown(), false, "the button option leaves Blizzard's journal open")
eq(Journal.button:IsShown(), true, "with the button")
Journal.button.scripts.OnClick(Journal.button)
eq(St.IsShown(), true, "the button opens the Stable")
eq(CollectionsJournal:IsShown(), true, "without closing Collections")
M.cfg().journal = "STABLE"; Journal.Refresh(); later()
eq(St.Parts().journal:IsShown(), true, "standing in, the Stable shows the way back")
M.cfg().journal = "NONE"; Journal.Refresh()
eq(St.IsShown(), false, "turning replacement off reveals the native pane")
eq(Journal.button:IsShown(), false, "turned off, the button goes")
M.cfg().journal = "STABLE"; SetCollectionsJournalShown(false)
InCombatLockdown = function() return true end
SetCollectionsJournalShown(true, 1); later()
eq(St.IsShown(), false, "in combat it's left alone"); InCombatLockdown = function() return false end
eq(CollectionsJournal:IsShown(), true, "and Blizzard's stays")
CollectionsJournal, MountJournal = nil, nil
