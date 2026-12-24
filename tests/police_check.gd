extends SceneTree
# The officers of the first mission: a squad stays away while the camera sees its place, wakes when the player comes into its area, comes for
# him, leaps and holds on, and goes away when it is sent off. --trace shows the way.
const NAMES := ["ASLEEP", "STARTLED", "CHOOSE", "ON_WAY", "STRAIGHT", "HOME", "ATTACK", "CALLED", "LEAVES"]
const LIMIT := 1200

const BEATS := [[0, "1"], [12, "2"], [24, "3"]]     # missions with the captain, and their stages
const SKIES := [[15, "2"]]                  # the missions with flyers
const ROUTES := [[3, "1"], [27, "3"]]     # the missions the car drives in, and their stages
const RIDES := [[1, "1"]]                  # the missions with motorcycles
const PATROLS := [[12, "2"]]               # and with patrol cars on the road
const HOVERS := [[3, "1"], [12, "2"], [13, "2"], [46, "6"]]     # the missions with helicopters

var _stage: Node
var _failed := 0
var _trace := false
var _spot: Vector3                     # in the area of the first squad


func _init() -> void:
	_run.call_deferred()


func _expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		_failed += 1
		print("FAIL ", what, ": ", got, " instead of ", wanted)


func _run() -> void:
	var game: Node = load("res://scripts/game/game.gd").new()
	game._register_input()
	game.free()
	_trace = "--trace" in OS.get_cmdline_user_args()
	seed(1)
	var made: Dictionary = Assets.json("enemies")["0"]
	_expect("motions", made["frames"].size(), 24)
	var only := "".join(Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("--only="))).trim_prefix("--only=")
	if only in ["", "people"]:
		await _load(0, "1")
		await _hunt()
		_bump()
		for kind: String in ["1", "3"]:
			_kind(kind)
		_shooters()
		for kind in [26, 27, 28, 29]:
			_post(kind)
		_road()
		_stage.free()
		await _load(14, "2")
		_drown()
		_stage.free()
	if only in ["", "gunmen", "dogs", "charges", "snipers"]:
		await _load(0, "1")
		_find_spot()
		if only in ["", "gunmen"]:
			_gunmen()
		if only in ["", "dogs"]:
			_dogs()
		if only in ["", "charges"]:
			_charges()
		if only in ["", "snipers"]:
			for count in [1, 2]:
				_snipers(count)
		_stage.free()
	if only in ["", "leapers"]:
		await _load(0, "1")
		_find_spot()
		_blow_up()
		_shock()
		_stage.free()
	for kind: int in Squad.SPRAYERS if only in ["", "sprayers"] else []:
		await _load(0, "1")
		_find_spot()
		_blow(kind)
		_stage.free()
	if only in ["", "vandals"]:
		await _load(0, "1")
		_find_spot()
		for kind: int in Squad.VANDALS:
			_scare(kind)
		_stage.free()
	if only in ["", "brute"]:
		await _load(0, "1")
		_find_spot()
		_smash()
		_stage.free()
	for pair in SKIES if only in ["", "flyers"] else []:
		await _load(pair[0], pair[1])
		_flies(pair[0])
		_stage.free()
	for pair in BEATS if only in ["", "captain"] else []:
		await _load(pair[0], pair[1])
		_walks(pair[0])
		_stage.free()
	for pair in ROUTES if only in ["", "cars"] else []:
		await _load(pair[0], pair[1])
		_drives(pair[0])
		_stage.free()
	for pair in RIDES if only in ["", "riders"] else []:
		await _load(pair[0], pair[1])
		_drives(pair[0])
		_stage.free()
		await _load(0, "1")
		_find_spot()
		_ride()
		_ram()
		_stage.free()
	for pair in PATROLS if only in ["", "patrols"] else []:
		await _load(pair[0], pair[1])
		_drives(pair[0])
		_stage.free()
	for pair in HOVERS if only in ["", "air"] else []:
		await _load(pair[0], pair[1])
		_hovers(pair[0])
		_stage.free()
	if only in ["", "lashers"]:
		await _load(40, "5")
		for group in range(5, 14):
			_lashes(group)
		_stage.free()
	if only in ["", "casters"]:
		await _load(46, "6")
		for group in [6, 7, 8]:
			_casts(group)
		_stage.free()
	if only in ["", "tanks"]:
		await _load(25, "3")
		for group in [8, 9, 10, 11]:
			_tanks(group)
		_stage.free()
	print("police_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _load(member: int, stage: String) -> void:
	var skater: Dictionary = Assets.json("skaters")["skaters"][0]
	_stage = load("res://scripts/game/stage.gd").new()
	_stage.data = {"stage_id": stage, "stage": Assets.model("models/stage%s.glb" % stage), "skater": Assets.model(str(skater["file"])), "character": 0, "mission": member}
	root.add_child(_stage)
	while not _stage._started:
		await physics_frame
	_stage.set_physics_process(false)
	# whoever the mission itself has brought already is in the way of the ones that are tried here
	for event: int in _stage._police._groups.keys():
		_stage._police.remove(event)
	_stage._police.tick(-1)
	_expect("an empty street", _stage._police.squads.size() + _stage._police.officers.size(), 0)


func _bump() -> void:
	# somebody who stands still in the way throws a fast skater back and costs health, once until the safe time is over
	var player: Skater = _stage._skater
	player.reset_motion()
	player.safe = 0
	player.heading = 0.0
	player.speed = 60.0
	var here := player.global_position
	var health: int = _stage._health
	var hit := {"own": here + Vector3(0.0, 8.0, 2.0), "own_was": here + Vector3(0.0, 8.0, 0.0), "was": here + Vector3(0.0, 8.0, 4.0), "moved": Vector3.ZERO, "pace": 0.0, "part": 1}
	player.struck = hit.duplicate()
	_expect("struck", player._struck(), true)
	_expect("thrown back", [player.mode, player.motion_goal, player.speed], [Skater.MODE_CRASH, 79, -60.0])
	_expect("a bump costs health", health - _stage._health, player._ci(0x20))
	player.struck = hit.duplicate()
	_expect("safe for a while", player._struck(), false)
	player.reset_motion()


func _drown() -> void:
	# a pit of the second stage: the skater falls in, comes back at the place of the pit and stands up
	var player: Skater = _stage._skater
	var back: Dictionary = Assets.json("pits")["2"]["0"]
	var health: int = _stage._health
	_expect("the street is no pit", _stage._pits.at(Vector3(back["place"][0], back["place"][1], back["place"][2]), 0).is_empty(), true)
	player.reset_motion()
	player.mode = Skater.MODE_AIR
	player.global_position = Vector3(-146.0, -43.0, -466.0)
	player.pit = _stage._pits.at(player.global_position, 0)
	_expect("the canal is one", player.pit.is_empty(), false)
	player._sink()
	_expect("it costs health", health - _stage._health, player._ci(0x44))
	var ticks := 0
	while player.mode == Skater.MODE_PIT and ticks < 300:
		player._pit_tick()
		player.animate()
		ticks += 1
	_expect("up again", player.mode, Skater.MODE_GROUND)
	print("from the pit after ", ticks, " ticks")
	_expect("where the pit puts him", player.global_position.distance_to(Vector3(back["place"][0], back["place"][1], back["place"][2])) < 1.0, true)


func _flies(member: int) -> void:
	# every squad of flyers comes, keeps its places, and does what its places say while the skater is near and while he is far
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var squads := 0
	for group in _stage._placed()["groups"]:
		for data in group:
			if not data.has("path") or not int(data["kind"]) in [8, 24]:
				continue
			var known: Dictionary = data.duplicate()
			known["wake"] = Squad.AROUND
			known["near"] = [INF]
			var first := Vector3(known["path"][1][0], known["path"][1][1], known["path"][1][2])
			player.global_position = first + Vector3.UP * 5000.0
			var marks: Array = _stage._placed().get("marks", [])
			police.bring(-50, [known], marks[0] if int(known["kind"]) == 24 else {})
			var flock: Flock = police.posts[-1]
			var climb := absf(first.y - float(known["path"][0][1])) / float(known["path"][0][3]) + 600.0
			var open := 0
			var dazed := 0
			var does := {}
			var clips := {}
			var stray := 0
			var astray := 0
			var fired := 0
			var fastest := 0.0
			for i in 1200:
				if i == 600:
					player.global_position = flock.at + Vector3(60.0, -20.0, 60.0)
				var was: Vector3 = flock.at
				police.tick(-1)
				fired += police._bullets.filter(func(b: Dictionary) -> bool: return b["ticks"] == 1).size()
				if not flock.carried.is_empty():
					if flock.carried["open"]:
						open += 1
						if open == 20:
							var spot: int = _stage._spots.near(flock.members[0].at + flock.members[0].basis * Vector3(0.0, 0.0, -8.0))
							_expect("the spot of flock %d can be reached from behind" % squads, spot >= 0 and _stage._spots.list[spot] == flock.carried, true)
							flock.carried["count"] = 1
					_stage._spots.tick()
				dazed += 1 if (flock.members[0] as Flyer)._body == 12 else 0
				does[flock._does] = int(does.get(flock._does, 0)) + 1
				fastest = maxf(fastest, was.distance_to(flock.at))
				for flyer: Flyer in flock.members:
					clips[flyer._body] = int(clips.get(flyer._body, 0)) + 1
					if i > 200 and flock._does == Flock.FLIES:
						astray = astray + 1 if flyer.at.distance_to(flyer.slot) > 5.0 else 0
						stray = maxi(stray, astray)
			squads += 1
			print("flock ", member, "/", squads, " kind ", known["kind"], " of ", known["count"], ": does ", does, " clips ", clips, " stray ", stray, " shots ", fired, " fastest ", snappedf(fastest, 0.01), " open ", open, " dazed ", dazed)
			_expect("flock %d of %d is dazed when it is sprayed" % [squads, member], dazed > 0, open > 0)
			_expect("its group woke", police.came_to(-50, Police.WOKE), 1)
			_expect("flock %d of %d is awake" % [squads, member], does.get(Flock.SLEEPS, 0) < 10 and does.get(Flock.COMES, 0) <= climb, true)
			_expect("flock %d of %d goes round" % [squads, member], does.get(Flock.FLIES, 0) + does.get(Flock.RUSHES, 0) + does.get(Flock.STANDS, 0) > 100 or dazed > 0 or climb > 1000.0, true)
			_expect("flock %d of %d keeps its places" % [squads, member], stray < 400, true)
			police.dismiss(-50)
			for i in 1500:
				if not flock in police.posts:
					break
				police.tick(-1)
			_expect("flock %d of %d goes away" % [squads, member], police.posts.any(func(p: Post) -> bool: return p is Flock and p.leaving), false)
	_expect("squads of flyers of %d" % member, squads > 0, true)


func _walks(member: int) -> void:
	# the captain goes round his places, draws when the skater stands before him, fires six shots, and sits dazed once his back is sprayed
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var placed: Dictionary = _stage._placed()
	var captains := 0
	for group in placed["groups"]:
		for data in group:
			if int(data["kind"]) != Police.CAPTAIN:
				continue
			captains += 1
			var called := "captain %d of %d" % [captains, member]
			var places: Array = data["round"]
			var first := Vector3(places[0][0], places[0][1], places[0][2])
			for district in police._graphs:
				for graph: Zones in district:
					police.zones = graph if graph.box_of(first) >= 0 else police.zones
			player.global_position = first + Vector3(9000.0, 5000.0, 9000.0)
			police.bring(-60, [data], placed["marks"][0])
			var captain: Captain = police.squads[-1]
			_stage._camera.global_position = first + Vector3(0.0, 9000.0, 0.0)
			var reached := []
			var edge := 0
			var hums := {true: 0, false: 0}
			for i in 4000:
				var before := captain.state
				police.tick(-1)
				edge += 1 if captain._aloft and captain.speed > 0.0 else 0
				police.voices.camera.global_position = captain.at + Vector3(0.0, 30.0, 60.0)
				hums[captain.speed != 0.0] += int(police.voices.speaks(captain, Captain.ENGINE_VOICE) != (captain.speed != 0.0))
				if captain.state == Captain.AT_PLACE and before != Captain.AT_PLACE:
					reached.append(posmod(captain._place, places.size()))
				if reached.size() > mini(places.size(), 4):
					break
			print(called, ": ", places.size(), " places, came to ", reached, " in the air ", edge, " at ", captain.at.snapped(Vector3.ONE), " state ", captain.state, " box ", captain._box, " boxes of the places ", places.map(func(p: Array) -> int: return police.zones.box_of(Vector3(p[0], p[1], p[2])) if police.zones else -1))
			_expect(called + " goes round", reached.size() > 1, true)
			_expect(called + " is heard while he moves, and not when he stands", hums, {true: 0, false: 0})
			var states := {}
			var shots := 0
			var meant := 0
			for i in 1500:
				if not captain._hunts and i % 20 == 0:
					var ahead := captain.at + Officer.toward(captain.turn) * 60.0
					player.global_position = ahead if police.zones.box_of(ahead) >= 0 else player.global_position
				police.tick(-1)
				states[captain.state] = int(states.get(captain.state, 0)) + 1
				for bullet in police._bullets.filter(func(b: Dictionary) -> bool: return b["ticks"] == 1):
					shots += 1
					meant += 1 if bullet["hits"] and bullet["met"].is_empty() else 0
				if states.has(Captain.PUTS_AWAY) and captain.state != Captain.PUTS_AWAY:
					break
			print(called, ": states ", states, " shots ", shots, " that hit ", meant)
			_expect(called + " fires", shots, 6)
			_expect(called + " woke", police.came_to(-60, Police.WOKE), 1)
			player.global_position = first + Vector3(9000.0, 5000.0, 9000.0)
			police.tick(-1)
			captain.carried["count"] = 1
			_stage._spots.tick()
			for i in 10:
				police.tick(-1)
			_expect(called + " is dazed", [captain.state, captain._clip], [Captain.DAZED, Captain.SITS])
			police.dismiss(-60)
			for i in 1500:
				if not captain in police.squads:
					break
				police.tick(-1)
			_expect(called + " goes away", police.squads.any(func(s: Squad) -> bool: return s is Captain), false)
	_expect("captains of %d" % member, captains > 0, true)


func _drives(member: int) -> void:
	# every car of a mission stays on the ground of its route, and gets to the end of it or round it
	var police: Police = _stage._police
	_stage._skater.global_position = Vector3(0.0, 5000.0, 0.0)
	var cars := 0
	for group in _stage._placed()["groups"]:
		for data in group:
			if not data.has("route"):
				continue
			var known: Dictionary = data.duplicate()
			known["wake"] = Squad.AROUND
			known["near"] = [INF]
			police.bring(-40, [known])
			var car: Interceptor = police.cars[-1]
			var reached := 0
			var longest := 0
			var walled := 0
			var steepest := 0
			var next := car._next
			var last := int(known["route"][-1][4])
			for i in LIMIT * 2:
				police.tick(-1)
				reached += 1 if car._next != next else 0
				next = car._next
				longest = maxi(longest, car._dropped)
				walled += 1 if car._walled else 0
				steepest = maxi(steepest, absi(car._pitch))
				if _trace and absi(car._pitch) > 6000:
					print("steep ", cars + 1, " tick ", i, " state ", car._state, " speed ", snappedf(car.speed, 0.01), " lift ", snappedf(car._lift, 0.01), " aloft ", car._aloft, " pitch ", car._pitch, " roll ", car._roll, " at ", car.at.snapped(Vector3.ONE * 0.1))
				if car._done and car.speed == 0.0 or car._dropped > 60:
					break
			cars += 1
			print("route ", member, "/", cars, ": ", known["route"].size(), " places, reached ", reached, ", ends with ", last, ", standing ", car._done, ", in the air ", longest, ", walls ", walled, ", steepest ", steepest,
					", at ", car.at.snapped(Vector3.ONE))
			# 14 needs another car in the way: without one it goes on from wall to wall
			_expect("car %d of %d gets on, or a wall stops it" % [cars, member], reached >= known["route"].size() - 1 or car._does == 12 and car._done or car._dropped > 60 or walled > 0 and (car._done or last == 14), true)
			_expect("car %d of %d stands or goes on" % [cars, member], car._done or car.speed > 0.0, true)
			police.remove(-40)
			police.tick(-1)
	_expect("cars of %d" % member, cars > 0, true)


func _hovers(member: int) -> void:
	# every helicopter goes round its places to where the skater is, fights him, and crashes once the spot on it is done
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var count := 0
	for group in _stage._placed()["groups"]:
		for data in group:
			if not int(data["kind"]) in Squad.HELICOPTERS:
				continue
			count += 1
			var known: Dictionary = data.duplicate()
			known["wake"] = Squad.AROUND
			known["near"] = [INF]
			var path: Array = known["path"]
			var ring := range(path.size()).filter(func(n: int) -> bool: return not int(path[n][5]) & (Helicopter.FALLS | Helicopter.ASIDE))
			var marks: Array = _stage._placed().get("marks", [])
			police.bring(-60, [known], marks[0] if not marks.is_empty() and int(known["kind"]) != 15 else {})
			var flier: Helicopter = police.air[-1]
			var does := {}
			var clips := {}
			var fired := 0
			var launched := 0
			var hits := {}
			var fastest := 0.0
			var visited := {}
			var ended := -1
			for i in 4200:
				if i % 600 == 0 and i < 1800:
					var p: Array = path[ring[(i / 600) % ring.size()]]
					player.global_position = Vector3(p[0], p[1], p[2]) + Vector3(20.0, -30.0, 20.0)
				if i == 1800:
					if flier.carried.is_empty():
						break
					flier.carried["tagged"] = true
				player.safe = 0
				player.struck = {}
				player.shocked = false
				var missiles := police._missiles.size()
				var was := flier.at
				police.tick(-1)
				fastest = maxf(fastest, was.distance_to(flier.at))
				fired += police._bullets.filter(func(b: Dictionary) -> bool: return b["ticks"] == 1).size()
				launched += maxi(police._missiles.size() - missiles, 0)
				if not player.struck.is_empty():
					hits[int(player.struck.get("code", 0))] = int(hits.get(int(player.struck.get("code", 0)), 0)) + 1
				visited[flier._index] = true
				does[flier._does] = int(does.get(flier._does, 0)) + 1
				clips[flier._clip] = int(clips.get(flier._clip, 0)) + 1
				if _trace and i % 60 == 0:
					print("air ", i, " does ", flier._does, " clip ", flier._clip, " place ", flier._index, " way ", flier._way, " speed ", snappedf(flier.speed, 0.01), " turn ", flier.turn, " pitch ", flier.pitch, " roll ", flier.roll, " at ", flier.at.snapped(Vector3.ONE), " far ", int(flier._far))
				if flier._does == Helicopter.WRECKED and ended < 0:
					ended = i
					player.global_position = flier.at + Vector3(5.0, 0.0, -10.0)
				if ended >= 0 and i > ended + 10:
					_expect("the wreck %d of %d shocks" % [count, member], player.shocked, true)
					break
			print("air ", member, "/", count, " kind ", int(known["kind"]), ": ", path.size(), " places, visited ", visited.size(), ", does ", does, ", clips ", clips, ", fired ", fired, ", launched ", launched, ", hits ", hits, ", fastest ", snappedf(fastest, 0.01), ", crashed after ", ended - 1800 if ended >= 0 else -1, ", at ", flier.at.snapped(Vector3.ONE))
			_expect("%d of %d keeps its speed" % [count, member], fastest < 7.0, true)
			_expect("%d of %d goes round" % [count, member], visited.size() >= mini(ring.size(), 2), true)
			if not flier.carried.is_empty():
				_expect("%d of %d crashes" % [count, member], ended >= 0, true)
				_expect("%d of %d is done" % [count, member], police.came_to(-60, Police.DONE), 1)
			police.remove(-60)
			for i in 60:
				police.tick(-1)
			_expect("nothing is left of %d of %d" % [count, member], police.air.size(), 0)
	_expect("helicopters of %d" % member, count > 0, true)


func _road() -> void:
	# the agents' car waits, drives its route when the skater is near, throws him when he stands in the way, and spins to a stop
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	player.shot = false
	var a := _spot + Vector3(0.0, 0.0, -150.0)
	police.bring(-30, [{"kind": 14, "wake": Squad.AROUND, "near": [200.0], "place": [a.x, a.y, a.z], "turn": [], "count": 3,
			"route": [[a.x, a.y, a.z, 1.8518, 0], [a.x, a.y, a.z + 110.0, 1.8518, 0], [a.x, a.y, a.z + 230.0, 1.8518, 9]]}])
	var car: Interceptor = police.cars[0]
	_expect("the car waits", [car.visible, car._state], [false, 0])
	var hit := -1
	var states: Array = []
	for i in LIMIT:
		player.animate()
		police.tick(2)
		if hit < 0 and not player.struck.is_empty():
			hit = i
			var health: int = _stage._health
			_expect("it throws him", player._struck(), true)
			_expect("and costs health", [health - _stage._health, player.motion_goal in [84, 87, 83, 79, 82, 80]], [player._ci(0x28), true])
			player.global_position = _spot + Vector3(60.0, 0.0, 0.0)
		player.struck = {}
		if states.is_empty() or states[-1] != car._state:
			states.append(car._state)
		if _trace and i % 5 == 0:
			print("car ", i, " ", car.at - a, " speed ", snappedf(car.speed, 0.01), " turn ", car.turn, " yaw ", car._yaw, " pitch ", car._pitch, " roll ", car._roll, " state ", car._state, " frame ", car._frame)
	print("car hit at ", hit, ", went ", (car.at - a).snapped(Vector3.ONE * 0.1), " through ", states)
	_expect("the car hits him", hit > 0, true)
	_expect("it stands, a wreck", [car.speed, car._done, car._wreck.visible, car._solids[0].disabled], [0.0, true, true, false])
	_expect("it ends in the spin", states[-1], 8)
	police.remove(-30)
	police.tick(2)
	_expect("the car is taken away", police.cars.size(), 0)


func _ride() -> void:
	# a motorcycle comes, slides through a bend, throws the skater who is in the way, and its rider falls where the route says so
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	var a := _spot + Vector3(0.0, 0.0, -90.0)
	police.bring(-31, [{"kind": Squad.RIDER, "wake": Squad.AROUND, "near": [200.0], "place": [a.x, a.y, a.z], "turn": [], "count": 1,
			"route": [[a.x, a.y, a.z, 1.8518, 0], [a.x, a.y, a.z + 40.0, 1.8518, 1], [a.x, a.y, a.z + 60.0, 1.8518, 11], [a.x, a.y, a.z + 130.0, 1.8518, 12]]}])
	var rider: Rider = police.cars[-1]
	_expect("the rider waits", [rider.visible, rider._state], [false, Rider.RESTS])
	var camera: Camera3D = _stage._camera
	var stood := camera.global_transform
	camera.look_at_from_position(a + Vector3(70.0, 25.0, 30.0), a + Vector3(0.0, 5.0, 40.0))
	var longest := 0
	var hit := -1
	var states: Array = []
	for i in LIMIT:
		player.animate()
		police.tick(2)
		police.shine()
		longest = maxi(longest, police._lights[0]._streak._parts.reduce(func(most: int, part: Dictionary) -> int: return maxi(most, part["places"].size()), 0) if police._lights else 0)
		if hit < 0 and not player.struck.is_empty():
			hit = i
			var health: int = _stage._health
			_expect("the rider throws him", player._struck(), true)
			_expect("the rider costs health", health - _stage._health, player._ci(0x28))
			player.global_position = _spot + Vector3(60.0, 0.0, 0.0)
		player.struck = {}
		if states.is_empty() or states[-1] != rider._state:
			states.append(rider._state)
		if _trace and i % 5 == 0:
			print("rider ", i, " ", rider.at - a, " speed ", snappedf(rider.speed, 0.01), " turn ", rider.turn, " yaw ", rider._yaw, " pitch ", rider._pitch, " roll ", rider._roll, " state ", rider._state, " frame ", rider._frame, " ", rider._tail)
		if rider._done and rider.speed == 0.0:
			break
	print("rider hit at ", hit, ", went ", (rider.at - a).snapped(Vector3.ONE * 0.1), " through ", states)
	_expect("the rider hits him", hit > 0, true)
	_expect("the rider slides and falls", states.filter(func(s: int) -> bool: return s >= Rider.FALLS), [Rider.RIDES, Rider.SLIDES_LEFT, Rider.FROM_LEFT, Rider.RIDES, Rider.FALLS])
	_expect("the headlight is out", [rider._done, rider._wreck.visible, rider._solids[0].disabled], [true, true, false])
	police.remove(-31)
	police.tick(2)
	police.shine()
	_expect("he pulls a streak of light, which goes with him", [longest, police._lights.size()], [10, 0])
	camera.global_transform = stood
	_expect("the rider is taken away", police.cars.any(func(c: Interceptor) -> bool: return c is Rider), false)


func _ram() -> void:
	# vehicles that meet: a car from the side knocks the rider over, one in front throws him off, two cars spin
	var police: Police = _stage._police
	_stage._skater.global_position = _spot + Vector3(0.0, 0.0, 60.0)
	_stage._skater.safe = 100000
	var at := func(x: float, z: float, pace: float, does := 0) -> Array: return [_spot.x + x, _spot.y, _spot.z + z, pace, does]
	var tries := {
		"side": [[12, [at.call(0.0, -60.0, 1.8), at.call(0.0, 200.0, 1.8)]], [14, [at.call(-60.0, 0.0, 1.8), at.call(200.0, 0.0, 1.8)]]],
		"ahead": [[12, [at.call(0.0, -60.0, 1.8), at.call(0.0, 200.0, 1.8)]], [14, [at.call(0.0, 60.0, 1.8), at.call(0.0, -200.0, 1.8)]]],
		"cars": [[11, [at.call(0.0, -60.0, 1.8), at.call(0.0, 200.0, 1.8)]], [14, [at.call(-60.0, 0.0, 1.8), at.call(200.0, 0.0, 1.8)]]],
	}
	for how: String in tries:
		police.bring(-33, tries[how].map(func(t: Array) -> Dictionary: return {"kind": t[0], "wake": Squad.AROUND, "near": [500.0], "place": t[1][0].slice(0, 3), "turn": [], "count": 2, "route": t[1]}))
		var one: Interceptor = police.cars[0]
		var two: Interceptor = police.cars[1]
		var met := -1
		for i in 200:
			police.tick(2)
			if met < 0 and not one.contacts.is_empty():
				met = i
			if one._done and two._done and one.speed + two.speed == 0.0:
				break
		print("ram ", how, ": met at ", met, ", ", one._state, " and ", two._state, ", ", (one.at - _spot).snapped(Vector3.ONE), " and ", (two.at - _spot).snapped(Vector3.ONE))
		_expect("they meet: " + how, met >= 0, true)
		_expect("both are out of it: " + how, [one._done, two._done or one is Rider], [true, true])
		if one is Rider:
			_expect("the rider is down: " + how, one._state in ([Rider.SPINS_LEFT, Rider.SPINS_RIGHT] if how == "side" else [Rider.FALLS]), true)
		police.remove(-33)
		police.tick(2)
	_stage._skater.safe = 0


func _post(kind: int) -> void:
	# guards at a fixed place shoot at somebody who stands still near them, and leave a dashing one alone
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.shot = false
	player.gassed = false
	police.bring(-20, [{"kind": kind, "wake": Squad.AROUND, "near": [90.0], "place": [_spot.x, _spot.y, _spot.z + 40.0], "turn": [0, 0, 0], "count": 1,
			"posts": [[_spot.x, _spot.y, _spot.z + 40.0, 0, 0], [_spot.x + 60.0, _spot.y, _spot.z + 60.0, 0, 1]]}])
	var post: Post = police.posts[0]
	var name_of: String = Assets.json("enemies")[str(kind)]["name"]
	_expect("%s hidden at first" % name_of, post.members[0].visible, false)
	var felt := -1
	var shells := 0
	for i in LIMIT:
		player.animate()
		police.tick(2)
		shells = maxi(shells, police._shells.size())
		if felt < 0 and (player.shot or player.gassed):
			felt = i
	print(name_of, " felt at ", felt, ", turned ", post.members[0].turn, ", shells ", shells)
	_expect("%s is there" % name_of, [post.members[0].visible, post.vehicles[0]["node"].visible], [true, true])
	_expect("%s faces him" % name_of, absi(Skater.wrap_bams(post.members[0].turn - 0x8000)) < 0x100, true)
	_expect("%s reaches him" % name_of, felt >= 0, true)
	if kind != Guard.GRENADES:
		var health: int = _stage._health
		player.gassed = false
		player.shot = true
		_expect("a shot ends the tick", player._struck(), true)
		_expect("it throws him up", [player.mode, player.motion_goal, player.vy > 0.0, health - _stage._health], [Skater.MODE_CRASH, 84, true, player._ci(0x28)])
		player.reset_motion()
		player.global_position = _spot
		player._burst = 100000
		player.shot = false
		var hits := 0
		for i in LIMIT / 2:
			police.tick(2)
			hits += 1 if player.shot and i > 10 else 0
			player.shot = false
		_expect("a dash is not hit by %s" % name_of, hits, 0)
		player._burst = 0
	police.remove(-20)
	police.tick(2)
	_expect("%s is taken away" % name_of, police.posts.size(), 0)
	for gas in police._shells:
		gas.queue_free()
	police._shells.clear()


func _shooters() -> void:
	# those who shoot stay away, fire five shells one after the other and the gas reaches somebody who does not move
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = Squad.SHOOTERS
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	player.gassed = false
	police.bring(-9, [data])
	var shots: Array = []
	var known: Array = []
	var gassed_at := -1
	var nearest := INF
	for i in LIMIT:
		player.animate()
		police.tick(2)
		for gas in police._shells:
			if not gas in known:
				known.append(gas)
				shots.append(i)
		nearest = minf(nearest, police.squads[0].at.distance_to(player.global_position))
		gassed_at = i if gassed_at < 0 and player.gassed else gassed_at
	print("shots at ", shots.slice(0, 12), ", gassed at ", gassed_at, ", nearest ", snappedf(nearest, 0.1))
	_expect("a salvo", shots.size() >= data["count"], true)
	_expect("the gas reaches him", gassed_at >= 0, true)
	var health: int = _stage._health
	player.struck = {}
	player.safe = 0
	_expect("gas does not end the tick", player._struck(), false)
	_expect("gas costs health and breath", [health - _stage._health, player._tired], [player._ci(0x2C), 90])
	police.remove(-9)
	police.tick(2)


func _gunmen() -> void:
	# they come down by parachute, stand off, and shoot five times each, the first shot always by him
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = Squad.GUNNERS
	data["count"] = 5
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	police.bring(-7, [data])
	var squad: Squad = police.squads[0]
	var above := squad.members.map(func(m: Officer) -> float: return snappedf(m.at.y - squad.at.y, 0.1))
	var landed: Array = []
	var states := {}
	var shots: Array = []
	var left := 0
	var hits := 0
	var flashes := 0
	var sparks := 0
	var chutes := 0
	var nearest := INF
	for i in LIMIT * 2:
		player.animate()
		player.shot = false
		var before: Array = police._bullets.duplicate()
		police.tick(2)
		for bullet in police._bullets:
			if not before.any(func(b: Dictionary) -> bool: return is_same(b, bullet)):
				shots.append(i)
				hits += 1 if bullet["hits"] else 0
		left += 1 if player.shot else 0
		sparks = maxi(sparks, police._bullet_sparks.size())
		var open := 0
		for m: Gunman in squad.members:
			states[m.state] = states.get(m.state, 0) + 1
			flashes += 1 if m._fire_light.on else 0
			open += 1 if m._chute else 0
			nearest = minf(nearest, m.at.distance_to(player.global_position))
			if m.state == Officer.KEEP and not m in landed:
				landed.append(m)
		chutes = maxi(chutes, open)
	print("gunmen above ", above, ", states ", states, ", shots ", shots.size(), " at ", shots.slice(0, 12), ", aimed ", hits, ", felt ", left, ", flashes ", flashes, ", nearest ", snappedf(nearest, 0.1))
	_expect("they begin in the sky", above.min() >= 80.0, true)
	_expect("all of them come down", [landed.size(), chutes], [5, 5])
	_expect("those that miss throw sparks, and none is left", [sparks > 0, police._bullets.size() + police._bullet_sparks.size() <= 5], [true, true])
	_expect("they shoot, and hit him", [shots.size() >= 5, hits > 0 and hits < shots.size(), left > 0, flashes > 0], [true, true, true, true])
	police.remove(-7)
	police.tick(2)
	_expect("gunmen are taken away", police.squads.size() + police.officers.size(), 0)


func _dogs() -> void:
	# they trot to and fro before their squad, and jump at the player once they are awake
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = Squad.DOGS
	data["count"] = 3
	player.reset_motion()
	player.global_position = Vector3(data["place"][0] + 5000.0, data["place"][1] + 900.0, data["place"][2])
	police.bring(-7, [data])
	var squad: Squad = police.squads[0]
	_stage._camera.global_position = squad.at + Vector3(0.0, 30.0, 4000.0)
	_stage._camera.look_at(squad.at + Vector3(0.0, 30.0, 8000.0))
	police.tick(2)
	_stage._camera.global_position = squad.at + Vector3(0.0, 40.0, 200.0)
	_stage._camera.look_at(squad.at)
	var ways: Array = squad.members.map(func(m: Officer) -> Vector3: return m.at)
	var far := 0.0
	var ends := {}
	var head := 0
	for i in 240:
		police.tick(2)
		for n in squad.members.size():
			var dog: Dog = squad.members[n]
			far = maxf(far, dog.at.distance_to(ways[n]))
			ends[[n, dog._end]] = true
			head = maxi(head, absi(dog._head))
	print("dogs asleep: ", squad.state, " far ", snappedf(far, 0.1), " ends ", ends.size(), " head ", head)
	_expect("asleep they go to and fro", [squad.state, far > 10.0 and far < 60.0, ends.size()], [Squad.ASLEEP, true, 6])
	player.global_position = _spot
	var states := {}
	var held := 0
	var landings := 0
	for i in LIMIT * 2:
		player.animate()
		player._held_tick()
		if held == 3 and i % 400 == 0:
			player.mode = Skater.MODE_SHAKE
		police.tick(2)
		player.mode = Skater.MODE_GROUND
		held = maxi(held, player.holders)
		for dog: Dog in squad.members:
			states[dog.state] = states.get(dog.state, 0) + 1
			landings += 1 if dog.state == Dog.LANDED and dog._played != 5 else 0
	print("dogs states ", states, " held ", held, " landed ", landings)
	_expect("dogs jump and hold on", [states.has(Officer.LEAP), held > 0], [true, true])
	_expect("shaken off they land, get up and come back", [Dog.LANDED, Dog.GETS_UP, Officer.RETURN].all(func(s: int) -> bool: return states.has(s)), true)
	police.remove(-7)
	police.tick(2)
	_expect("dogs are taken away", police.squads.size() + player.holders, 0)


func _snipers(count: int) -> void:
	# the beam follows him late while he goes, the shot comes a second after it, and one he comes near to runs away
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	player.reset_motion()
	player.global_position = _spot
	police.trail.clear()
	_stage._camera.global_position = _spot + Vector3(0.0, 60.0, 0.0)
	_stage._camera.look_at(_spot + Vector3(120.0, 5.0, 0.0))
	police.bring(-9, [{"kind": 16, "wake": 4, "near": [300.0], "place": [_spot.x + 120.0, _spot.y, _spot.z], "turn": [0, 0xC000, 0], "count": count}])
	var one: Sniper = police.posts[0]
	var shots := []
	var hits := 0
	var beams := 0
	var far := 0.0
	for i in 400:
		player.shot = false
		police.tick(2)
		hits += 1 if player.shot else 0
		beams += 1 if one.beam else 0
		far = maxf(far, one._muzzle.distance_to(one.at)) if one.beam else far
		if one._does == Sniper.SHOT and (shots.is_empty() or shots[-1] < i - 30):
			shots.append(i)
	print("snipers %d: shots at %s, hits %d, beam %d, muzzle %.1f, yaw %d aim %d" % [count, shots, hits, beams, far, one._yaw, one._aim])
	_expect("it shoots and hits", [shots, hits, beams, far < 25.0], [[63, 265], 2, 120, true])
	player.speed = 1.0 * Skater.TICK
	var late := 0.0
	for i in 200:
		player.global_position = _spot + Vector3(0.0, 0.0, float(i) * 0.5)
		police.tick(2)
		if one.beam:
			late = maxf(late, absf(one._target().z - police._chest().z))
	print("snipers %d: late by %.1f" % [count, late])
	_expect("the beam is late", late > 4.0 and late < 15.0, true)
	player.speed = 0.0
	# one is surprised from before, the other is touched from behind
	player.global_position = one.at + (Vector3(-40.0, 0.0, 0.0) if count == 1 else Vector3(6.0, 0.0, 0.0))
	var states := {}
	var went := one.at
	for i in 90:
		if i == 70:
			_stage._camera.look_at(_stage._camera.global_position - Vector3(120.0, 0.0, 0.0))
		if is_instance_valid(one) and not one.gone:
			states[one._does] = true
			went = one.at
			police.tick(2)
	print("snipers %d: went %s, does %s" % [count, went - _spot, states.keys()])
	_expect("it runs away and is gone", [states.has(Sniper.FLEES), went.x > _spot.x + 125.0 if count == 1 else went.x < _spot.x + 115.0, police.posts.size()], [true, true, 0])
	police.remove(-9)


func _lashes(group: int) -> void:
	# one runs and leaps from roof to roof to where the player is, and strikes with the ribbon
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][group][0]
	player.reset_motion()
	police.trail.clear()
	police.zones = null
	var place := Vector3(data["place"][0], data["place"][1], data["place"][2])
	_stage._camera.global_position = place + Vector3.UP * 900.0
	_stage._camera.look_at(_stage._camera.global_position + Vector3(10.0, 900.0, 0.0))
	var one: Lasher
	# he waits in the area that wakes them, at the box that is farthest from it
	var district := -1
	var best := 0.0
	var goal := Vector3.INF
	for n in police._graphs.size():
		for graph: Zones in police._graphs[n]:
			if graph.box_of(place) < 0:
				continue
			for box in graph._boxes.size():
				var middle: Vector3 = graph.middle(box)
				if Squad.wakes(0, data["near"], place, 0, middle, middle) and middle.distance_to(place) > best and not graph.way(graph.box_of(place), box, place, middle).is_empty():
					best = middle.distance_to(place)
					goal = middle
					district = n
	if goal == Vector3.INF:
		goal = place + Officer.toward(int(data["turn"][0])) * 120.0
		district = maxi(district, 0)
	player.global_position = goal
	police.bring(-10, [data])
	one = police.posts[0] if not police.posts.is_empty() else police.squads[0]
	var states := {}
	var clips := {}
	var leaps := 0
	var high := 0.0
	var struck := 0
	var codes := {}
	var longest := 0
	var gap := 0.0
	var before := -1
	var lost := 0
	for i in 1500:
		player.global_position = goal
		player.struck = {}
		police.tick(district)
		if not is_instance_valid(one) or one.gone:
			break
		states[one.state] = states.get(one.state, 0) + 1
		clips[one._clip] = clips.get(one._clip, 0) + 1
		leaps += 1 if one.state == Lasher.FLIES and before != Lasher.FLIES else 0
		before = one.state
		high = maxf(high, one.at.y - place.y)
		longest = maxi(longest, one._long)
		for n in range(1, Lasher.LINKS) if one._long > 0 and one.state == Lasher.LASHES else []:
			gap = maxf(gap, absf(one._links[n].distance_to(one._links[n - 1]) - Lasher.LINK))
		if not player.struck.is_empty():
			struck += 1
			codes[player.struck.get("code", 0)] = codes.get(player.struck.get("code", 0), 0) + 1
		lost += 1 if one.at.y < -200.0 else 0
	print("lashers %d: goal %.0f away, states %s clips %s" % [group, best, states, clips])
	print("lashers %d: %d leaps, up to %.1f higher, ends %.1f from him, ribbon %d, gap %.2f, struck %d by %s, lost %d" % [group, leaps, high, one.at.distance_to(goal), longest, gap, struck, codes, lost])
	_expect("it comes and lashes", [states.has(Lasher.LASHES), longest, gap < 0.01, lost], [true, Lasher.LINKS - 1, true, 0])
	police.dismiss(-10)
	for i in 900:
		police.tick(district)
	# leaving, they do not leap: a wall between two roofs holds them until the mission takes them away
	_expect("it leaves", police.squads.is_empty() or one.state == Captain.GOES and one._blocked != Vector3.ZERO, true)
	for squad in police.squads:
		squad.gone = true
	police.tick(district)
	_expect("it is taken away", police.squads.size(), 0)


