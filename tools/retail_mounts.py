#!/usr/bin/env python3
"""Sort Retail's mounts into Speedster's families, from the model each one uses,
and list the ones only some characters can ride.

    python3 tools/retail_mounts.py CACHE_DIR [--list FAMILY] [--write]

Downloads Retail's mount tables from wago.tools and the community file list
into CACHE_DIR (skipping any already there), then prints how many mounts land
in each family. --write updates SpeedsterMountFamilies_Retail.lua. Run it after a
content patch; anything newer than the file shows under "Other mounts".
"""
import argparse, collections, csv, pathlib, re, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "SpeedsterMountFamilies_Retail.lua"
TABLES = ("Mount", "PlayerCondition", "MountXDisplay", "CreatureDisplayInfo", "CreatureModelData")
LISTFILE = "https://github.com/wowdev/wow-listfile/releases/latest/download/community-listfile.csv"

# Folders whose names fool the rules below, checked by eye.
FOLDERS = {
    "kodo": "mammoth mammoth2lavamount mammoth2mount ironhordeelekk hippomount viciousalliancehippo fellessergronn lessergronn hedgehogmount",
    "sea": "seahorse snapdragon snapdragonmount murlocmount",
    "ram": "moosemount2nightmare stormpikebattlecharger earthenpaladinmount",
    "raptor": "zandalaripaladinmount warpstalkermount sabretoothraptormount vicioussabretoothraptor compy crocsunmount",
    "wolf": "frostwolfhowler hordepvpmount",
    "dragon": "warriormount kaijugladiatormount lunarsnakemount netherwingmount",
    "qiraji": "primaldragonflymount flymaldraxxus mothardenwealdmount mothfluffymount devourersmallmount",
    "bear": "magicalowlbearmount viciousowlbearmount progenitorwombatmount",
    "horse": "headlesshorsemanmount2 warlockmount warlockmountshadow alliancepvpmount inariusmount",
    "strider": "roguemount rocmaldraxxusmount",
    "mech": "brewfestmount geargrindermount",
    "magic": "cauldrondrustvarmount fungalstridermount palanquinmount",
    "cat": "dhmount",
    "gryphon": "dhmount2",
}
FOLDERS = {folder: family for family, names in FOLDERS.items() for folder in names.split()}

