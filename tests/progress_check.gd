extends SceneTree
# Plays the story by its rules alone: every mission the garage offers is won with the best rank, until the last one, and again in the next
# round. It must never run dry, everybody must have joined, and a saved game must come back the same.
const LIMIT := 200
const SLOT := 9

var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	var good := str(got) == str(wanted)
	_failed += int(not good)
	print("ok   " if good else "FAIL ", what, ": ", got, "" if good else " instead of " + str(wanted))


func _win(game: Progress, member: int) -> Array:
	# all the parts of a mission in turn; the parts name each other with the events of their start
	var scenes := []
	var block := 0
	for part in 40:
		var mission := Mission.new(member, block)
		mission.begin(Vector3.ZERO)
		if int(mission.rules["type"]) != 6:
			var best: Array = mission.rules["ranks"]
			game.record(member, mission.rules, int(best[-1]) if not best.is_empty() else 1, 5, 0)
			game.finish(member, mission.rules)
		scenes.append(int(mission.rules["scene"]))
		if mission.next_rules < 0:
			break
		block = mission.next_rules
	return scenes


func _run() -> void:
	var game := Progress.new()
	game.slot = SLOT
	_expect("the first lessons go on to the last of their scenes", _win(game, Progress.LESSONS)[-1], 0x15)
	_expect("Gum and Tab are there after them", [game.characters[1], game.characters[2]], [Progress.JOINED, Progress.JOINED])
	var order := []
	for step in LIMIT:
		var asks := game.challenge()
		var member := -1
		if not asks.is_empty():
			member = Progress.member_of(asks[1], asks[2])
		else:
			var town := game.town()
			var uptown := game.uptown()
			if game.round_number > 0:
				break
			for i in town.size():
				if town[i] and (i < 14):
					member = Progress.member_of(Progress.TOWN[i][0], Progress.TOWN[i][1])
			for i in 2:
				if uptown[i]:
					member = Progress.member_of(Progress.UPTOWN[i][0], Progress.UPTOWN[i][1])
		if member < 0:
			break
		order.append(member)
		_win(game, member)
	print("     order ", order)
	_expect("the story comes to its end and starts another round", game.round_number, 1)
	_expect("every mission of it is played once", order.size(), 14 + 2 + 6)
	print("     characters ", game.characters, " percent ", game.percent)
	game.store()
	var saved := JSON.stringify([game.done, game.characters, game.graffiti, game.results, game.percent, game.way, game.round_number])
	_expect("a saved game is there", Progress.restore(SLOT), true)
	var back := Progress.game
	_expect("and the same", JSON.stringify([back.done, back.characters, back.graffiti, back.results, back.percent, back.way, back.round_number]).hash(), saved.hash())
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://slot%d.json" % SLOT))
	print("progress_check: ", "ok" if _failed == 0 else str(_failed) + " failed")
	quit(int(_failed > 0))