func _casts(group: int) -> void:
	# two who stand at a rail: each sends three waves along it, rests, and goes on; a wave that reaches the skater stops them and turns them round
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	for data in _stage._placed()["groups"][group]:
		player.reset_motion()
		police.trail.clear()
		var near: Array = data["near"]
		var place := Vector3(data["place"][0], data["place"][1], data["place"][2])
		player.global_position = Vector3((near[0] + near[6]) * 0.5, place.y, (near[1] + near[7]) * 0.5)
		_stage._camera.global_position = place + Vector3.UP * 900.0
		_stage._camera.look_at(_stage._camera.global_position + Vector3(10.0, 900.0, 0.0))
		police.bring(-10, [data])
		var one: Caster = police.posts[0]
		var states := {}
		var clips := {}
		var ran := {}
		var waves := 0
		var turns := 0
		var least := 0.0
		var stand := Vector3.INF
		for i in 900:
			if i == 500:
				# in the way of the next wave
				player.global_position = stand if stand != Vector3.INF else place
			var side := player._rail_side
			player.speed = 10.0
			var known := police._waves.duplicate()
			police.tick(0)
			player.struck = {}
			states[one._does] = states.get(one._does, 0) + 1
			clips[one._clip] = clips.get(one._clip, 0) + 1
			turns += 1 if player._rail_side != side and player.speed == 0.0 else 0
			for wave in police._waves:
				if not wave in known:
					waves += 1
					ran[wave] = [wave.at, 0, 0.0]
				ran[wave][1] += 1
				ran[wave][2] = maxf(ran[wave][2], wave.at.distance_to(ran[wave][0]))
				least = minf(least, wave._pitch)
				if ran[wave][1] == 20 and waves == 1:
					stand = wave.at
		var ways: Array = ran.values().map(func(row: Array) -> Array: return [row[1], snappedf(row[2], 0.1)])
		print("casters %d: states %s clips %s, %d waves %s, lowest %.2f, turned %d" % [group, states, clips, waves, ways, least, turns])
		_expect("it casts and rests", [states.has(Caster.CASTS), states.has(Caster.SINKS), waves >= 6], [true, true, true])
		_expect("a wave runs along the rail and turns him", [ways.any(func(row: Array) -> bool: return row[1] > 40.0), turns > 0], [true, true])
		player.global_position = place + Vector3(2.0, 0.0, 2.0)
		_stage._camera.global_position = place + Vector3(0.0, 40.0, 60.0)
		_stage._camera.look_at(place)
		var thrown := 0
		for i in 300:
			police.tick(0)
			thrown += 1 if int(player.struck.get("code", 0)) == 5 else 0
			player.struck = {}
		_expect("the current throws who is near", thrown > 0, true)
		police.remove(-10)
		police.tick(0)
		_expect("it is gone", police.posts.size(), 0)