# First match wins, on the model's folder.
RULES = [
    ("mech", r"mech|rocket|gyrocopter|motorcycle|chopper|shredder|goblinspidertank|goblintrike|trike|juggernaut|flyingmachine|killership|airship|zeppelin|shipmount|skiff|annihilator|crowdpummeler|automatonflier|surfboard|hovercraft|clockwork|felreaver|rocketshredder|dwarvenmech|crystalmech|glider|meatwagon|progenitorbot|mimiron|botmine|goblinhead|warmechano|sleigh|airboat|submarine|drill|racecar|car_|car\b|carmount|scooter|hearthstonemount|chess"),
    ("magic", r"carpet|broom|cloudmount|kite|discus|disc|infernal|elemental|mawguardhand|bookmount|tyrael|ragnaros|headless|lunarlantern|starcarver|tablet|painting|scroll|magemount|arcanegolem|golem|ancientmount|shamanmount|gardenvine|roguemount$|invisible|writhes|broker|faceless|hivemind|voidcreeper|amalgam|gargoyle|cosmicflyer|kareshflyer|kareshroamer|monolith|priestmount|warlockmount|murlocmount|skull|airelemental"),
    ("horse", r"horse(?!shoe)|paladinmount|deathknight|nightmare|charger|steed|unicorn|pegasus|zebra|pony|dkmount|hhmount|donkey|magnificent|swiftwind"),
    ("dragon", r"dragon(?!hawk|turtle)|drake|dragonwhelp|serpent(?!_sea)|nightbane|slitherdrake|velocidrake|wyrm|faeriedragon|infinitedragon|dragonkin|stormdragon|frostwyrm|flymaldraxxus|celestialdragon"),
    ("gryphon", r"gryphon|griffon|wyvern|windrider|hippogryph|chimera|chimaera|wingedlion|dragonhawk|pyrogryph|foxwyvern|rylak|felbat|vampirebat|kaijubat|(^|[^a-z])bat|bat\d*$|batmount|owlbear|moth|manticore|flyer|flier"),
    ("strider", r"cockatrice|hawkstrider|crane|tallstrider|chicken|bird|parrot|phoenix|firehawk|raven|crow|eagle|owl|vulture|turkey|peacock|hawk|falco|rooster|duck|goose|ostrich|penguin|feather|albatross|talon"),
    ("bear", r"bear|panda|yeti|wombat|hedgehog|gronn"),
    ("wolf", r"wolf|worg|hound|fox|hyena|dog|warg|jackal|vulpin|stalkermount|felstalker|vulpera|devourer|darkhound|huntermount|mauler|soulhound"),
    ("cat", r"saber|sabre|tiger|panther|lion|\bcat|cat\d*mount|catmount|catsky|lynx|puma|leopard|sabertooth(?!raptor)|onyxpanther|monkmount|quilin|firecat|suramar|warriormount|roguemount|harronircat|automatonlion|goldenking|cheetah"),
    ("qiraji", r"silithid|qiraj|scarab|beetle|spider|scorpion|tick|wasp|\bbee|beemount|firebee|firefly|butterfly|gorm|aqir|nerubian|crawler|trilobite|decomposer|snail|slug|mantid|krolusk|crab|fly2?mount|locust|centipede|worm|ravager|chitin|nerub|slime"),
    ("sea", r"ray(?!mond|en|onet|der)|stingray|manaray|netherray|shark|fish|seahorse|hippocampus|otter|jellyfish|aurelid|waterstrider|turtle|tidestallion|sea|whale|sporebat|snapdragon|salamander|toad|frog|eel|squid|trident|dolphin|hippomount|alliancehippo"),
    ("raptor", r"raptor|triceratops|dactyl|pterr|basilisk|crocolisk|lizard|snap|chameleon|warpstalker|brontosaurus|stegodon|falcosaur|direhorn|saur|gecko|kaiju|dino|corehound|snaplizard"),
    ("ram", r"ram(?!p)|goat|talbuk|moose|stag|deer|elk(?!k)|antelope|kirin|alpaca|camel|llama|gazelle|sheep|rabbit|squirrel|dreamstag|gazel|hare"),
    ("kodo", r"kodo|elekk|mammoth|clefthoof|yak|mushan|rhino|boar|elephant|brutosaur|oxmount|ox|bull|musken|giantbeast|bloodtrollfemalebeast|buffalo|pig|hog|swine|thunderlizard|mole|pangolin|rat|monkey|ape|gorilla|tauren|wildebeest|alpine|dhmount|shadebeast|goren|lavabeast|hornbeast|armadillo"),
]
RULES = [(family, re.compile(pattern)) for family, pattern in RULES]

# Models with coded or missing names, and folders that say the wrong thing.
BY_ID = {
    "cat": [403],
    "bear": [],
    "kodo": [1221],
    "mech": [1193, 2144, 2296, 2512],
    "wolf": [1222],
    "dragon": [1223, 1563, 1588, 1589, 1590, 1591, 1607, 1744, 1771, 1786, 1787, 1788, 1789, 1830, 1953, 1954, 1798, 2948, 1240],
    "strider": [1266, 1267],
    "gryphon": [1792, 1346],
    "magic": [1397, 2922],
}
BY_ID = {mount: family for family, ids in BY_ID.items() for mount in ids}
ORDER = ["horse", "wolf", "cat", "bear", "ram", "kodo", "raptor", "dragon", "gryphon", "strider", "sea", "qiraji", "mech", "magic"]


