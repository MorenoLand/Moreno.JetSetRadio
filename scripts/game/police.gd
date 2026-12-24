class_name Police
extends Node3D
# The groups of enemies the events of a mission bring, and what they share: the boxes they find their way by and the places on the player.
const LOOKS := 4                       # the boxes of where the player is are looked up every fourth tick (FUN_00435260)
const PLACES := 3
const OBJECTS := 19                    # the number of a part of the player is this less its object
const SCAN := [8, 9, 10, 11, 18, 19, 3, 7, 14, 17, 0, 4, 1, 5, 2, 6, 12, 15, 13, 16]      # 0x8FFBF0: the parts of another skater, first come first
const PART_KINDS := [2, 2, 2, 1, 3, 3, 3, 1, 1, 1, 1, 1, 2, 2, 1, 3, 3, 1, 1, 1]     # 0x8FFC78: body 1, arms and legs 2 and 3
const EDGE := 1.1                      # how much wider than the picture what may be seen is (FUN_00509390)
const CLOSE := 100.0
const CHEST := 18                      # the point that is aimed at (+0x75C)
const BULLET := 0.1
const CHEST_HIGH := 10.0               # a shot that missed lands so far below the chest and at one of these distances from it
const LANDS := Vector2(5.0, 15.0)
const TANKS := [10, 30]
const SNIPER := 16
const CAPTAIN := 17
const LASHER := 21
const CASTER := 22
const ROUND_TICKS := 14.0
const ROUND_LASTS := 60
const TRAIL := 30                      # where the player was in so many ticks (0xDD7A40)
const SPARK_LASTS := 300
const CARRIERS := [CAPTAIN, Squad.SHOCKERS, Squad.SPRAYERS[1]]     # the squads with a spot on the back of the first
const ON_MAP := [23, 24, 25]
const BLOWN := 7                       # the kinds of a hit: a blast, and a heavy blow
const SMASHED := 9
const BUMPED := 10                     # somebody who only runs into him
const BLASTS := [EnemyVoices.SHARED + 0x10, 0xD0003, 0xF0003, 0xA0002]     # FUN_0050D5A0
const WOKE := 1
const DONE := 2

signal dropped(at: Vector3, number: int)

var squads: Array[Squad] = []
var posts: Array[Post] = []
var charges: Array[Charges] = []
var heard: Array[Vector3] = []         # where something blew up a tick ago (0xDD7840)
var driving: Array[Vehicle] = []        # the traffic
var cars: Array[Interceptor] = []
var air: Array[Helicopter] = []
var officers: Array = []               # everybody who can touch the player: Officer or Guard
var zones: Zones
var box := -1                          # the one the player is in (0x90A304)
var balls: Array = []                  # {object, radius, now, was}
var rivals: Array = []                 # the other skaters
var _player: Skater
var _camera: Camera3D
var _lights: Array[TailLight] = []
var _hull: Array
var _points: Array
var _graphs: Array = []
var _signs := {}                       # number of the event -> what its groups came to
var _forced: Array = []                # those who wake without their test (flag 0x1000)
var _groups := {}                      # number of the event -> its squads
var _taken := [false, false, false]
var _clock := 0
var stage := "1"
var leaps: Array = []                  # the marks roofs are left from (event 0x26): {at, near, to}
var spots: Spots
var escape := Escape.new()
var voices := EnemyVoices.new()
var _shells: Array[Gas] = []
var _bullets: Array = []
var _bullet_sparks: Array[BulletSpark] = []
var _blasts: Array[Blast] = []
var _sparks: Array[Spark] = []
var _missiles: Array[Missile] = []
var _waves: Array[RailWave] = []
var _pieces: Array[Thrown] = []
var _rounds: Array[Dictionary] = []    # the shells of the tanks: {at, step, does, ticks}
var trail: PackedVector3Array = []
var _trail_at := 0


func setup(placed: Dictionary, player: Skater, camera: Camera3D, character: Dictionary) -> void:
	_player = player
	_camera = camera
	_hull = character["hull"]
	add_child(escape)
	add_child(voices)
	voices.setup(placed.get("groups", []), camera)
	_points = character["points"]
	for district in placed.get("zones", []):
		_graphs.append(district.map(func(graph: Dictionary) -> Zones: return Zones.new(graph)))