func _tanks(group: int) -> void:
	# one drives along its places to where the player is, stops, and shoots ahead of him; the other stands; the small gun comes out near it
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][group][0]
	player.reset_motion()
	var near: Array = data["near"]
	var middle := Vector3((near[0] + near[6]) * 0.5, float(data["place"][1]), (near[1] + near[7]) * 0.5)
	var floor_at: Dictionary = player.probe.ground(middle + Vector3.UP * 60.0, middle + Vector3.DOWN * 90.0)
	player.global_position = floor_at.get("position", middle)
	police.trail.clear()
	_stage._camera.global_position = Vector3(data["place"][0], float(data["place"][1]) + 900.0, data["place"][2])
	_stage._camera.look_at(_stage._camera.global_position + Vector3(10.0, 900.0, 0.0))
	police.bring(-10, [data])
	var one: Tank = police.posts[0]
	var leads := {}
	var does := {}
	var guns := {}
	var bursts: Array = []
	var struck := 0
	var shots := 0
	var tilt := 0
	# those who stand shoot only while he is in one of the boxes, and there are none where the mission has them
	police.zones = Zones.new({"boxes": [{"box": [-100000.0, -100000.0, -100000.0, 100000.0, 100000.0, 100000.0], "middle": [0.0, 0.0, 0.0]}], "matrix": []}) if group > 9 else null
	var graphs: Array = police._graphs
	police._graphs = [] if group > 9 else graphs
	var deep := 0.0
	var from := Vector3.INF
	for i in 1800:
		if i in [600, 1200]:
			player.global_position = one.at + Officer.toward(one.yaw) * (250.0 if i == 600 else 100.0) + Vector3.UP * 5.0
		player.shot = false
		player.struck = {}
		var blasts := police._blasts.size()
		police.tick(5)
		from = one.at if from == Vector3.INF else from
		leads[one._lead] = leads.get(one._lead, 0) + 1
		does[one._does] = does.get(one._does, 0) + 1
		if one._gun:
			guns[one._gun._does] = guns.get(one._gun._does, 0) + 1
		if police._blasts.size() > blasts:
			bursts.append(roundi(police._blasts[-1].position.distance_to(player.global_position)))
		shots += 1 if player.shot else 0
		struck += 1 if not player.struck.is_empty() else 0
		tilt = maxi(tilt, maxi(absi(one.pitch), absi(one.roll)))
		var below := player.probe.ground(one.at + Vector3.UP * 20.0, one.at + Vector3.DOWN * 40.0, Tank.GROUND)
		deep = maxf(deep, absf(one.at.y - (below["position"] as Vector3).y) if not below.is_empty() else 0.0)
	print("tanks %d: far %.1f, leads %s does %s guns %s" % [group, one.at.distance_to(from), leads, does, guns])
	print("tanks %d: bursts at %s from him, shots felt %d, struck %d, tilt %d, off the ground %.1f" % [group, bursts.slice(0, 12), shots, struck, tilt, deep])
	# the whole area of the third one is nearer to it than it shoots
	_expect("it shoots", [bursts.size() > 1, does.has(Tank.SHOOTS)], [group != 10, group != 10])
	_expect("the small gun fires", [guns.has(TankGun.FIRES), shots > 0], [true, true])
	police.remove(-10)
	police.tick(5)
	_expect("tanks are taken away", police.posts.size(), 0)
	police._graphs = graphs


