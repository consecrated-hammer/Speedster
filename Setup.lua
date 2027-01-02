local addon, ns = ...
local HC = ns.HammerCore

-- Declares Speedster to HammerCore: commands, the floating-button verbs,
-- the minimap menu, flights, status, diagnostics and About.

local tips = {
	"Gotta go fast. Responsibly.",
	"The floating button floats. It does not, however, fly.",
	"Ghost Wolf: faster than walking, slower than explaining why you are a wolf.",
	"Slow Fall: the art of arriving late but alive.",
	"Every second saved is a second spent waiting for the tank anyway.",
	"Speed key armed. Destination: probably the flight master.",
	"Escape Artist: for gnomes who have simply had enough.",
	"Travel Form outdoors, cat form indoors, dignity optional.",
	"Water Walking: technically a shortcut. Legally a grey area.",
	"The fastest route is the one you were already on.",
	"Sprinting past the quest giver does not decline the quest.",
}
if not ns.Client.retail then tips[#tips + 1] = "Aspect of the Pack: excellent for travel, terrible for friendships." end

local function setFloating(shown)
	ns.db.show_floating_button = shown
	ns.refreshSpeedButton()
	if shown and ns.hiddenForFlight() then
		HC.Print("floating button shown after you land")
	else
		HC.Print("floating button " .. (shown and "shown" or "hidden"))
	end
end

local function resetPosition()
	local ok, reason = ns.resetFloatingButtonPosition()
	if not ok and reason then HC.Print(reason) end
end

-- The minimap right-click menu, after HammerCore's own settings item.
-- Riders land on their mounts. Everyone else, and anyone in combat, gets settings.
local function opensStable()
	return ns.MountStable and ns.Mounts.cfg().stable_minimap and ns.Mounts.CanRide() and not InCombatLockdown()
end
local function leftClick()
	if not opensStable() then return HC.Minimap.OpenSettings(true) end
	if ns.MountStable.IsShown() then ns.MountStable.Close() else ns.MountStable.Open() end
end
-- The tooltip reads this each time it shows.
local leftClickLabel = setmetatable({}, { __tostring = function() return opensStable() and "mount stable" or "settings" end })

local function menuItems()
	local db = ns.db or {}
	local items = {
		{ text = "Speed key", checked = db.enabled and true or false, func = function()
			db.enabled = not db.enabled
			ns.refreshSpeedButton()
			HC.Print("speed key " .. (db.enabled and "on" or "off"))
		end },
		{ text = "Show floating button", checked = db.show_floating_button and true or false,
			func = function() setFloating(not db.show_floating_button) end },
		{ text = "Re-centre button", func = resetPosition },
	}
	if ns.MountStable then
		table.insert(items, 1, { text = "Mount stable", func = ns.MountStable.Open })
	end
	return items
end

-- Highlights for HammerCore's What's new window, newest first. Every
-- CurseForge release gets an entry, fixes included (Kevin, 2026-11-09);
-- HammerCore's tools/whatsnew_check.py fails the release without one. A
-- `page` adds a button that opens that settings page.
local WHATS_NEW = {
    { version = "2.2.1", date = "2027-01-02", items = {
        { title = "A stable of your own", text = "Click Mounts or the minimap button to open the Stable, and drag a corner to fit more of your herd. Shift-P still opens Collections.", kind = "improved", page = "Mounts" },
        { title = "Quiet rides", text = "The mount card is off now. Turn on Show mount card in Mounts settings to have your say when Speedster picks.", kind = "improved" },
        { title = "Keep your gold", text = "Your next riding skill sits at the top of the Stable until you've learned it. Paladins and warlocks see their class quest first.", kind = "improved", client = "forever" },
        { title = "Class mounts", text = "Mounts for other classes move to Out of reach, and ones that need a profession say so.", kind = "fix", client = "retail" },
    } },
    { version = "2.2.0", date = "2027-01-01", items = {
        { title = "Theme gallery", text = "Pick your theme from pictures on the new Themes page, or have a random one from just one group.", kind = "improved" },
        { title = "Riding discounts", text = "The riding skill card shows your 10% off, and Skyborne get it at any standing.", kind = "improved", client = "forever" },
    } },
    { version = "2.1.2", date = "2027-01-01", items = {
        { title = "General tweaks", text = "New scenes for the themes.", kind = "improved" },
    } },
    { version = "2.1.1", date = "2026-12-31", items = {
        { title = "General tweaks", text = "More little scenes in the settings window themes.", kind = "improved" },
    } },
    { version = "2.1.0", date = "2026-12-31", items = ns.Client.retail and {
        { title = "Speedster rides on Retail", text = "Tap your speed key to mount up, or for your class's best dash on the move. Hold it for the mount wheel.", kind = "new", page = "Mounts" },
        { title = "Patch-up on the go", text = "Name a repair mount and it turns up when your gear wears thin.", kind = "new", page = "Mounts" },
        { title = "Dressed for the ride", text = "Twelve new themes for the settings window. Pick yours from Theme at the bottom.", kind = "new" },
    } or {
        { title = "Now on Retail too", text = "Same wheel, same Stable. Your Forever mounts have been told not to be jealous.", kind = "new" },
        { title = "Room for the whole herd", text = "The Stable has an icon grid now. Right-click a mount to ride it.", kind = "new" },
        { title = "Dressed for the ride", text = "Twelve new themes for the settings window. Pick yours from Theme at the bottom.", kind = "new" },
    } },
    { version = "2.0.0", date = "2026-12-29", items = {
        { title = "Saddle up", text = "Your speed key rides mounts now. Tap it while standing outdoors and you're off. Tap again to hop down.", kind = "new", page = "Mounts" },
        { title = "Wheel of steeds", text = "Hold the speed key to open the mount wheel. Point at a family and its mounts fan out. Let go to ride.", kind = "new", page = "Mounts" },
        { title = "It learns", text = "Ride the same mount in a zone a few times and Speedster remembers. Or set one yourself for a zone, your group or everywhere.", kind = "new" },
        { title = "I'll have what they're having", text = "Target a mounted player and tap your speed key to ride the same mount, or your closest match.", kind = "new", page = "Mounts" },
        { title = "Show ponies", text = "Every mount you own gets its moment on stage in the Stable. Star it, then choose the zones it rides in, even ones you haven't reached yet.", kind = "new" },
        { title = "Horse shopping", text = "See the mounts you don't have yet, with what they cost, what they need and who sells them. Click the seller for a pin on your map.", kind = "new" },
    } },
    { version = "1.7.0", date = "2026-12-28", items = {
        { title = "Soft launch", text = "Six new icon styles for the floating button and the Dash and Stopwatch reminders. Soft has rounded corners and a gentle shadow. No effect on speed, sadly.", kind = "new", page = "Visibility" },
        { title = "Meet the family", text = "Everything else from the same forge, on one page. Point at a card to flip it over, click it for the CurseForge link.", kind = "new", page = "More addons" },
        { title = "Mind the gap", text = "Hidden Travel Form and Ghost Wolf settings no longer leave an empty hole on the Speed page.", kind = "fix", page = "Speed" },
    } },
    { version = "1.6.0", date = "2026-12-13", items = {
        { title = "Dress up the button", text = "Pick the floating button's border under Visibility > Button outline: Speedster, Blizzard-style, None, or Masque. With Masque enabled, choose Masque there and pick a skin in /msq.", kind = "new", page = "Visibility" },
        { title = "Matching reminders", text = "With Masque enabled, Use Masque for movement reminders skins the Dash and Stopwatch icons too, so the whole outfit matches.", kind = "new", page = "Visibility" },
    } },
    { version = "1.5.0", date = "2026-11-18", items = {
        { title = "Time to zoom", text = "Equip Nifty Stopwatch and turn it on under Speed > Items to use it from your speed key when it’s ready.", kind = "new", page = "Speed", tab = "Items" },
        { title = "Ready when you are", text = "Dash and the Stopwatch can pop up while you’re running and ready to use. Click either icon to use its action. Drag the gold grip to move the bar, or preview it under Visibility.", kind = "new", page = "Visibility" },
    } },
    { version = "1.4.4", date = "2026-11-17", items = {
        { title = "Cats get a second gear", text = "Dash once, then press again for your outdoor form. Outside combat, Dash on cooldown is skipped; during combat, a failed Dash no longer traps the next press. The key and floating button share the step.", kind = "fix", page = "Speed" },
    } },
    { version = "1.4.3", date = "2026-11-15", items = {
        { title = "Zoom, without the furniture", text = "The on-screen speed button starts off for new settings. Enable it on Visibility if you want it; existing choices are kept.", page = "Visibility", kind = "improved" },
        { text = "“Why is this settings input box not inputtable?” Excellent question. You can now type values beside settings sliders.", kind = "improved" },
    } },
    { version = "1.4.2", date = "2026-11-14", items = {
        { title = "Cats can swim. Seals do it better.", text = "Swimming takes Aquatic Form first, even from Cat Form. Dash stays on dry land; Walk on Air still gets first dibs while falling outside combat.", kind = "fix", page = "Speed" },
    } },
    { version = "1.4.1", date = "2026-11-14", items = {
        { title = "Cat got your speed key?", text = "Already in Cat Form? Press your speed key to Dash. Walk on Air still gets first dibs while falling outside combat. Toggle Use Dash in Cat Form on Speed.", kind = "new", page = "Speed" },
    } },
    { version = "1.4.0", date = "2026-11-13", items = {
        { title = "Find your speed key", text = "Key Bindings is second in the rail. Choose Speed key for your main key; optional utility actions have separate keys. Conflicts now offer Replace before taking a key.", page = "Key Bindings" },
        { title = "Clearer movement settings", text = "Speed shows your current key with Set key or Change, plus a fitted read-only macro. Search finds available preferences and individual binding actions, even after learning spells.", page = "Speed" },
        { title = "Floating button", text = "Visibility keeps the floating button, flight hiding and position reset together. Re-centre button keeps your other settings and bindings.", page = "Visibility" },
    } },
	{ version = "1.3.0", date = "2026-11-10", items = {
		{ title = "Hide on flights", text = "The floating button gets out of the way while you're on a flight path and comes back when you land. Turn it off on Visibility.",
			page = "Visibility" },
		{ title = "Minimap menu", text = "Right-click the minimap button for settings, the speed key, the floating button and its position.",
			kind = "improved" },
		{ title = "Settings search", text = "Type in the box at the top of settings to jump straight to any setting.",
			kind = "improved" },
	} },
	{ version = "1.2.0", items = {
		{ title = "What's new", text = "This window, shown once after an update, with news from any other Consecrated Hammer addons you use. Reopen it with /speedster whatsnew or from the What's new page.",
			page = "Visibility" },
		{ title = "A fresh coat of paint", text = "Settings got a new look: tabs, two columns, switches, and a What's new page with every release.",
			kind = "improved" },
		{ title = "Key bindings", text = "Your speed key and extra movement actions share one tidy bindings page.",
			kind = "improved", page = "Key Bindings" },
		{ title = "Support links", text = "Discord and Buy me a coffee sit at the bottom of the settings window. Hide them on Visibility.",
			kind = "improved", page = "Visibility" },
		{ title = "Speed page icons", text = "Each section has its own icon, and racial settings only show for races that have one.",
			kind = "improved", page = "Speed" },
	} },
	{ version = "1.1.0", date = "2026-11-05", items = {
		{ title = "Walk on Air", text = "Your normal speed key and floating button can cast it while you're falling outside combat. Off until you turn it on.",
			page = "Speed" },
	} },
	-- History: written after the fact for releases from before What's new.
	{ version = "1.0.0", date = "2026-10-28", history = true, items = {
		"Speedster is now a WoW Forever addon, and the licence links work.",
	} },
	{ version = "0.5.0", date = "2026-09-26", history = true, items = {
		"A lore quiz: the quest marker on the About page, or /speedster quiz.",
		"The same core commands and settings layout as every Consecrated Hammer addon.",
	} },
	{ version = "0.4.1", date = "2026-09-18", history = true, items = {
		{ text = "WoW Forever support: one key for the fastest way to move.", page = "Speed" },
	} },
}

HC:Init({
	name = "Speedster",
	command = "speedster",
	savedVariable = "SpeedsterDB",
	db = function() return ns.db end,
	icon = "Interface\\AddOns\\Speedster\\textures\\Speedster",
	-- Painted window themes; the player picks in the settings footer.
	skins = { default = "ivy" },
	legacy = {
		startupMessage = "show_startup_message",
		minimap = "show_minimap_button",
		minimapAngle = "minimap_angle",
	},
	clientLabel = function() return ns.Client.retail and "Retail" or "WoW Forever" end,
	minimap = { menu = menuItems, leftClick = leftClick, leftClickLabel = leftClickLabel },
	-- Takeoff and landing only, for Hide on flights; no flight times.
	flights = { estimates = false },
	toggle = { help = "Show or hide the floating button", run = function() setFloating(not ns.db.show_floating_button) end },
	resetPosition = resetPosition,
	status = function()
		return table.concat({
			"Speed key: " .. (ns.db.enabled and "on" or "off"),
			"Key: " .. ns.getBindingText(),
			"Floating button: " .. (ns.db.show_floating_button and (ns.hiddenForFlight() and "hidden for the flight" or "shown") or "hidden"),
		}, "\n")
	end,
	diagnostics = function() return ns.BuildDiagnosticReport() end,
	whatsNew = WHATS_NEW,
	about = {
		note = "TRAVEL ADVISORY",
		tips = tips,
		action = "Hurry up",
	},
})

HC.Flights:OnTakeoff(function() ns.setOnFlight(true) end)
HC.Flights:OnLanding(function() ns.setOnFlight(false) end)

HC.Commands:Add({ name = "bind", args = "[key]", section = "Speed", help = "Bind the speed key (default NUMPADMINUS)",
	run = function(args)
		local ok, result = ns.bindKey(args)
		if ok then
			HC.Print(("bound speed key to %s"):format(GetBindingText(result, "KEY_") or result))
		else
			HC.Print(result)
		end
	end })
HC.Commands:Add({ name = "macro", section = "Speed", help = "Print the current speed macro",
	run = function()
		local macro = ns.getMacro()
		if macro == "" then return HC.Print("no speed macro yet for this class and level") end
		HC.Print("speed macro:")
		for line in macro:gmatch("[^\n]+") do print(line) end
        local bank = ns.movementBank
        if bank and bank:GetAttribute("dash-enabled") then
            HC.Print("prepared outdoor form action (shared Dash step):")
            print(bank:GetAttribute("forms-macro") or "")
            HC.Print("next Cat step: "..(bank:GetAttribute("dash-spent") and "outdoor form" or "Dash attempt; skipped on cooldown outside combat"))
        end
	end })
HC.Commands:Add({ name = "mount", section = "Mounts", help = "Say which mount the speed key rides here, and why",
	run = function() HC.Print(ns.Mounts.Explain()) end })
HC.Commands:Add({ name = "wheel", section = "Mounts", help = "Open the mount wheel",
	run = function() ns.MountWheel.Open(false) end })
HC.Commands:Add({ name = "practice", args = "[mine]", section = "Mounts", help = "Turn practice mode on or off",
	run = function(args)
		local M, mine = ns.Mounts, args == "mine"
		if args ~= "" and not mine then return HC.Print("usage: /speedster practice [mine]") end
		-- Asking for just your own while practising with every mount switches over.
		M.SetPractice(not M.InPractice() or mine and not M.PracticeOwn(), mine)
		HC.Print("practice " .. (ns.Mounts.InPractice() and "on: tap or hold your speed key. Nothing is ridden or saved" or "off"))
		ns.refreshOptions()
	end })
HC.Commands:AddAction({ section = "Speed", usage = "Press your speed key", help = "Ride, or use the fastest known movement" })
HC.Commands:AddAction({ section = "Mounts", usage = "Hold your speed key", help = "Open the mount wheel" })
HC.Commands:AddAction({ section = "Mounts", usage = "Right-click the floating button", help = "Open the mount wheel, Stable, settings or menu" })
HC.Commands:AddAction({ section = "Speed", usage = "Click the floating button", help = "Use the speed key" })
HC.Commands:AddAction({ section = "Speed", usage = "Shift-drag the floating button", help = "Move it" })