## The groups of an event come, and the first one that can brings the spot it carries.
func bring(event: int, group: Array, mark := {}) -> void:
	# FUN_004391D0
	if _groups.has(event):
		return
	_groups[event] = []
	_signs[event] = 0
	var known: Dictionary = Assets.json("enemies")
	for data in group:
		if not data.has("charges") and not known.has(str(int(data["kind"]))) or data["place"].is_empty():
			continue
		var squad: Node3D = Charges.new() if data.has("charges") else Helicopter.new() if int(data["kind"]) in Squad.HELICOPTERS else Rider.new() if int(data["kind"]) == Squad.RIDER else Interceptor.new() if data.has("route") else Tank.new() if int(data["kind"]) in TANKS else Flock.new() if data.has("path") else Post.new() if data.has("posts") else Brute.new() if int(data["kind"]) == Squad.BRUTE else Vandal.new() if int(data["kind"]) in Squad.VANDALS else Captain.new() if data.has("round") and int(data["kind"]) == CAPTAIN else Lasher.new() if int(data["kind"]) == LASHER else Sniper.new() if int(data["kind"]) == SNIPER else Caster.new() if int(data["kind"]) == CASTER else Squad.new()
		add_child(squad)
		squad.setup(self, data, _player)
		squad.set_meta("event", event)
		if not mark.is_empty() and spots and squad.has_method("carry") and (not squad is Squad or squad.kind in CARRIERS):
			squad.carry(mark)
			mark = {}
		(charges if squad is Charges else cars if squad is Interceptor else air if squad is Helicopter else posts if squad is Post else squads).append(squad)
		if squad.has_method("bodies"):
			officers.append_array(squad.bodies())
		_groups[event].append(squad)


## What a group has come to: it woke, or it is done (+0x6E).
func sign_of(squad: Node3D, bit: int) -> void:
	var event: int = squad.get_meta("event", -1)
	if _signs.has(event):
		_signs[event] |= bit


## Whether a group has come to it, or -1 when it is not there.
func came_to(event: int, bit: int) -> int:
	return -1 if not _groups.has(event) else 1 if _signs[event] & bit else 0


## The groups of an event do not wait any more (event 1).
func force(event: int) -> void:
	# FUN_00439420
	for squad in _groups.get(event, []):
		if is_instance_valid(squad) and not squad in _forced:
			_forced.append(squad)


func forced(squad: Node3D) -> bool:
	return squad in _forced


## Whether a squad wakes: it was told to, or its test holds.
func wakes(squad: Node3D, test: int, near: Array, angle: int, was: Vector3) -> bool:
	# FUN_005050B0
	if squad in _forced:
		_forced.erase(squad)
	elif not Squad.wakes(test, near, squad.at, angle, was, _player.global_position):
		return false
	sign_of(squad, WOKE)
	return true


## A wave goes along the rail that is there.
func sweep(from: Vector3, angle: int) -> void:
	# FUN_0050B490
	var wave := RailWave.new()
	add_child(wave)
	wave.voices = voices
	wave.setup(Assets.json("enemies")[str(CASTER)], _player, from, angle)
	_waves.append(wave)


func dismiss(event: int) -> void:
	for squad in _groups.get(event, []):
		if is_instance_valid(squad):
			squad.dismiss()
	_groups.erase(event)


func remove(event: int) -> void:
	# FUN_004392F0
	for squad in _groups.get(event, []):
		if is_instance_valid(squad):
			squad.gone = true
	_groups.erase(event)


func dismiss_all() -> void:
	for event in _groups.keys():
		dismiss(event)


