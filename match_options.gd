extends RefCounted

const ORIGINAL := "The Arena"
const TEMPLE := "Four Shrines"
const MAPS := [ORIGINAL, TEMPLE]
# Bot aim tuning, weakest first. Insane is the original bot behavior.
const BOT_DIFFICULTIES := ["Easy", "Normal", "Heroic", "Insane"]

static func modes(map_name: String) -> Array:
	return ["Slayer", "Oddball", "Capture the Flag"] if map_name == TEMPLE else ["Death Match", "Team Death Match"]

static func valid(map_name: String, mode: String, size: int) -> bool:
	return map_name in MAPS and mode in modes(map_name) and size in [2,4,8,10] and (map_name != TEMPLE or size <= 8)