def fetch(cache):
    cache.mkdir(parents=True, exist_ok=True)
    urls = {t + ".csv": f"https://wago.tools/db2/{t}/csv?product=wow" for t in TABLES}
    urls["listfile.csv"] = LISTFILE
    for name, url in urls.items():
        if not (cache / name).exists():
            request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(request, timeout=120) as reply:
                (cache / name).write_bytes(reply.read())


def rows(cache, table):
    with open(cache / (table + ".csv"), encoding="utf-8") as handle:
        yield from csv.DictReader(handle)


def mounts(cache):
    files = {}
    with open(cache / "listfile.csv", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            number, _, path = line.strip().partition(";")
            if path.startswith("creature/") and path.endswith(".m2"):
                files[number] = path.split("/")[1]
    model = {r["ID"]: files.get(r["FileDataID"], "?") for r in rows(cache, "CreatureModelData")}
    display = {r["ID"]: model.get(r["ModelID"], "?") for r in rows(cache, "CreatureDisplayInfo")}
    looks = {}
    for r in rows(cache, "MountXDisplay"):
        looks.setdefault(r["MountID"], display.get(r["CreatureDisplayInfoID"], "?"))
    for r in rows(cache, "Mount"):
        yield int(r["ID"]), r["Name_lang"], looks.get(r["ID"], "?")


CLASSES = ("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK",
           "DRUID", "DEMONHUNTER", "EVOKER")


def locks(cache):
    """Mounts kept to one class, and those that need a profession (a skill line)."""
    conditions = {r["ID"]: r for r in rows(cache, "PlayerCondition")}
    classes, skills = collections.defaultdict(list), collections.defaultdict(list)
    for r in rows(cache, "Mount"):
        condition = conditions.get(r["PlayerConditionID"])
        if not condition:
            continue
        mask = int(condition["ClassMask"])
        if mask:
            if mask & (mask - 1):
                raise SystemExit(f"{r['Name_lang']} is for more than one class, which Speedster can't say yet")
            classes[CLASSES[mask.bit_length() - 1]].append(int(r["ID"]))
        elif int(condition["SkillID_0"]):
            skills[int(condition["SkillID_0"])].append(int(r["ID"]))
    return classes, skills


def family(mount, folder):
    if mount in BY_ID:
        return BY_ID[mount]
    if folder in FOLDERS:
        return FOLDERS[folder]
    return next((name for name, pattern in RULES if pattern.search(folder)), "other")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("cache", type=pathlib.Path)
    parser.add_argument("--list")
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    fetch(args.cache)
    found = collections.defaultdict(list)
    for mount, name, folder in mounts(args.cache):
        found[family(mount, folder)].append((mount, name, folder))
    for name in ORDER + ["other"]:
        print(f"{name:8} {len(found[name])}")
    if args.list:
        folders = collections.defaultdict(list)
        for mount, name, folder in found[args.list]:
            folders[folder].append(f"{name}#{mount}")
        print("; ".join(f"{k}={v[0]}" for k, v in sorted(folders.items())))
    if args.write:
        lines = ["local _, ns = ...", "",
                 "-- Made by tools/retail_mounts.py from each mount's 3D model. Don't edit by hand.",
                 "ns.MountFamilies = {"]
        lines += [f'\t{name} = "{" ".join(str(m[0]) for m in sorted(found[name]))}",' for name in ORDER]
        classes, skills = locks(args.cache)
        lines += ["}", "", "-- Mounts only one class can ride, though the whole account owns them.", "ns.MountClasses = {"]
        lines += [f'\t{name} = "{" ".join(map(str, sorted(classes[name])))}",' for name in CLASSES if classes[name]]
        lines += ["}", "", "-- Mounts that need a profession, by its skill line.", "ns.MountSkills = {"]
        lines += [f'\t[{skill}] = "{" ".join(map(str, sorted(ids)))}",' for skill, ids in sorted(skills.items())]
        OUT.write_text("\n".join(lines + ["}", ""]))


if __name__ == "__main__":
    main()