func tick(district: int) -> void:
	_clock += 1
	var here := _player.global_position
	if zones == null or _clock % LOOKS == 0:
		for graph in _graphs[district] if district >= 0 and district < _graphs.size() else []:
			if graph.box_of(here) >= 0:
				zones = graph
				break
	box = zones.box_of(here) if zones else -1
	if rivals.is_empty() and squads.is_empty() and posts.is_empty() and cars.is_empty() and air.is_empty() and charges.is_empty() and _missiles.is_empty() and _waves.is_empty() and _shells.is_empty() and _blasts.is_empty() and _sparks.is_empty() and _pieces.is_empty() and _rounds.is_empty() \
			and not driving.any(func(v: Vehicle) -> bool: return v.near(here)):
		voices.tick()
		return
	if trail.is_empty():
		trail.resize(TRAIL)
		trail.fill(_chest())
	_trail_at = (_trail_at + 1) % TRAIL
	trail[_trail_at] = _chest()
	follow(balls, _player.anim.balls(_hull), _hull)
	for squad in squads.duplicate():
		squad.balls = balls
		squad.tick()
		if squad.gone:
			for member in squad.members:
				if member.holds >= 0:
					leave(member.holds)
			for body in squad.bodies():
				officers.erase(body)
			if not squad.carried.is_empty():
				spots.drop(squad.carried)
			squads.erase(squad)
			squad.queue_free()
	_player.holders = _taken.count(true)
	for lying in charges.duplicate():
		if not lying.gone:
			lying.tick(here)
		if lying.gone:
			charges.erase(lying)
			lying.queue_free()
	for post in posts.duplicate():
		post.tick()
		if post.gone:
			for member in post.bodies():
				officers.erase(member)
			posts.erase(post)
			if (post is Flock or post is Sniper) and not post.carried.is_empty():
				spots.drop(post.carried)
			post.queue_free()
	for car in cars.duplicate():
		car.tick()
		if car.gone:
			cars.erase(car)
			car.queue_free()
	for flier in air.duplicate():
		if not flier.gone:
			flier.tick()
			continue
		for spark in flier.left:
			_sparks.erase(spark)
			spark.queue_free()
		if not flier.carried.is_empty():
			spots.drop(flier.carried)
		air.erase(flier)
		flier.queue_free()
	for wave in _waves.duplicate():
		wave.tick(balls)
		if wave.gone:
			_waves.erase(wave)
			wave.queue_free()
	for missile in _missiles.duplicate():
		missile.tick(_camera)
		if missile.state == Missile.GONE:
			_missiles.erase(missile)
			missile.queue_free()
	for piece in _pieces.duplicate():
		piece.tick()
		if piece.landed:
			dropped.emit(piece.to, piece.number)
			_pieces.erase(piece)
			piece.queue_free()
	_rounds_tick()
	_gas_tick()
	_bullets_tick()
	_blasts_tick()
	for spark in _sparks.duplicate():
		spark.tick(spark.get_meta("place"), spark.global_position.distance_to(here), _camera)
		if spark.done():
			_sparks.erase(spark)
			spark.queue_free()
	_crash()
	_strike()
	_meet_rivals()
	_forced = _forced.filter(func(s: Variant) -> bool: return is_instance_valid(s) and not s.gone)
	for event in _groups:
		# FUN_00508410: nobody of it is left
		if not _groups[event].is_empty() and _groups[event].all(func(s: Variant) -> bool: return not is_instance_valid(s) or s.gone):
			_signs[event] |= DONE
	voices.tick()


## Where everybody is that the camera of a large spot shows (FUN_004A7180).
func places() -> Array:
	return (officers + cars + air + posts + driving).filter(func(one: Object) -> bool: return one.get("hidden") != true).map(func(one: Object) -> Vector3: return one.get("at"))


static func follow(kept: Array, now: Array, hull: Array) -> void:
	for i in now.size():
		if kept.size() <= i:
			kept.append({"object": int(hull[i][0]), "radius": float(now[i][1]), "now": now[i][0]})
		kept[i]["was"] = kept[i]["now"]
		kept[i]["now"] = now[i][0]


func _meet_rivals() -> void:
	# FUN_004D6280: a skater that plays a recording is only pushed, the player is hit as by an enemy, and that goes before all the others
	for rival: Rival in rivals:
		rival.follow()
	for rival: Rival in rivals:
		var others := balls.duplicate()
		for other: Rival in rivals:
			others.append_array(other.balls if other != rival else [])
		rival.touched = int(_contact(rival.balls, others).get("part", 0))
	var theirs := []
	for rival: Rival in rivals:
		theirs.append_array(rival.balls)
	var hit := _contact(balls, theirs)
	_player.struck = hit if not hit.is_empty() else _player.struck