func _charges() -> void:
	# one is lit by the player, the others go off one after the other, and one out of reach stays; an event sets off that too
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	player.reset_motion()
	player.global_position = _spot
	var row: Array = []
	for i in 5:
		row.append([_spot.x + 95.0 + 25.0 * i, _spot.y, _spot.z])
	row.append([_spot.x + 400.0, _spot.y, _spot.z])
	police.bring(-8, [{"kind": 31, "wake": 7, "near": [], "place": row[0], "turn": [0, 0, 0], "count": 6, "charges": row}])
	var lying: Charges = police.charges[0]
	var gone_at: Array = []
	for i in 300:
		var were := lying.left.size()
		police.tick(2)
		for n in were - lying.left.size():
			gone_at.append(i)
	print("charges went off at ", gone_at)
	_expect("they go off in turn", [gone_at.size(), gone_at[0], range(4).all(func(i: int) -> bool: return gone_at[i + 1] - gone_at[i] < 15 and gone_at[i + 1] > gone_at[i])], [5, 61, true])
	_expect("one is left, and the group is not done", [lying.left.size(), police.came_to(-8, Police.DONE)], [1, 0])
	police.force(-8)
	for i in 70:
		police.tick(2)
	_expect("the event sets it off, and the group is done", [police.charges.size(), police.came_to(-8, Police.DONE)], [0, 1])
	police.remove(-8)


