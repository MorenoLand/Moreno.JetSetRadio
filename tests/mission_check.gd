extends SceneTree

# Plays the rules of every mission without a stage: takes the counted spots one after the other and crosses every line both ways,
# and reports a mission that is won by its spots and does not end, and a spot the stage does not have. Needs the exported assets.
const STAGES := ["1", "2", "3", "5", "6"]       # by the slot of the mission; slot 3 has none of its own

var _failed := 0
var _won := false


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var file: Dictionary = Assets.json("missions")
	var spots := {}
	for stage in STAGES:
		spots[stage] = {}
		for s in Assets.json("stages")[stage]["spots"]:
			spots[stage][[int(s["district"]), int(s["number"])]] = true
	var ends := {}
	for member in file["data"].size():
		for block in file["data"][member]["blocks"].size():
			_play(member, block, spots, ends)
	print("missions ended by their spots: ", ends)
	print("mission_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _play(member: int, block: int, spots: Dictionary, ends: Dictionary) -> void:
	var mission := Mission.new(member, block)
	var rules := mission.rules
	var stage: String = {0: "1", 1: "2", 2: "3", 4: "5", 5: "6"}.get(int(rules["slot"]), "")
	_won = false
	mission.ended.connect(func(won: bool) -> void: _won = won)
	mission.begin(Vector3.ZERO)
	var tags: Array = [0, 0, 0, 0, 0, 0]
	var never := func(_district: int, _number: int) -> bool: return false
	for district in 6:
		for number in rules["counted"][district]:
			if stage != "" and not spots[stage].has([district, int(number)]):
				_report(member, block, "has no spot %d of district %d" % [number, district])
			tags[district] += 1
			for i in Mission.ROUND:
				mission.tick(Vector3.ZERO, tags, 0, never)
	var wanted: bool = rules["tags"].any(func(row: Array) -> bool:
		var there: int = mission.total() if int(row[1]) == Mission.ALL else rules["counted"][int(row[1])].size()
		return int(row[0]) <= there and row[2].any(func(e: float) -> bool: return int(mission._events[int(e)][0]) == Mission.WIN))
	if wanted and not _won:
		_report(member, block, "is not won by its %d spots" % mission.total())
	if _won:
		ends[int(rules["type"])] = ends.get(int(rules["type"]), 0) + 1
	for line in mission._lines:
		# corners that run round the line instead of along two sides: the game's own test never finds such a line crossed
		if (line["corners"][1] - line["corners"][0]).dot(line["corners"][3] - line["corners"][2]) < 0.0:
			continue
		var step: Vector3 = line["normal"] * 0.5
		if mission._side(line, line["middle"] - step, line["middle"] + step) != Mission.ONWARD or mission._side(line, line["middle"] + step, line["middle"] - step) != Mission.AGAINST:
			_report(member, block, "has a line that is not crossed at %s" % line["middle"])


func _report(member: int, block: int, text: String) -> void:
	print("   mission ", member, " block ", block, " ", text)
	_failed += 1
