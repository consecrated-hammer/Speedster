# Development workflow

Develop only from this Git clone. Speedster runs on both clients: Retail loads
`Speedster.toc` and WoW Forever loads `Speedster_Camelot.toc`. Keep their versions
the same.

What differs between them is in files ending `_Retail.lua` or `_Forever.lua`, and
each TOC loads only its own. `SpeedsterClient_*.lua` has each class's movement
spells, the extra keys and the mount families. `SpeedsterMountLore_*.lua` has where
a mount comes from. Everything else is shared and asks `ns.Client`.

Settings, commands, chat and the minimap button come from HammerCore,
vendored under `Libs/HammerCore`. Never edit that copy; change HammerCore,
commit, then run `python3 ../HammerCore/tools/sync.py .`.

Run the tests (Lua 5.1), then stage a `-devN` build for both clients:

```sh
docker run --rm -v "$PWD:/r:ro" -w /r nickblah/lua:5.1-alpine sh -c \
  'for t in tests/test_*.lua; do lua "$t" || exit 1; done'
python3 ../HammerCore/tools/check.py .
python3 ../HammerCore/tools/toc_check.py .
python3 ../HammerCore/tools/whatsnew_check.py .
python3 ../HammerCore/tools/stage.py .
```

Confirm the loaded version in game with `/speedster version`. Releases are
tagged from `main` only.

The settings inventory and audit are in [SETTINGS-UX.md](SETTINGS-UX.md).
The test glob includes search ownership, dynamic spell availability, binding
conflicts, keyboard/mouse/wheel capture and saved-setting compatibility.
Archive the installed runtime folder locally before staging for rollback;
never touch WTF or SavedVariables. Staging and Syncthing delivery do not prove
which build is loaded in game.


## Dash / form action bank

The main key and floating button share one SecureHandlerStateTemplate bank.
Out-of-combat Lua prepares Dash-first and ordinary-form payloads, a dynamic Cat
condition and cooldown availability. A secure PreClick wrapper selects the
payload in its post-body, after the ordinary falling refresh and before the
protected action. Preparation is installed with SetScript before wrapping,
preserving any template handler. HookScript is deliberately avoided because
native hooks can run after the wrapper returns. The secure wrapper pre-body
returns a non-nil message so its post-body runs.
The restricted snippet uses macro-condition APIs and prepared attributes only;
GetCVarBool and cooldown inspection stay outside it. A useOnKeyDown attribute
keeps native action execution and sequence advancement on the same edge, even
when a CVar change is deferred until combat ends. Utility bindings stay separate.

With travel enabled/learned, the first eligible outdoor Cat press attempts Dash,
then later presses retry ordinary forms until Cat is exited. Failed casts still
advance. Outside combat a known unavailable Dash goes directly to forms.
Combat never performs an arbitrary cooldown-dependent rewrite: its first Dash
attempt may report cooldown, but the following press progresses. Swimming,
falling-racial and Shift-drag actions do not spend the step. Ordinary refreshes
never reset phase or re-register an unchanged state driver. Indoors or without
travel the existing Cat/Dash action remains. API absence retains the legacy
single action and is reported in diagnostics.