func _kind(kind: String) -> void:
	# the other kinds that go by the same rules, one after the other at the same place
	var police: Police = _stage._police
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = int(kind)
	_stage._skater.reset_motion()
	_stage._skater.global_position = _spot
	_stage._skater.pit = {}
	police.bring(-2 - int(kind), [data])
	var held := false
	for i in LIMIT:
		_stage._skater.animate()
		police.tick(2)
		held = held or _stage._skater.holders > 0
	_expect("%s gets hold of him" % Assets.json("enemies")[kind]["name"], held, true)
	police.remove(-2 - int(kind))
	police.tick(2)
	_expect("%s is taken away" % kind, police.squads.size() + _stage._skater.holders, 0)


func _blow_up() -> void:
	# those who blow up leap one after the other, throw whoever is near and are gone
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = Squad.BOMBERS
	data["count"] = 3
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	police.bring(-70, [data])
	var squad: Squad = police.squads[0]
	var blasts: Array = []
	var thrown := {}
	var way := []
	for i in LIMIT * 2:
		player.animate()
		police.tick(2)
		for blast in police._blasts:
			if not blast in blasts:
				blasts.append(blast)
				way.append([i, squad.members.size(), snappedf(blast.position.distance_to(player.global_position), 0.1)])
				player.global_position = blast.position + Vector3(14.0, 0.0, 0.0) if blasts.size() == 1 else _spot
		if not player.struck.is_empty():
			thrown[player.struck.get("code", 0)] = int(thrown.get(player.struck.get("code", 0), 0)) + 1
			if player.struck.get("code", 0) == Police.BLOWN and thrown[Police.BLOWN] == 1:
				var health: int = _stage._health
				_expect("a blast throws him", player._struck(), true)
				_expect("up, and costs health", [player.mode, player.motion_goal in [84, 87], health - _stage._health], [Skater.MODE_CRASH, true, player._ci(0x38)])
				player.reset_motion()
				player.global_position = _spot
				player.safe = 0
		player.struck = {}
		if squad.members.is_empty() and police._blasts.is_empty():
			break
	print("blasts ", way, ", hits by kind ", thrown, ", left ", squad.members.size())
	_expect("every one blows up", [blasts.size(), squad.members.size(), thrown.has(Police.BLOWN)], [3, 0, true])
	police.remove(-70)
	police.tick(2)
	_expect("nothing of them is left", [police.squads.size(), police._blasts.size(), police.officers.size()], [0, 0, 0])


