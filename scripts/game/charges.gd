class_name Charges
extends Node3D
# Charges that lie hidden (FUN_00504D70): one goes off some time after the player came near it, and at once when another one does beside it.
const NEAR := 100.0
const BESIDE := 30.0
const BURNS := 60
enum {LIES, LIT, GOES_OFF}

var police: Police
var gone := false
var left: Array[Dictionary] = []       # {at, does, ticks}
var _leaving := false


func setup(owner_police: Police, data: Dictionary, _skater: Skater) -> void:
	police = owner_police
	for p: Array in data["charges"]:
		left.append({"at": Vector3(p[0], p[1], p[2]), "does": LIES, "ticks": 0})


func dismiss() -> void:
	_leaving = true


func tick(here: Vector3) -> void:
	var called := police.forced(self)
	for charge: Dictionary in left.duplicate():
		var at: Vector3 = charge["at"]
		if charge["does"] == GOES_OFF:
			police.burst(at)
			left.erase(charge)
		elif police.heard.any(func(blast: Vector3) -> bool: return blast.distance_to(at) < BESIDE):
			charge["does"] = GOES_OFF
		elif charge["does"] == LIT:
			charge["ticks"] += 1
			charge["does"] = LIT if charge["ticks"] < BURNS else GOES_OFF
			if charge["does"] == LIT:
				police.voices.feed(EnemyVoices.FUSES, at)
		elif called or at.distance_to(here) <= NEAR:
			charge["does"] = LIT
		elif _leaving:
			left.erase(charge)
	gone = gone or left.is_empty()