Native contracts checked against Blizzard's Classic UI implementation:
[secure wrapper dispatch](https://github.com/Gethe/wow-ui-source/blob/classic_era/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua),
[restricted API whitelist](https://github.com/Gethe/wow-ui-source/blob/classic_era/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/RestrictedEnvironment.lua),
[action click edges](https://github.com/Gethe/wow-ui-source/blob/classic_era/Interface/AddOns/Blizzard_FrameXML/SecureTemplates.lua).
These establish the implementation contract, not Forever runtime proof.
Tests execute the actual snippet with a restricted whitelist, full down/up
click lifecycle, failed-cast model, shared buttons and combat write guards.
Forever acceptance still needs both input paths/CVar settings, combat, rapid
Cat exit/re-entry and confirmation that no blocked-action/taint report appears.

## Mounts

`SpeedsterMounts.lua` decides, `SpeedsterMountWheel.lua` draws the wheel and
card, and `SpeedsterMountOptions.lua` builds the Mounts settings page and the
resizable Stable window. Resizing changes how many mounts fit, never their
size: `Stable.Resize` passes the gallery its width, and the stage artwork stays
716 wide with its dark end carried on to the right.
`SpeedsterMountRiding_Forever.lua` builds the riding skill strip above the
stage. `SpeedsterMountChoices.lua` builds Choices in
the Stable and the notices shared with settings. `SpeedsterMountJournal.lua`
hooks explicit Mounts selections and opens the standalone Stable after the
native tab change. A general Collections open restores the last tab without
calling CollectionsJournal_SetTab. The book bypasses the hook for one visit.

One press of the speed key runs like this:

1. `Begin` settles what the press does on key down. No plan means class
   movement, and stopping before letting go doesn't change that.
2. `Payload` gives the secure button an empty macro, or `/cancelform` for a
   shifted druid or shaman, so the class spell doesn't fire as well.
3. If the key is still down after the hold time, the wheel opens.
4. `Finish` runs on key up, after the secure button. It summons, dismounts or
   passes the release to the wheel, then the class macro goes back.

`PLAYER_REGEN_DISABLED` drops any press, closes the wheel and card, and
restores the class macro before lockdown. Remembered mounts are checked group
first, then zone, then everywhere; one that can't be ridden here gives way to
the next. A mounted player as your target comes before all of that: `M.Copy` reads
their mount from its buff, and a copied ride isn't learned from. Practice uses its own copy of the lists, which is never saved.
It never cancels a form.
Only `/speedster practice` turns it on, and nothing in the settings does.
`/speedster practice mine` limits it to the mounts the character owns, starting
from copies of their favourites and rules. In a `-dev` build it also works on a
flight, on the move or as a ghost.

`tests/client_setup.lua` gives `client_check.py` a stable of mounts and drives
taps, holds and the wheel. It can't prove that a summon works straight after
`/cancelform`, how models sit in the hub, or how the hold feels. Check those in
game.

Retail has no mount family in its data, so `tools/retail_mounts.py` sorts them by
model and writes `SpeedsterMountFamilies_Retail.lua`. Run it after a patch that adds
mounts; until then a new one is a rare breed. Whether a mount flies or swims comes
from its mount type, in `SpeedsterClient_Retail.lua`. Prices, sellers and flavour
text come from the mount journal while you play.

`SpeedsterMountLore_Forever.lua` holds each mount's price, requirements, seller and map
spot, and its item's flavour text from Forever's game data. The mount journal's
own description and source are blank on Forever so far; if Blizzard fills them in,
the description wins and the source covers mounts the file lacks. The seller data comes from AllTheThings' WoW Forever database
(MIT, credited in `THIRD-PARTY.md`), not from vanilla guides. After a Forever
patch, compare it with `.contrib/.db/forever` in their repository and update the
commit in `THIRD-PARTY.md`. Rank has no API here, so it's shown without saying
whether you've met it. Mounts with no known source say so.
Race mount sellers, Skyborne's included, show 10% off from Honored. Player reports
found no more at Revered or Exalted, and nothing for PvP rank. Other sellers show
the list price, because no source confirms a discount there.

`SpeedsterMountStable.lua` draws the Stable gallery and `SpeedsterMountArt.lua` holds
the round icons, emblems and models it shares with the wheel. Its filters only use
what Forever or Speedster really records: family and speed from the mount type,
favourites, and rides. Changing a favourite repaints without sorting, so cards
don't move under the pointer. A new filter is one entry in `FILTERS`; give it
`options` and it gets its own line in the Filters panel. `MountStage.tga` is a generated scene and
`MountMarks.tga` holds the stars, eyes and pins, the gear and the "i", in eight 64 px cells, and
`MountMotion.tga` holds pause and play in two. `MountViews.tga` holds cards, grid, fold and unfold in four. `MountNotes.tga` has the icons beside
the stage's lines, in the same eight-cell layout: lock, coin, gift, horseshoe, die, book, tick, wing.
`MountRowGround`, `MountRowFlying` and their `MountRowEnd` partners are the bands behind the wheel's
rows on Retail. A tile covers 80 units and its art stays inside an 80-unit circle, so turning it never
clips a corner.
Icons are solid gold with a bronze rim, and dark bronze when off.

The stage depends on the mount. One of yours shows rides, places, how close it is
to being learned and any raised chance (`M.Usage`), or the level and riding it still
needs while the journal says it isn't usable. One you could get shows its unmet
needs, price, free quest and seller. An `unreachable` one shows only `Lore.Why`,
with a lock when it belongs to another faction or class.
Practice mounts keep `borrowed`, so they show both of the first two. Coordinates,
discount sums and statistics stay in tooltips. The quote drops from 14 to 12 px,
then hides, if the lines below need the room.

The family backgrounds (`MountScene_<family>.blp`) were made with OpenAI's image
generator. They're cropped to 1024x512 and saved as BLP2 with DXT1, 256 KB each.
The right side stays dark for the text.

`M.SetRule` also keeps who chose a remembered mount in `origins`: `LEARNED` or
`MANUAL`. Rules from before that have none, and Choices leaves them unlabelled.

Random picks are weighted by `chances`. An ordinary mount never comes up twice in
a row, a boosted one can, and `M.Odds` works out the share each gets over time.
The tests compare it with 20,000 picks.

`Lore.Riding` prices the riding a mount still needs, or the next skill when it isn't
given one, which is what the strip at the top of the Stable shows. Trainers and spots come
from AllTheThings, and the prices (100 and 1,000 gold) from three Forever guides that agree.

The family emblems and ring (`textures/MountEmblems.tga`, `MountRing.tga`) were
made with OpenAI's image generator, then cut out and resized. `MountPlaque.tga` and
`MountDivider.tga` are cut from the ring's leather, trim and stud. The pointer,
glow, icon ring and scroll mark were drawn by script.

The settings window's themes come from HammerCore, switched on by `skins` in
`Setup.lua` with Ivy as the default. Each theme gets its own window, so page
builds can run more than once. The Stable window uses `HC.Skin.Own`.
`SpeedsterMountStable.lua` picks its pieces up again
in `content.hcRestore`. The art was made with OpenAI's
image generator, and HammerCore's `tools/build_skins.py` cuts it. It adds about
11 MB to the addon.
