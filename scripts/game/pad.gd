class_name Pad
extends RefCounted
# What moves a skater: the stick and the buttons of the player. Recording answers the same from a file.

var latch := false                     # a press of the jump button waiting for the tick


func step() -> void:
	pass


## The stick as the game's input object holds it: x the angle in 16 bit units of a turn, y the length from 0 to 1.
func stick() -> Vector2:
	# Up is zero, right is a quarter turn the positive way: FUN_004E8970 returns the signed byte +0x6E times 256. The pad builds
	# that byte in FUN_004AD010 from the axes, DAT_00DF9DF0 = FUN_00496570(axis1, -axis0), whose cases of a zero
	# component read: forward 0, right +0x4000, back 0x8000, left -0x4000; the digital fallback of FUN_004E91C0
	# gives the same bytes to the buttons of FUN_005966B0 (id 0 up 0x00, 1 down 0x80, 2 left 0xC0, 3 right 0x40).
	# The length is 0..1 in 255 steps (FUN_004E8990 returns +0x6F / 255)
	var x := Input.get_action_strength("right") - Input.get_action_strength("left")
	var y := Input.get_action_strength("down") - Input.get_action_strength("up")
	var len := sqrt(x * x + y * y)
	return made(int(roundf(atan2(x, -y) / TAU * 256.0)), int(clampf(len, 0.0, 1.0) * 255.0)) if len >= 0.01 else Vector2.ZERO


static func made(angle: int, length: int) -> Vector2:
	return Vector2(float((((angle & 0xFF) ^ 0x80) - 0x80) * 256), length / 255.0)


## The press of the jump button this tick (FUN_004E8910: held now and not held a tick ago). Asking takes it.
func jump_pressed() -> bool:
	var pressed := latch or Input.is_action_just_pressed("jump")
	latch = false
	return pressed


func jump_down() -> bool:
	return Input.is_action_pressed("jump")


func spray_pressed() -> bool:
	return Input.is_action_just_pressed("spray")


func boost_held() -> bool:
	return Input.is_action_pressed("boost")


func boost_pressed() -> bool:
	return Input.is_action_just_pressed("boost")
