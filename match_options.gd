extends RefCounted

const ORIGINAL := "The Arena"
const TEMPLE := "Four Shrines"
const JUNGLE := "Overgrowth"
const MAPS := [ORIGINAL, TEMPLE, JUNGLE]
const SIZES := [2, 4, 6, 8, 10, 12, 16]
# The most players each map has room for.
const ROOM := {ORIGINAL: 10, TEMPLE: 16, JUNGLE: 16}
# Bot aim tuning, weakest first. Insane is the original bot behavior.
const BOT_DIFFICULTIES := ["Easy", "Normal", "Heroic", "Insane"]

static func modes(map_name: String) -> Array:
	match map_name:
		TEMPLE: return ["Slayer","Oddball","Capture the Flag"]
		JUNGLE: return ["Death Match","Team Death Match","Oddball","Capture the Flag"]
	return ["Death Match","Team Death Match"]

static func valid(map_name: String, mode: String, size: int) -> bool:
	return map_name in MAPS and mode in modes(map_name) and size in SIZES and size <= ROOM[map_name]
