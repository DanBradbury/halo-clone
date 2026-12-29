extends RefCounted
## Turns the kill feed into medals for the local player. Presentation only: it reads kills the server
## has already announced, and awards no score.

const MULTI_WINDOW_MS := 4500
# The first row of medals.svg runs from two to ten stars.
const MULTI := {
	2: ["DOUBLE KILL", preload("res://player/audio/announcer/double_kill.wav")],
	3: ["TRIPLE KILL", preload("res://player/audio/announcer/triple_kill.wav")],
	4: ["QUAD KILL", preload("res://player/audio/announcer/quad_kill.wav")],
	5: ["PENTA-CRUSH", preload("res://player/audio/announcer/penta_crush.wav")],
	6: ["OBLITERATED", preload("res://player/audio/announcer/obliterated.wav")],
	7: ["UNSTOPPABLE", preload("res://player/audio/announcer/unstoppable.wav")],
	8: ["DOMINATION", preload("res://player/audio/announcer/domination.wav")],
	9: ["LUDICROUS GIBS", preload("res://player/audio/announcer/ludicrous_gibs.wav")],
	10: ["GODLIKE", preload("res://player/audio/announcer/godlike.wav")]
}
const SPREE := {5: "ON A TEAR", 10: "RAMPAGE", 15: "UNTOUCHABLE", 20: "VECTOR ASCENDANT"}
enum Badge { FIRST = 9, PAYBACK, MELEE, SWORD, FRAG, GATE, ROCKET, SNIPER, SPREE, PERFECT }
const CAUSE := {
	"melee": ["BEATDOWN", Badge.MELEE], "sword": ["BLADEWORK", Badge.SWORD],
	"frag_grenade": ["FRAG OUT", Badge.FRAG], "sticky_grenade": ["STICKY KILL", Badge.FRAG], "gate": ["TELEFRAG", Badge.GATE],
	"rocket": ["DEMOLITION", Badge.ROCKET], "sniper": ["LONGSHOT", Badge.SNIPER]
}

var chain := 0
var chain_until := 0
var spree := 0
var first_taken := false
var nemesis := 0

func reset_round() -> void:
	reset_life()
	first_taken = false
	nemesis = 0

func reset_life() -> void:
	chain = 0
	chain_until = 0
	spree = 0

## The last medal takes the most prominent spot in the HUD.
func record(me: int, killer: int, victim: int, cause: String, now: int, perfect := false) -> Array[Dictionary]:
	var won: Array[Dictionary] = []
	if victim == me:
		nemesis = killer if killer != me else 0
		reset_life()
		if killer != me: first_taken = true
		return won
	if killer == victim: return won
	var first := not first_taken
	first_taken = true
	if killer != me: return won
	chain = chain + 1 if now <= chain_until else 1
	chain_until = now + MULTI_WINDOW_MS
	spree += 1
	if CAUSE.has(cause): won.append({"title": CAUSE[cause][0], "cell": CAUSE[cause][1]})
	if victim == nemesis:
		won.append({"title": "PAYBACK", "cell": Badge.PAYBACK})
		nemesis = 0
	if first: won.append({"title": "FIRST STRIKE", "cell": Badge.FIRST})
	if perfect: won.append({"title": "PERFECT", "cell": Badge.PERFECT})
	if SPREE.has(spree): won.append({"title": SPREE[spree], "cell": Badge.SPREE, "count": spree})
	if chain > 1:
		var tier := mini(chain,10)
		var title: String = MULTI[tier][0]
		if chain > tier: title += " ×%d" % chain
		won.append({"title": title, "cell": tier-2, "voice": MULTI[tier][1] if chain == tier else null})
	return won
