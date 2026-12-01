extends RefCounted

const Rules = preload("res://src/judgement_rules.gd")
# Integer quarter-percent units avoid rounding every individual note.
const VALUE := {"perfect+": 404, "perfect": 400, "good": 101, "miss": 0}
var weights: Dictionary = {}
var results: Dictionary = {}
var counts := {"perfect+": 0, "perfect": 0, "good": 0, "miss": 0}
var total_weight := 0
var earned_units := 0
var combo := 0
var max_combo := 0

func configure(notes: Array) -> void:
	weights.clear()
	results.clear()
	total_weight = 0
	earned_units = 0
	combo = 0
	max_combo = 0
	for rating in counts: counts[rating] = 0
	for note in notes:
		var type := Rules.kind(note.type)
		if type == "line": continue
		var weight := 1 if type == "slide" else 4
		weights[note.id] = weight
		total_weight += weight

func record(id: int, rating: String) -> bool:
	if results.has(id) or not weights.has(id) or not VALUE.has(rating): return false
	results[id] = rating
	counts[rating] += 1
	earned_units += weights[id] * VALUE[rating]
	combo = 0 if rating == "miss" else combo + 1
	max_combo = maxi(max_combo, combo)
	return true

func score() -> int:
	if total_weight == 0: return 0
	return int(1000000 * earned_units / (total_weight * 400))

func grade() -> String:
	var value := score()
	for entry in [[1008000, "EX+"], [1000000, "EX"], [980000, "S+"], [950000, "S"],
		[900000, "A+"], [850000, "A"], [800000, "B"], [700000, "C"], [600000, "D"], [500000, "E"]]:
		if value >= entry[0]: return entry[1]
	return "F"

# Running chart status, not just the current streak after the last Miss.
func combo_status() -> String:
	if counts["miss"] > 0: return "Combo"
	if counts["good"] > 0: return "F.Combo"
	return "P.Combo"

# Clear Rate needs a chart/game rule; do not invent a passing threshold.
func achievement(clear_passed: Variant = null) -> String:
	if results.size() != weights.size() or weights.is_empty(): return ""
	if counts["perfect+"] == weights.size(): return "†All Perfect†"
	if counts["perfect+"] + counts["perfect"] == weights.size(): return "All Perfect"
	if counts["miss"] == 0: return "Full Combo"
	if clear_passed is bool: return "Clear" if clear_passed else "Fail"
	return ""