static func _contact(mine: Array, others: Array) -> Dictionary:
	for part: int in SCAN:
		var hit := {}
		var parts := []
		for other: Dictionary in others.filter(func(ball: Dictionary) -> bool: return OBJECTS - int(ball["object"]) == part):
			for ball: Dictionary in mine:
				if (other["now"] as Vector3).distance_to(ball["now"]) >= float(other["radius"]) + float(ball["radius"]):
					continue
				var moved: Vector3 = other["now"] - other["was"]
				parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
				if hit.is_empty():
					hit = {"own": ball["now"], "own_was": ball["was"], "was": other["was"], "moved": moved}
				hit["pace"] = maxf(moved.length(), float(hit.get("pace", 0.0)))
		if not hit.is_empty():
			hit["part"] = parts[0] if parts.count(parts[0]) == parts.size() else 1
			return hit
	return {}


func _crash() -> void:
	# FUN_0049C130 with FUN_005AA2D0: the boxes of the vehicles touch each other, and each finds out in the next tick
	var boxes := cars.map(func(c: Interceptor) -> PackedVector3Array: return c.corners())
	for car in cars:
		car.contacts = []
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			if not boxes[i].is_empty() and not boxes[j].is_empty() and _meet(boxes[i], boxes[j]):
				cars[i].contacts.append(cars[j])
				cars[j].contacts.append(cars[i])
	for flier in air:
		for i in cars.size() if flier.rams() else 0:
			if not boxes[i].is_empty() and cars[i].meets(flier.anchor, float(Helicopter.BALL[1])) != Vector3.INF:
				cars[i].contacts.append(flier)
	for car in cars:
		car.contacts.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.anchor.distance_squared_to(car.anchor) < b.anchor.distance_squared_to(car.anchor))