func _shock() -> void:
	# the one with current in his hands: it is felt, he holds on like the officers, and a spot on his back leaves him dazed
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = Squad.SHOCKERS
	data["count"] = 1
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	player.shocked = false
	police.bring(-71, [data], _stage._placed()["marks"][0])
	var squad: Squad = police.squads[0]
	_expect("he carries a spot", squad.carried.is_empty(), false)
	var felt := -1
	var held := -1
	for i in LIMIT:
		player.animate()
		police.tick(2)
		player.struck = {}
		felt = i if felt < 0 and player.shocked else felt
		held = i if held < 0 and player.holders > 0 else held
	print("shock felt at ", felt, ", held at ", held, ", hands at ", squad.members[0]._sparks.map(func(s: Spark) -> Vector3: return (s.global_position - squad.members[0].at).snapped(Vector3.ONE * 0.1)))
	_expect("the current is felt and he holds on", [felt >= 0, held >= 0], [true, true])
	player.reset_motion()
	player.safe = 0
	player.struck = {}
	player.shot = false
	player.gassed = false
	player.shocked = true
	var health: int = _stage._health
	_expect("a shock does not end the tick", player._struck(), false)
	_expect("costs health and tires him", [health - _stage._health, player._tired, player.shocked], [player._ci(0x30), 90, false])
	player.global_position = _spot + Vector3(0.0, 2000.0, 0.0)
	squad.carried["count"] = 1
	_stage._spots.tick()
	for i in LIMIT:
		police.tick(2)
		if squad.state == Squad.STUNNED and squad.members[0].state == Officer.STUNNED:
			break
	_expect("sprayed he stands dazed", [squad.state, squad.members[0].state, squad.members[0]._motion, squad.members[0].speed], [Squad.STUNNED, Officer.STUNNED, Officer.DAZE, 0.0])
	for i in int(squad._numbers["dazed"]) + 2:
		police.tick(2)
	_expect("and gets over it", [squad.state == Squad.STUNNED, squad.members[0].state == Officer.STUNNED], [false, false])
	player.shocked = false
	police.remove(-71)
	police.tick(2)
	_expect("he is taken away", [police.squads.size(), _stage._spots.list.any(func(s: Dictionary) -> bool: return is_same(s, squad.carried) if is_instance_valid(squad) else false)], [0, false])


