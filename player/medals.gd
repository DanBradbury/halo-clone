extends RefCounted
## Turns the kill feed into medals for the local player. Presentation only: it reads kills the server
## has already announced, and awards no score.

const MULTI_WINDOW_MS := 4500
const MULTI := {2: "DOUBLE KILL", 3: "TRIPLE KILL", 4: "OVERDRIVE", 5: "UNSTOPPABLE", 6: "ANNIHILATION"}
const SPREE := {5: "ON A TEAR", 10: "RAMPAGE", 15: "UNTOUCHABLE", 20: "VECTOR ASCENDANT"}
const CAUSE := {"melee": "BEATDOWN", "sword": "BLADEWORK", "frag_grenade": "FRAG OUT", "gate": "TELEFRAG", "rocket": "DEMOLITION", "sniper": "LONGSHOT"}
const GOLD := Color("#ffd27a")
const SILVER := Color("#d8f8ff")
const CRIMSON := Color("#ff8a6a")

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

## Returns the medals this kill earned as [title, icon cause, badge text, colour].
func record(me: int, killer: int, victim: int, cause: String, now: int) -> Array[Array]:
	var won: Array[Array] = []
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
	if chain > 1: won.append([MULTI[mini(chain, 6)], "", "×%d" % chain, GOLD])
	if SPREE.has(spree): won.append([SPREE[spree], "", str(spree), CRIMSON])
	if first: won.append(["FIRST STRIKE", "", "1", GOLD])
	if victim == nemesis:
		won.append(["PAYBACK", cause, "", CRIMSON])
		nemesis = 0
	if CAUSE.has(cause): won.append([CAUSE[cause], cause, "", SILVER])
	return won