static func _meet(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	# corners 0, 1, 3 and 4 of a box give its edges
	var ways: Array[Vector3] = []
	for box in [a, b]:
		ways.append_array([box[1] - box[0], box[3] - box[0], box[4] - box[0]])
	for i in 3:
		for j in range(3, 6):
			ways.append(ways[i].cross(ways[j]))
	for way in ways:
		if way.length_squared() < 0.000001:
			continue
		var one := Array(a).map(func(p: Vector3) -> float: return p.dot(way))
		var two := Array(b).map(func(p: Vector3) -> float: return p.dot(way))
		if one.max() < two.min() or two.max() < one.min():
			return false
	return true


func shoot(from: Vector3, aim: int) -> void:
	var clouds: Array = Assets.json("enemies")["clouds"]
	var gas := Gas.new()
	add_child(gas)
	gas.player = _player
	gas.probe = _probe()
	gas.voices = voices
	gas.setup(from, aim, clouds[(2 if stage == "2" else 0) + randi() % 2])
	_shells.append(gas)


## Whether nothing stands between a place and the player (FUN_0050D4D0 with 2).
func clear(from: Vector3) -> bool:
	return _probe().ground(from, _chest(), 3).is_empty()


## A shot: the wall between stops it, any but a wild one is felt for a tick where the player was when it was fired, and what missed lands near him.
func fire(from: Vector3, hits: bool) -> void:
	_bullets.append({"from": from, "to": _chest(), "hits": hits, "ticks": 0})


func _chest() -> Vector3:
	return hold_point(CHEST)


## Where the player was so many ticks ago.
func trail_at(ticks: int) -> Vector3:
	return trail[posmod(_trail_at - ticks, TRAIL)]


func camera_up() -> Vector3:
	return _camera.global_basis.y


## The spot somebody at a place stands before, done or not (FUN_004A6B50).
## Those the map of the pause shows (FUN_00507080): the captain, three kinds of squads and the helicopters that still fly.
func on_map() -> Array:
	var out := []
	for squad in squads + posts:
		if squad.kind == CAPTAIN or squad.kind in ON_MAP:
			out.append_array(squad.bodies().filter(func(who: Node3D) -> bool: return who.visible).map(func(who: Node3D) -> Array: return ["captain" if squad.kind == CAPTAIN else "enemy", who.at]))
	return out + air.filter(func(flier: Helicopter) -> bool: return flier.visible and not flier._burst).map(func(flier: Helicopter) -> Array: return ["helicopter", flier.at])


func spot_at(at: Vector3) -> Dictionary:
	var found := {}
	for spot: Dictionary in spots.list if spots else []:
		if spot["sides"].all(func(side: Plane) -> bool: return side.distance_to(at) <= 0.0):
			found = spot
	return found


func _probe() -> WorldProbe:
	return squads[0].probe if not squads.is_empty() else _player.probe


func _bullets_tick() -> void:
	# FUN_0050D3C0
	for bullet in _bullets.duplicate():
		bullet["ticks"] += 1
		if bullet["ticks"] == 1:
			bullet["hits"] = bullet["hits"] and _player.safe <= 0
			bullet["met"] = _probe().ground(bullet["from"], bullet["to"], 3)
			continue
		if bullet["ticks"] == 3:
			# FUN_0050CE80
			var off := Vector3(randf_range(LANDS.x, LANDS.y), 0.0, 0.0).rotated(Vector3.UP, randf() * TAU)
			var below := _chest() + off + Vector3.DOWN * CHEST_HIGH
			bullet["met"] = _probe().ground(below + Vector3.UP * LANDS.x, below + Vector3.DOWN * LANDS.x, 3)
			continue
		if bullet["ticks"] == 4 or not bullet["met"].is_empty():
			_bullets.erase(bullet)
			if not bullet["met"].is_empty():
				var spark := BulletSpark.new()
				add_child(spark)
				spark.setup(bullet["met"]["position"], bullet["met"]["normal"], Assets.json("enemies")["effects"]["bullet"])
				_bullet_sparks.append(spark)
				if bullet["ticks"] == 4:
					voices.say(spark, EnemyVoices.SHARED + 17)
			continue
		if bullet["hits"] and balls.any(func(ball: Dictionary) -> bool: return ball["now"].distance_to(bullet["to"]) < float(ball["radius"]) + BULLET):
			_bullets.erase(bullet)
			_player.shot = true
			_player.shot_from = bullet["to"]
	for spark: BulletSpark in _bullet_sparks.filter(func(s: BulletSpark) -> bool: return not s.tick()):
		_bullet_sparks.erase(spark)
		spark.queue_free()


## Something blows up; `by` is what: anything, a missile of either helicopter, a shell of a tank.
func burst(at: Vector3, by := 0) -> void:
	# FUN_0050DED0
	var blast := Blast.new()
	add_child(blast)
	blast.setup(at, Assets.json("enemies")["effects"])
	voices.say(blast, BLASTS[by])
	_blasts.append(blast)


func launch(from: Vector3, to: Vector3, made: Dictionary, by: int) -> void:
	# FUN_005167C0
	var missile := Missile.new()
	add_child(missile)
	missile.setup(self, _player, from, to, made)
	missile.by = by
	_missiles.append(missile)


## The shell of a big gun: nobody sees it, and it bursts on what it meets.
func lob(from: Vector3, to: Vector3) -> void:
	# FUN_0053FCC0 and FUN_0053F980
	_rounds.append({"at": from, "step": (to - from) / ROUND_TICKS, "ticks": -1, "met": false})


func _rounds_tick() -> void:
	# FUN_0053FBB0
	for shell in _rounds.duplicate():
		if shell["met"] or shell["ticks"] > ROUND_LASTS:
			_rounds.erase(shell)
			if shell["met"]:
				burst(shell["at"], BLASTS.size() - 1)
			continue
		if shell["ticks"] >= 0:
			var hit := _probe().ground(shell["at"], shell["at"] + shell["step"], 3)
			shell["met"] = not hit.is_empty()
			ParkedCar.feels(hit, ParkedCar.BLAST)
			shell["at"] = hit.get("position", shell["at"] + shell["step"])
		shell["ticks"] += 1


func throw_down(from: Vector3, to: Vector3, number: int) -> void:
	# FUN_005370D0
	var piece := Thrown.new()
	add_child(piece)
	piece.setup(from, to, number)
	_pieces.append(piece)


func spark(at: Vector3, lasts := SPARK_LASTS, felt := true) -> Spark:
	# FUN_0050CC20: the current stays for a while where a stream ends
	var left := Spark.new()
	add_child(left)
	left.setup(Assets.json("enemies")["effects"])
	left.lasts = lasts
	left.felt = felt
	left.global_position = at
	left.set_meta("place", at)
	_sparks.append(left)
	return left


func _blasts_tick() -> void:
	heard.clear()
	for blast in _blasts.duplicate():
		var before: Vector3 = blast.middle()
		blast.tick()
		var look: Vector3 = blast.look()
		if look != Vector3.INF:
			ParkedCar.feels(_probe().ground(look + Vector3.UP * Blast.ABOVE, look, 3), ParkedCar.BLAST)
		blast.set_meta("before", before if before != Vector3.INF else blast.middle())
		if blast.heard():
			heard.append(blast.position)
		if blast.done:
			_blasts.erase(blast)
			blast.queue_free()


func _gas_tick() -> void:
	for gas in _shells.duplicate():
		gas.tick()
		if gas.touches(balls):
			_player.gassed = true
		if gas.state == Gas.GONE:
			_shells.erase(gas)
			gas.queue_free()


func _strike() -> void:
	# FUN_0051B8A0 and FUN_004999F0: the bodies of those who stand, walk or leap touch the player, and the fist of a stretched arm
	var parts: Array = []
	for car: Object in cars + posts.filter(func(p: Post) -> bool: return p is Tank) + driving.filter(func(v: Vehicle) -> bool: return v.near(_player.global_position)):
		# FUN_004FCAA0: a car throws whoever it touches (code 5)
		for ball in balls:
			if car.meets(ball["now"], float(ball["radius"])) == Vector3.INF or not _player.struck.is_empty() and _player.struck.get("code", 0) != 5:
				continue
			parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
			_player.struck = {"code": 5, "own": ball["now"], "own_was": ball["was"], "was": car.anchor_was, "moved": car.anchor - car.anchor_was, "pace": car.anchor.distance_to(car.anchor_was)}
	for thing: Node3D in air.filter(func(flier: Helicopter) -> bool: return flier.rams()) + _missiles:
		var place: Vector3 = thing.anchor if thing is Helicopter else thing.at
		var before: Vector3 = thing.anchor_was if thing is Helicopter else thing.was
		for ball in balls:
			if not (thing.meets(ball["now"], float(ball["radius"])) if thing is Helicopter else thing.touches(ball)):
				continue
			if thing is Missile:
				thing.touched = true
			if not _player.struck.is_empty() and _player.struck.get("code", 0) != 5:
				continue
			parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
			_player.struck = {"code": 5, "own": ball["now"], "own_was": ball["was"], "was": before, "moved": place - before, "pace": place.distance_to(before)}
	for caster: Caster in posts.filter(func(p: Post) -> bool: return p is Caster):
		var middle := caster.current()
		for ball in balls if middle != Vector3.INF else []:
			if middle.distance_to(ball["now"]) >= Caster.GIRTH + float(ball["radius"]) or not _player.struck.is_empty() and _player.struck.get("code", 0) != 5:
				continue
			parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
			_player.struck = {"code": 5, "own": ball["now"], "own_was": ball["was"], "was": middle, "moved": Vector3.ZERO, "pace": 0.0}
	for blast in _blasts:
		var middle := blast.middle()
		for ball in balls if middle != Vector3.INF else []:
			if middle.distance_to(ball["now"]) >= Blast.RADIUS + float(ball["radius"]) or not _player.struck.is_empty() and _player.struck.get("code", 0) != BLOWN:
				continue
			parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
			var before: Vector3 = blast.get_meta("before")
			_player.struck = {"code": BLOWN, "own": ball["now"], "own_was": ball["was"], "was": before, "moved": middle - before, "pace": middle.distance_to(before)}
	for squad in squads:
		if (squad.kind == Squad.SHOCKERS or squad.kind in Squad.SPRAYERS) and squad.members.any(func(m: Officer) -> bool: return m.shocks(balls)):
			_player.shocked = true
	if _sparks.any(func(s: Spark) -> bool: return s.touches(balls, s.global_position.distance_to(_player.global_position))):
		_player.shocked = true
	if air.any(func(flier: Helicopter) -> bool: return flier.shocks(balls)):
		_player.shocked = true
	for basher: Basher in officers.filter(func(o: Node3D) -> bool: return o is Basher):
		# FUN_005185A0
		var fist := basher.blow()
		for ball in balls if fist != Vector3.INF else []:
			if fist.distance_to(ball["now"]) >= Basher.FIST + float(ball["radius"]) or not _player.struck.is_empty() and _player.struck.get("code", 0) != SMASHED:
				continue
			parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
			_player.struck = {"code": SMASHED, "own": ball["now"], "own_was": ball["was"], "was": basher.blow_from, "moved": fist - basher.blow_from, "pace": fist.distance_to(basher.blow_from)}
	for lasher: Lasher in officers.filter(func(o: Node3D) -> bool: return o is Lasher):
		for link in lasher.lash():
			for ball in balls:
				if (link["now"] as Vector3).distance_to(ball["now"]) >= Lasher.LASH_GIRTH + float(ball["radius"]):
					continue
				voices.say(lasher, 0x15000A, 0, true)       # FUN_0053C700
				if not _player.struck.is_empty() and _player.struck.get("code", 0) != SMASHED:
					continue
				parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
				_player.struck = {"code": SMASHED, "own": ball["now"], "own_was": ball["was"], "was": link["was"], "moved": link["now"] - link["was"], "pace": (link["now"] as Vector3).distance_to(link["was"])}
	if _player.struck.is_empty():
		_touch(officers, parts)
		for flier in air:
			for ball in balls if not flier.rams() else []:
				if flier.meets(ball["now"], float(ball["radius"])):
					parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
					if _player.struck.is_empty():
						_player.struck = {"own": ball["now"], "own_was": ball["was"], "was": flier.body_was, "moved": flier.body - flier.body_was}
					_player.struck["pace"] = maxf(flier.body.distance_to(flier.body_was), float(_player.struck.get("pace", 0.0)))
	if _player.struck.is_empty() and not (_player.gassed or _player.shocked or _player.shot):
		_touch(squads.filter(func(o: Squad) -> bool: return o is Vandal), parts)
		if not _player.struck.is_empty():
			_player.struck["code"] = BUMPED
	if not parts.is_empty():
		_player.struck["part"] = parts[0] if parts.count(parts[0]) == parts.size() else 1


func _touch(who: Array, parts: Array) -> void:
	for officer in who:
		if not officer.strikes():
			continue
		for ball in balls:
			for limb in officer.limbs():
				if Geometry3D.get_closest_point_to_segment(ball["now"], limb[0], limb[1]).distance_to(ball["now"]) >= float(limb[2]) + float(ball["radius"]):
					continue
				parts.append(PART_KINDS[OBJECTS - int(ball["object"])])
				var moved: Vector3 = officer.at - officer.was
				var pace := maxf(moved.length(), float(_player.struck.get("pace", 0.0)))
				if _player.struck.is_empty():
					_player.struck = {"own": ball["now"], "own_was": ball["was"], "was": Geometry3D.get_closest_point_to_segment(ball["now"], limb[0], limb[1]) - moved, "moved": moved}
				_player.struck["pace"] = pace


## A vehicle pulls a streak between two points of what `from` gives, `picture` is its name in the list.
func light(picture: String, holder: Node3D, ends: Array, from: Callable) -> void:
	_lights.append(TailLight.new(_camera, Assets.texture(str(Assets.json("enemies")["streaks"][picture])), holder, ends, from))


## The streaks hang on the camera, which has to be where it belongs before.
func shine() -> void:
	for one in _lights:
		one.tick()
	_lights = _lights.filter(func(one: TailLight) -> bool: return not one.over)


## Whether the camera sees a place within a distance (FUN_00509390).
func seen(at: Vector3, range_of: float) -> bool:
	var to := at - _camera.global_position
	var far := to.length()
	if far > range_of or far == 0.0:
		return false
	var wide := 2.0 * atan(tan(deg_to_rad(_camera.fov) * 0.5) * 4.0 / 3.0)
	var edge := EDGE + ((1.0 - far / CLOSE) * 0.5 if far < CLOSE else 0.0)
	return (-_camera.global_basis.z).angle_to(to) * 2.0 <= wide * edge


func take() -> int:
	var free := _taken.find(false)
	if free >= 0:
		_taken[free] = true
		_player.holders = _taken.count(true)
	return free


func leave(place: int) -> void:
	_taken[place] = false
	_player.holders = _taken.count(true)


func hold_point(point: int) -> Vector3:
	# FUN_004D6010
	var skeleton := _player.anim.skeleton()
	var p: Array = _points[point]
	return skeleton.global_transform * skeleton.get_bone_global_pose(mini(int(p[0]), skeleton.get_bone_count() - 1)) * Vector3(p[1], p[2], p[3])