func _blow(kind: int) -> void:
	# the sprayers stay at a distance and blow at him one after the other; now and then one blows into the air while it waits
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = kind
	data["count"] = 2
	player.reset_motion()
	player.global_position = _spot + Vector3(9000.0, 3000.0, 9000.0)
	player.safe = 0
	player.shocked = false
	police.bring(-72, [data], _stage._placed()["marks"][0] if kind == Squad.SPRAYERS[1] else {})
	var squad: Squad = police.squads[0]
	var states := {}
	var asleep := 0
	var shown := 0
	for i in 3000:
		police.tick(2)
		asleep += 1 if squad.members.any(func(m: Sprayer) -> bool: return m._stream != null) else 0
	_expect("%d sleeps" % kind, squad.state, Squad.ASLEEP)
	player.global_position = _spot
	var felt := []
	var longest := 0
	var nearest := INF
	for i in LIMIT * 2:
		player.animate()
		police.tick(2)
		player.struck = {}
		if player.shocked:
			felt.append(i)
			player.shocked = false
		nearest = minf(nearest, squad.at.distance_to(player.global_position))
		for member: Sprayer in squad.members:
			states[member.state] = int(states.get(member.state, 0)) + 1
			if member._stream:
				longest = maxi(longest, member._stream._last)
				shown = maxi(shown, member._stream._puffs.filter(func(p: MeshInstance3D) -> bool: return p.visible).size())
	print("stream ", kind, ": blew ", asleep, " ticks asleep, states ", states, ", felt ", felt.size(), " times from ", felt[0] if not felt.is_empty() else -1, ", ", longest, " puffs, shown ", shown, ", nearest ", snappedf(nearest, 0.1))
	_expect("%d blows into the air" % kind, asleep > 0, true)
	_expect("%d blows at him and he feels it" % kind, [states.has(Sprayer.SPRAYS), felt.size() > 0, shown > 1], [true, true, true])
	_expect("%d never leaps" % kind, states.has(Officer.LEAP), false)
	if not squad.carried.is_empty():
		player.global_position = _spot + Vector3(0.0, 3000.0, 0.0)
		squad.carried["count"] = 1
		_stage._spots.tick()
		for i in LIMIT:
			police.tick(2)
			if squad.members[0].state == Officer.STUNNED:
				break
		_expect("%d is dazed once sprayed" % kind, [squad.state, squad.members[0].state], [Squad.STUNNED, Officer.STUNNED])
	police.remove(-72)
	police.tick(2)
	for spark in police._sparks:
		spark.queue_free()
	police._sparks.clear()
	player.shocked = false
	_expect("%d is taken away" % kind, police.squads.size(), 0)


func _scare(kind: int) -> void:
	# one who sprays a wall runs when somebody comes near, and throws down what he has when he is touched, unless he has got away
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var throws := [[_spot.x + 30.0, _spot.y, _spot.z, 0], [_spot.x, _spot.y + 5.0, _spot.z + 30.0, 1], [_spot.x - 30.0, _spot.y, _spot.z, 2], [_spot.x, _spot.y, _spot.z - 30.0, 3]]
	for touch: bool in [true, false]:
		for look in 3 if touch else 1:
			var data := {"kind": kind, "wake": Squad.AROUND, "near": [20.0], "place": [_spot.x, _spot.y, _spot.z], "turn": [0, 0x4000, 0], "count": 1, "look": look, "throws": throws}
			player.reset_motion()
			player.safe = 0
			player._bumped = 0
			player.struck = {}
			player.global_position = _spot + Vector3(0.0, 0.0, 60.0)
			var items: int = _stage._cans.size()
			var health: int = _stage._health
			police.bring(-80, [data])
			var one: Vandal = police._groups[-80][0]
			var sprays := 0
			var eye := func() -> void: _stage._camera.look_at_from_position(one.at + Vector3(70.0, 40.0, 0.0), one.at + Vector3.UP * 7.0)
			for i in 90:
				eye.call()
				player.animate()
				police.tick(2)
				sprays += int(one._cloud.visible)
			_expect("%d stays at his wall" % kind, [one.state, one.speed, player.struck.is_empty()], [Vandal.SPRAYS, 0.0, true])
			var marks := 0
			var bumped := false
			var fastest := 0.0
			var farthest := 0.0
			for i in 500:
				player.global_position = _spot + Vector3(0.0, 0.0, 15.0) if not touch or i > 0 and one._thrown else one.at + Vector3(0.0, 0.0, 1.0) if touch else player.global_position
				player.animate()
				eye.call()
				police.tick(2)
				if i == 299:
					_stage._camera.look_at_from_position(one.at + Vector3(70.0, 40.0, 0.0), one.at + Vector3(140.0, 40.0, 0.0))
					police.tick(2)
				if one.gone:
					_expect("he is gone when nobody looks", i, 299)
					break
				marks += int(one._mark.visible)
				fastest = maxf(fastest, one.speed)
				farthest = maxf(farthest, one.at.distance_to(_spot))
				if not bumped and not player.struck.is_empty():
					bumped = true
					_expect("running into him", [player.struck.get("code", 0), health - _stage._health], [Police.BUMPED, 0])
					player._struck()
					_expect("costs nothing and does not count again at once", [_stage._health, player._bumped], [health, player._si(0x0)])
				player.struck = {}
			print("vandal %d look %d: cloud %d of 90 ticks, mark %d ticks, speed %.2f, came %.0f far, threw %d, gone %s" % [kind, look, sprays, marks, fastest, farthest, _stage._cans.size() - items, one.gone if is_instance_valid(one) else true])
			_expect("%d sprays" % kind, sprays > 0, true)
			_expect("%d runs" % kind, [marks > 5, is_equal_approx(fastest, 4.1667) or fastest > 4.16, farthest > 15.0], [true, true, true])
			_expect("%d threw" % kind, [_stage._cans.size() - items, bumped], [4 if touch else 0, touch])
			if touch:
				_expect("where they lie", _stage._cans.slice(items).map(func(can: Dictionary) -> int: return can["kind"]).reduce(func(sum: int, n: int) -> int: return sum + n, 0), 6)
			for can: Dictionary in _stage._cans.slice(items):
				can["node"].queue_free()
			_stage._cans.resize(items)
			police.remove(-80)
			for i in 2:
				police.tick(2)


