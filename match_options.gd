extends RefCounted

const ORIGINAL := "The Arena"
const TEMPLE := "Four Shrines"
const JUNGLE := "Overgrowth"
const SLIPSTREAM := "Slipstream"
const MAPS := [ORIGINAL, TEMPLE, JUNGLE, SLIPSTREAM]
const SHOTTY_SNIPER := "Shotty/Sniper"
const SHOTTIES_SWORDS := "Shotties & Swords"
## Modes that change what everyone carries. Their maps hold no weapons or grenades of their own.
## The first gun is the one in hand at spawn.
const LOADOUTS := {
	SHOTTY_SNIPER: {"guns": ["sniper","shotgun"], "grenades": 0},
	SHOTTIES_SWORDS: {"guns": ["shotgun","sword"], "grenades": 2}}
const STANDARD := {"guns": ["br","pistol"], "grenades": 2}
## Every player for themselves, first to 25 kills.
const FREE_FOR_ALL := ["Death Match","Slayer",SHOTTY_SNIPER,SHOTTIES_SWORDS]
const SIZES := [2, 4, 6, 8, 10, 12, 16]
# The most players each map has room for.
const ROOM := {ORIGINAL: 10, TEMPLE: 16, JUNGLE: 16, SLIPSTREAM: 8}
# Bot aim tuning, weakest first. Insane is the original bot behavior.
const BOT_DIFFICULTIES := ["Easy", "Normal", "Heroic", "Insane"]

static func modes(map_name: String) -> Array:
	match map_name:
		TEMPLE: return ["Slayer","Oddball","Capture the Flag",SHOTTY_SNIPER,SHOTTIES_SWORDS]
		JUNGLE: return ["Death Match","Team Death Match","Oddball","Capture the Flag",SHOTTY_SNIPER,SHOTTIES_SWORDS]
		SLIPSTREAM: return ["Death Match","Team Death Match","Oddball",SHOTTY_SNIPER,SHOTTIES_SWORDS]
	return ["Death Match","Team Death Match",SHOTTY_SNIPER,SHOTTIES_SWORDS]

## The recorded call that opens a round. Custom modes have none of their own and use Slayer's.
static func announcement(mode: String) -> String:
	var clip := "slayer" if LOADOUTS.has(mode) else mode.to_lower().replace(" ","_")
	return "res://player/audio/announcer/%s.wav" % clip

static func valid(map_name: String, mode: String, size: int) -> bool:
	return map_name in MAPS and mode in modes(map_name) and size in SIZES and size <= ROOM[map_name]
