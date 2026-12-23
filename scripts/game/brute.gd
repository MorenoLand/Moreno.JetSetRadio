class_name Brute
extends Squad
# One big one that comes alone (FUN_00527120): it walks up, and strikes for as long as the player is in its area.


func _choose() -> void:
	# FUN_005268A0
	_ticks = 0
	var zones := police.zones
	_box = zones.box_of(at) if zones and police.box >= 0 else -1
	if _box < 0:
		speed = maxf(speed - float(_numbers["loss"]), 0.0)
		return
	var to := zones.box_of(target())
	_way = zones.way(_box, to, at, target()) if to >= 0 and to != _box else []
	state = STRAIGHT if _way.is_empty() else ON_WAY


func _way_tick() -> void:
	# FUN_00527320
	if police.box >= 0 and _strikes():
		return
	_ticks += 1
	if _ticks > int(_numbers["follow"]) or _way.is_empty():
		state = CHOOSE
	if _way.is_empty():
		speed = maxf(speed - float(_numbers["loss"]), 0.0)
		return
	var to: Vector3 = _way[0][1] - _next
	to.y = 0.0
	_walk(to)
	if to.length_squared() <= speed * speed:
		_box = int(_way[0][0])
		_way.pop_front()
	_hurry(float(_numbers["pace"]))
	_stood += 1
	_call()


func _straight_tick() -> void:
	# FUN_00527820
	if _strikes():
		return
	_stood += 1
	_close_in()
	if _gap < 0.0 or police.zones == null or police.zones.box_of(target()) != _box:
		state = CHOOSE
		return
	_call()


func _strikes() -> bool:
	if not attackable() or not wakes(_wake, _near, at, turn, _was, player.global_position):
		return false
	state = ATTACK
	attacks = true
	return true


func _attack_tick() -> void:
	# FUN_00526980 and FUN_005269B0: until the blow is over
	if not attacks:
		_stood = 0
		state = CHOOSE


func _direct() -> void:
	pass