func _smash() -> void:
	# the big one walks up and strikes low at somebody on its ground and high at somebody above, and goes on when he leaves
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var data: Dictionary = _stage._placed()["groups"][0][0].duplicate()
	data["kind"] = Squad.BRUTE
	data["count"] = 1
	data["wake"] = Squad.BEFORE
	data["near"] = [-23.6313, -1.1387, -23.6313, 33.737, 22.8505, -1.1387, 22.8505, 33.737]
	player.reset_motion()
	player.global_position = _spot
	player.safe = 0
	player.struck = {}
	police.bring(-73, [data])
	var squad: Squad = police.squads[0]
	var one: Basher = squad.members[0]
	var from := squad.at.distance_to(_spot)
	var blows := {}
	var shapes := {}
	var codes := {}
	var seen := false
	var nearest := INF
	player.global_position = squad.at + Officer.toward(squad.turn) * 25.0
	for i in 10:
		police.tick(2)
	_expect("it wakes", squad.state != Squad.ASLEEP, true)
	player.global_position = _spot
	for i in 300:
		police.tick(2)
		if i > 60 and not squad.attacks:
			break
	var came := -1
	for i in LIMIT * 3:
		came = i if came < 0 and squad.attacks else came
		if one._motion != Basher.LOW_BLOW and one._motion != Basher.HIGH_BLOW:
			player.global_position = one.at + Officer.toward(one.turn) * 12.0 + Vector3.UP * (12.0 if blows.size() == 1 else 0.0) if squad.attacks else _spot
		player.animate()
		player.struck = {}
		police.tick(2)
		nearest = minf(nearest, one.at.distance_to(_spot))
		if one._motion in [Basher.LOW_BLOW, Basher.HIGH_BLOW]:
			blows[one._motion] = int(blows.get(one._motion, 0)) + 1
			for n in one._shapes.size():
				if one._shapes[n].visible:
					shapes[n] = int(shapes.get(n, 0)) + 1
		if not player.struck.is_empty():
			codes[player.struck.get("code", 0)] = int(codes.get(player.struck.get("code", 0), 0)) + 1
			if player.struck.get("code", 0) == Police.SMASHED and not seen:
				seen = true
				var health: int = _stage._health
				_expect("the blow throws him", player._struck(), true)
				_expect("and costs health", [player.mode, player.motion_goal in [84, 87], health - _stage._health], [Skater.MODE_CRASH, true, player._ci(0x34)])
				player.reset_motion()
				player.safe = 0
		if blows.size() == 2 and one._motion == 0:
			break
	print("brute from ", snappedf(from, 0.1), " to ", snappedf(nearest, 0.1), " after ", came, " ticks: blows ", blows, ", arms ", shapes, ", hits by kind ", codes)
	_expect("it comes and strikes low and high", [blows.has(Basher.LOW_BLOW), blows.has(Basher.HIGH_BLOW), seen], [true, true, true])
	_expect("it walked up to him", [nearest <= 41.0, came > 100], [true, true])
	_expect("with three arms, and its own one after", [shapes.size(), one._shapes[0].visible, one._flashes.is_empty()], [3, true, true])
	_expect("it is never knocked over", one.state < 10 or one.state >= Basher.WINDS, true)
	police.remove(-73)
	police.tick(2)
	_expect("it is taken away", police.squads.size() + police.officers.size(), 0)


func _find_spot() -> void:
	# the middle of the area that wakes the first squad, on the ground, and the camera away from it
	var near: Array = _stage._placed()["groups"][0][0]["near"]
	var middle := Vector3((near[0] + near[6]) * 0.5, 0.0, (near[1] + near[7]) * 0.5)
	var floor_at: Dictionary = _stage._skater.probe.ground(middle + Vector3.UP * 60.0, middle + Vector3.DOWN * 60.0)
	_expect("ground in its area", floor_at.is_empty(), false)
	_spot = floor_at.get("position", middle)
	_stage._camera.global_position = Vector3(near[0], 900.0, near[1])
	_stage._camera.look_at(Vector3(near[0], 2000.0, near[1] + 1.0))


func _hunt() -> void:
	var police: Police = _stage._police
	var player: Skater = _stage._skater
	var groups: Array = _stage._placed()["groups"]
	var data: Dictionary = groups[0][0]
	var near: Array = data["near"]
	police.bring(-1, [data])
	_expect("squads", police.squads.size(), 1)
	var squad: Squad = police.squads[0]
	_stage._camera.global_position = squad.at + Vector3(40.0, 20.0, 0.0)
	_stage._camera.look_at(squad.at)
	police.tick(2)
	_expect("in view it is not there", squad.hidden, true)
	_stage._camera.global_position = Vector3(near[0], 900.0, near[1])
	_stage._camera.look_at(Vector3(near[0], 2000.0, near[1] + 1.0))
	police.tick(2)
	_expect("out of view it is there", squad.hidden, false)
	_expect("and sleeps", squad.state, Squad.ASLEEP)
	_find_spot()
	player.global_position = _spot
	player.speed = 0.0
	player.flat = Vector3.ZERO
	var health: int = _stage._health
	var from := squad.at.distance_to(player.global_position)
	var was := -1
	var held_at := -1
	var leapt := -1
	for i in LIMIT:
		player.animate()
		player._held_tick()
		police.tick(2)
		if _trace and (squad.state != was or i % 60 == 0):
			var one := squad.members[0]
			print("trace ", i, " ", NAMES[squad.state], " at ", squad.at.snapped(Vector3.ONE), " far ", snappedf(squad.at.distance_to(player.global_position), 0.1), " speed ", snappedf(squad.speed, 0.01),
					" member ", one.state, " motion ", one._motion, " at ", one.at.snapped(Vector3.ONE), " held ", player.holders)
		was = squad.state
		leapt = i if leapt < 0 and squad.members[0].state == Officer.LEAP else leapt
		held_at = i if held_at < 0 and player.holders > 0 else held_at
		await physics_frame
		if held_at >= 0 and i > held_at + 30:
			break
	_expect("woken", squad.state != Squad.ASLEEP, true)
	print("from ", snappedf(from, 0.1), ", leapt at ", leapt, ", held at ", held_at)
	_expect("it leaps", leapt >= 0, true)
	_expect("it gets hold of him", held_at >= 0, true)
	if held_at >= 0:
		var one: Officer = squad.members[0]
		_expect("it hangs on to him", one.at.distance_to(player.global_position) < 20.0, true)
		player.safe = 1
		for i in 70:
			player._held_tick()
		_expect("it costs health", _stage._health, health - player._ci(0x24))
	squad.dismiss()
	for i in 30:
		player.animate()
		police.tick(2)
	_expect("sent off it lets go", player.holders, 0)
	_expect("and is gone", police.squads.is_empty(), true)
