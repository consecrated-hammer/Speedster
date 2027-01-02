# Speedster

**One key for the fastest way to get around.**<br>_Go zoom-zoom!_

[![Retail](https://img.shields.io/badge/retail-supported-4c9a7a?style=flat-square)](https://www.curseforge.com/wow/addons/speedster) [![WoW Forever](https://img.shields.io/badge/wow%20forever-supported-4c9a7a?style=flat-square)](https://www.curseforge.com/wow/addons/speedster) [![Release](https://img.shields.io/github/v/release/consecrated-hammer/Speedster?style=flat-square&color=4c9a7a&label=release)](https://github.com/consecrated-hammer/Speedster/releases) [![License](https://img.shields.io/badge/license-GPL--3.0-4c9a7a?style=flat-square)](https://github.com/consecrated-hammer/Speedster/blob/main/LICENSE.txt)

[![Discord](https://img.shields.io/badge/discord-join-5865F2?style=flat-square&logo=discord&logoColor=white)](https://discord.gg/z3xKxRygDc) [![GitHub](https://img.shields.io/badge/github-source-6e7681?style=flat-square&logo=github&logoColor=white)](https://github.com/consecrated-hammer/Speedster) [![Buy Me a Coffee](https://img.shields.io/badge/buy%20me%20a%20coffee-support-FFDD00?style=flat-square&logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/consecratedhammer)

Questions, bugs or ideas? Come say hi on the [Consecrated Hammer Discord](https://discord.gg/z3xKxRygDc). Bug reports go in `#bug-reports`, or you can open a [GitHub issue](https://github.com/consecrated-hammer/Speedster/issues).

---

Speedster puts your fastest way to get around on one key. Press it and you get the right mount, form or spell for where you are, built from the mounts you own and the spells you know. It works on Retail and WoW Forever, and was originally inspired by MountsJournal's keybindable movement macro.

![The mount wheel, with a family of sabers fanned out](.github/images/mount-wheel.png)

![The Stable on Retail, with a mount on its stage above the icon grid](.github/images/stable.jpg)

## What it does

- **Rides your mounts.** Tap the key while standing outdoors to mount, and tap again to get off. Hold it to open the mount wheel. Speedster learns which mount you like where.
- **Builds the macro for you**, from your class and known spells, and rebuilds it when you learn something new.
- **Picks the right form for druids.** Aquatic Form while swimming, Cat Form indoors, and Travel Form outdoors (or Flight Form where you can fly, once you have it).
- **Cats get a second gear.** In Cat Form outdoors, attempt Dash once, then press again for Travel Form (or Flight Form where allowed). Outside combat, an unavailable Dash is skipped immediately; during combat, a failed Dash still lets the next press advance. The key and floating button share the step, which resets when you leave Cat. Requires learned/enabled travel and Dash; indoors or without travel, the existing Cat/Dash action remains. Swimming and falling priorities stay intact. Turn Use Dash in Cat Form off for ordinary form selection.
- **Covers the other speed classes too:** Shaman Ghost Wolf, Hunter Aspect of the Cheetah, Rogue Sprint and Mage Blink.
- **Extra movement keys.** Spells you know from the list below each get their own key, so they don't fight with the main one:
  - Druid Dash
  - Hunter Aspect of the Pack (with a daze warning)
  - Mage Slow Fall and Priest Levitate (these use Light Feathers)
  - Shaman Water Walking (uses Fish Oil)
  - Paladin Blessing of Freedom, cast on yourself
  - Gnome Escape Artist
  - Skyborne Walk on Air and, for Windshapers, Skysight
- **An optional floating button** you can click instead of using a key. It starts disabled; enable it on Visibility.

## Getting started

1. Install, then type `/speedster` for settings.
2. On **Key Bindings**, choose **Speed key** under **Primary speed key**, then press a keyboard key, mouse button or wheel. Shift, Ctrl and Alt combinations work too. Nothing is bound until you choose it.
3. On **Speed**, choose any class or racial preferences. The read-only **Current macro** shows what Speedster generates; there's nothing to copy. **Visibility** controls the floating button and minimap.

Enable **Use Nifty Stopwatch** under **Speed > Items** while it's equipped to use a ready Stopwatch
from the same key or floating button. Walk on Air still comes first while
falling. The key skips the Stopwatch in combat, while swimming or mounted, and
during a taxi flight. Turn on **Show movement reminders** to see ready icons for
the Stopwatch and Cat Form Dash while running outside combat. Left-click a
live icon to use the action it shows.
Drag the grip above the icons to move the bar. **Visibility > Preview reminder
bar** lets you position it while standing still, and the controls there set
the direction, icon size and grip visibility.

**Visibility** has a set of icon styles for the floating button and the movement
reminders, such as Soft, Thin and Class colour. With Masque enabled, it can skin
each of them independently. Choose their skins in `/msq`.

## Mounts

Tap the speed key to ride, hold it for the wheel. On the move, indoors, in water or in combat the key does your class movement as before.

- **The wheel.** Point at a family, such as horses or sabers, and its mounts fan out. The one you're pointing at turns in the middle, and a note beside it gives its speed, how often you've ridden it and where it's remembered. Let go of the key to ride it, or let go in the centre and use the mouse. The star and die at the top is for random picks, and opens into any mount or favourites only. With eight mounts or fewer they all sit on the ring. Right-clicking the floating button opens it too, or your Stable, settings or a menu if you choose that under **Right-click opens** on Visibility. The X in the middle or Escape closes it, and the cog opens your Stable.
- **Remember it.** Scroll to choose what happens to your pick, or click the middle of the wheel: **Just this once**, **Always in this zone**, **Always in groups** or **Everywhere else**. The note and the middle both spell out what each one does. A group's mount comes first, then the zone's, then the one for everywhere. Picking a mount while you're moving remembers it without stopping you.
- **Learning.** Ride the same mount three times in a row in a zone and it becomes that zone's mount. Until then Speedster picks from where, when and with whom you've ridden each one. It learns from every mount you call yourself too, whether from your action bars, a macro or the mount journal, including when you swap straight from one mount to another.
- **Your choices.** The **Choices** tab shows what a tap will pick, in order: your group's mount, this zone's, then the one for everywhere else. Below that is every zone Speedster remembers. Change its mount, add another zone, or click the cross to forget it, with **Undo** if you didn't mean to.
- **The card.** Turn on **Show mount card** in Mounts settings to have Speedster ask about a new place. Choose **Always here**, **Pick another**, the x to stop it asking there or to turn the card off for good, or carry on and nothing's set. It stays for 8 seconds after you mount. Once you've answered, it doesn't ask again in that place.
- **Match a friend.** Target a mounted player and tap to ride the same mount. If you don't have it, Speedster picks one of yours from the same family, or your usual mount. Copied rides don't change what it has learned.
- **The Stable.** Drag the top of the window to move it, or the bottom-right corner to fit more mounts. Speedster remembers both, and **Default size** puts it back. The gallery shows every mount you own, with the chosen one on a stage. Drag to turn it, or press play to let it turn by itself. Click a star to make a favourite, or the eye to keep a mount from ever being picked. Right-click a mount to ride it straight away, or for the same choices in a menu. Drag one to an action bar to keep it handy, or click the link icon for its Wowhead page, ready to copy.
- **Blizzard's mount journal.** By default, clicking Mounts or using the Mount Journal keybind opens the resizable Stable in its own window. Shift-P opens Collections on your last tab, even if that was Mounts. The book on the stage opens Blizzard's mount journal for this visit. In **Mounts > Mount journal** you can choose **Add a Stable button** or **Leave it alone**. Left-clicking the minimap button opens the Stable once you can ride, and the minimap menu and wheel do too.
- **Icons or cards.** The icon beside the sort switches between a compact icon grid and cards. Retail starts on icons and WoW Forever on cards.
- **Repairs on the road (Retail).** Under **Mounts > Repairs**, turn on **Repair mount when worn** and choose the mount and how worn your gear gets first. The speed key then rides that mount ahead of your usual one until you've repaired. It starts off, at 30%.
- **Set the scene.** Each family has its own homeland behind it. The gear swaps that for the stable, or for nothing. It also makes random pick the chosen mount 2, 3 or 5 times as often, and shows the share it gets.
- **Your history.** One of yours shows how often you've ridden it, the places it's your mount for, and how close it is to being remembered where you are. If you can't ride it yet, it says what you still need.
- **At a glance.** Point at the "i" for a mount's type, speed, family, faction and expansion. For your own it adds your rides, its share of random picks, and where it came from.
- **Saving up (WoW Forever).** The top of the Stable shows your next riding skill, its price, the level it needs, your trainer, and how close your gold gets you. It goes once you've learned both, or turn off **Show next riding skill** in Mounts settings. Point at it for the discount. Paladins and warlocks see their class quest and level progress first. Pick **Train instead** to see the trainer and gold price.
- **Where to ride.** Pick a mount in the Stable and choose its places: the zone you're in, groups, everywhere else, or any other zone in the world, even one you haven't reached yet.
- **Mount shopping.** **Filters > Not owned yet** shows the mounts you could still get. On Retail that's with where each one comes from. On WoW Forever you also get the price, who sells them, and only the requirements you haven't met. Each card has the first thing in your way. Point at the price for your reputation discount, and click the seller for a pin on your map.
- **Out of reach (WoW Forever).** **Filters > Out of reach** is for window shopping: the other faction's mounts, other classes' mounts, the original epics retired back in patch 1.4, and ones that aren't in Forever yet. Each says which.
- **Finding mounts.** Click a gold icon for a family or the star for favourites, and open **Filters** for collection, speed, zone, not ridden yet and benched. You can search by name, and sort by favourites, most ridden, fastest or name.

The **Mounts** settings page covers the default choice, copying your target, learning, the wheel and the journal. Use the Stable for favourites, benched mounts and everything Speedster remembers. Turn off **Ride mounts with the speed key** to leave mounts out of it.

## Commands

| Command | What it does |
| --- | --- |
| `/speedster` | Open settings |
| `/speedster bind [KEY]` | Bind the speed key (leave the key blank for `NUMPADMINUS`) |
| `/speedster macro` | Print the current speed macro |
| `/speedster toggle` | Show or hide the floating button |
| `/speedster mount` | Say which mount the speed key rides here, and why |
| `/speedster wheel` | Open the mount wheel |
| `/speedster practice [mine]` | Turn practice mode on or off, with every mount or just yours |
| `/speedster reset position` | Move the floating button back |
| `/speedster whatsnew` | Show what's new in recent releases |
| `/speedster whatsnew reset` | Bring back the What's new popup and "!" (for testing) |

Every Consecrated Hammer addon also has `help`, `version`, `about`, `debug`, `startup`, `minimap`, `reset settings` and `quiz`.

Shift-drag the floating button to move it.

Left-click the minimap button for your Stable, or for settings if you can't ride yet. **Mounts > Open from the minimap button** makes it always open settings. Right-click for a quick menu: settings, your mount stable, the speed key on or off, the floating button and **Re-centre button**. **Minimap right-click** on Visibility makes it open settings instead.

## Settings worth knowing

Settings are on four pages: **Mounts**, **Speed**, **Key Bindings**, then **Visibility**.
Settings open on **Mounts** the first time, then on the last page you used.
The **Speed key** row shows your binding or **Not set**. **Set key** or **Change** opens Key Bindings. Class and
racial preferences belong to the primary speed key; **Optional utility keys**
cast their named spell independently, even with the primary macro disabled.
Only learned utility spells appear in the available pool. Existing bindings
remain listed if a spell becomes unavailable, so you can remove them.

Click an active binding to replace it, or its **x** to remove every key for
that action. **Clear all** removes only Speedster bindings after confirmation.
If a chosen key is already used, settings offer **Replace** before taking it.
Bare left/right clicks need a modifier. The `/speedster bind` shortcut keeps
its existing immediate replacement behaviour and reports the old action.
Binding changes are unavailable in combat; movement and floating-button
changes wait until combat ends.

Class and racial controls hide with the primary macro disabled; search still
finds available preferences and highlights **Enable speed key**. A saved
preference remains available to switch off if spell data is temporarily missing.


- **Use Travel Form outdoors** (druids) is on the Speed page. Turn it off and the macro sticks to Aquatic Form in water and Cat Form everywhere else.
- **Use Ghost Wolf** (shamans) is on the Speed page too, if you'd rather not have it on your key.
- **Walk on Air while falling** is available on the Speed page once you know the
  Skyborne racial. It starts off. Enable it to use Walk on Air from your normal
  speed key or floating button while falling outside combat. Otherwise the key
  keeps its normal class movement action. Your separate Walk on Air key remains
  available, including in combat. Falling alone never casts the spell.
  While falling outside combat, a failed Walk on Air cast (including cooldown)
  does not fall back to a class spell on that same press.

- **Hide on flights** is on the Visibility page and starts on. The floating button hides from takeoff to landing on a flight path, then comes back.
- **Themes**, in the settings menu, has twelve looks to choose from, or **Random**. On WoW Forever it starts matched to your race.
- Lost a setting? Type in the search box at the top of the settings window.

## Limits

- **Nothing to press until you learn something.** If your class has no supported speed spell yet, the macro stays empty until you learn one.
- **Mounts differ by game.** Flying, swimming and the under water choice are on Retail. Riding costs and the 60% and 100% speeds are on WoW Forever.

## Licence

GPL v3, see [LICENSE.txt](https://github.com/consecrated-hammer/Speedster/blob/main/LICENSE.txt).
