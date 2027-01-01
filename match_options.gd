extends RefCounted

const ORIGINAL := "The Arena"
const TEMPLE := "Four Shrines"
const JUNGLE := "Overgrowth"
const SLIPSTREAM := "Slipstream"
const CANYON := "Copperhead"
const MAPS := [ORIGINAL, TEMPLE, JUNGLE, SLIPSTREAM, CANYON]
const SHOTTY_SNIPER := "Shotty/Sniper"
const SHOTTIES_SWORDS := "Shotties & Swords"
const ROCKETS_GRENADES := "Rockets & Grenades"
const HILL := "King of the Hill"
## Red against blue. Everything else is every player for themselves.
const TEAMS := ["Team Death Match","Capture the Flag",HILL]
const GUNS := ["br","pistol","smg","shotgun","sniper","rocket","sword","repeater","crystal"]
## Any gun, drawn again for every life, or every time a weapon spot refills.
const RANDOM := "random"
## A weapon spot left empty.
const NONE := "none"
## What a weapon spot on the map can hold, and the choices for how many seconds it takes to refill.
const SPOT_KINDS := ["br","pistol","smg","shotgun","sniper","rocket","sword","repeater","crystal","frags","stickies","camo",RANDOM,NONE]
const SPOT_SECONDS := [5,10,15,18,20,25,30,35,40,45,60,70,75,90,100,120,180]
## The longest an item takes to return where a mode puts it in place of a weapon.
const PAD_SECONDS := 20
const MOST_GRENADES := 2
## Modes that change what everyone carries. Their maps hold no weapons or grenades of their own,
## unless `pads` names something to put where the weapons would be. The first gun is the one in hand at spawn.
const LOADOUTS := {
	SHOTTY_SNIPER: {"guns": ["sniper","shotgun"], "grenades": 0, "stickies": 0},
	SHOTTIES_SWORDS: {"guns": ["shotgun","sword"], "grenades": 2, "stickies": 0},
	ROCKETS_GRENADES: {"guns": ["rocket","sword"], "grenades": 2, "stickies": 2, "pads": "stickies"}}
const STANDARD := {"guns": ["br","pistol"], "grenades": 2, "stickies": 0}
## Every player for themselves, first to 25 kills.
const FREE_FOR_ALL := ["Death Match","Slayer",SHOTTY_SNIPER,SHOTTIES_SWORDS,ROCKETS_GRENADES]
const SIZES := [2, 4, 6, 8, 10, 12, 16]
# The most players each map has room for.
const ROOM := {ORIGINAL: 10, TEMPLE: 16, JUNGLE: 16, SLIPSTREAM: 16, CANYON: 16}
# Bot aim tuning, weakest first. Insane is the original bot behavior.
const BOT_DIFFICULTIES := ["Easy", "Normal", "Heroic", "Insane"]

static func modes(map_name: String) -> Array:
	match map_name:
		TEMPLE: return ["Slayer",HILL,"Oddball","Capture the Flag",SHOTTY_SNIPER,SHOTTIES_SWORDS,ROCKETS_GRENADES]
		JUNGLE: return ["Death Match","Team Death Match",HILL,"Oddball","Capture the Flag",SHOTTY_SNIPER,SHOTTIES_SWORDS,ROCKETS_GRENADES]
		SLIPSTREAM: return ["Death Match","Team Death Match",HILL,"Oddball",SHOTTY_SNIPER,SHOTTIES_SWORDS,ROCKETS_GRENADES]
	return ["Death Match","Team Death Match",HILL,"Oddball","Capture the Flag",SHOTTY_SNIPER,SHOTTIES_SWORDS,ROCKETS_GRENADES]

## The recorded call that opens a round. Custom modes have none of their own and use Slayer's.
static func announcement(mode: String) -> String:
	var clip := "slayer" if LOADOUTS.has(mode) else mode.to_lower().replace(" ","_")
	return "res://player/audio/announcer/%s.wav" % clip

## Everything a mode decides about weapons, given the `armory()` of its map: the two starting guns, the grenades,
## and what each weapon spot holds and how long it takes to refill. A custom match changes a copy of this.
static func preset(mode: String, spots: Array) -> Dictionary:
	var loadout: Dictionary = LOADOUTS.get(mode,STANDARD)
	var instead: String = loadout.get("pads","")
	var pads := {}
	for spot: Dictionary in spots:
		var kind: String = spot.kind
		var seconds: int = spot.seconds
		if LOADOUTS.has(mode) and kind != "camo":
			if instead.is_empty(): kind = NONE
			elif kind not in ["frags","stickies"]:
				kind = instead
				seconds = mini(seconds,PAD_SECONDS)
		pads[spot.key] = [kind,seconds]
	return {"guns": loadout.guns.duplicate(), "grenades": loadout.grenades, "stickies": loadout.stickies, "pads": pads}

## A custom setup with everything the map lacks or the game does not know replaced by the mode's own. It may come
## from a settings file or another player.
static func clean(custom: Dictionary, mode: String, spots: Array) -> Dictionary:
	var setup := preset(mode,spots)
	var guns = custom.get("guns")
	if guns is Array and guns.size() == 2 and guns.all(func(gun): return gun is String and (gun in GUNS or gun == RANDOM)) \
			and (guns[0] != guns[1] or guns[0] == RANDOM): setup.guns = guns.duplicate()
	for type in ["grenades","stickies"]:
		if custom.get(type) is int: setup[type] = clampi(custom[type],0,MOST_GRENADES)
	var pads = custom.get("pads")
	if pads is Dictionary:
		for key in setup.pads:
			var pad = pads.get(key)
			if pad is Array and pad.size() == 2 and pad[0] is String and pad[0] in SPOT_KINDS and pad[1] is int and pad[1] in SPOT_SECONDS:
				setup.pads[key] = pad.duplicate()
	return setup

## The two guns for one life. A random one is never the same as the other.
static func draw(guns: Array) -> Array:
	var hand := guns.duplicate()
	for i in hand.size():
		if hand[i] == RANDOM: hand[i] = GUNS.filter(func(gun): return gun not in hand).pick_random()
	return hand

static func valid(map_name: String, mode: String, size: int) -> bool:
	return map_name in MAPS and mode in modes(map_name) and size in SIZES and size <= ROOM[map_name]
