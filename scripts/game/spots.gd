class_name Spots
extends Node3D
# The places of a stage that can be sprayed, with what is on the walls there.
const SMALL_TICKS := 32                # +9 a tick until 288

var list: Array = []                   # {data, node, decal, icon, tagged, next, face, sides, size, count, counts, first, by}


func _init(spots: Array, mission: Mission) -> void:
	for sd in spots:
		var quad: Array = sd.get("quad", [])
		if quad.is_empty() or (mission and mission.leaves_out(int(sd["district"]), int(sd["number"]))):
			continue
		var holder := Node3D.new()
		add_child(holder)
		var decal := Paint.new(quad)
		holder.add_child(decal)
		if not (sd["mark"] as Array).is_empty():
			var mark := Paint.new(sd["mark"], true)
			holder.add_child(mark)
			mark.cover(1000, 0.0, Graffiti.mark())
		var front: Array = sd.get("front", [0.0, 0.0, 1.0])
		var yaw := atan2(float(front[0]), float(front[2]))
		# the volume the skater tags from: a point and the outward normal of each side
		var sides: Array = sd["volume"].map(func(v: Array) -> Plane: return Plane(Vector3(v[3], v[4], v[5]), Vector3(v[0], v[1], v[2])))
		var where: Array = sd["pos"] if sd["points"].is_empty() else sd["points"][0]
		var first := Vector3(where[0], where[1], where[2])
		var icon := Sprite3D.new()
		icon.texture = Assets.texture("images/sprayy.png")
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.pixel_size = 0.12
		icon.shaded = false
		icon.position = first + Vector3.UP * 14.0
		holder.add_child(icon)
		list.append({"data": sd, "node": holder, "decal": decal, "icon": icon, "tagged": false, "next": 0,
				"face": yaw + PI, "sides": sides, "by": null, "size": int(sd["level"]) - 1, "count": 0,
				"counts": mission != null and mission.counts(int(sd["district"]), int(sd["number"])),
				"first": first})


## A spot somebody carries (FUN_00506A80): its picture goes with the bones of the figure, and `move` says where it is.
func carry(sd: Dictionary, figure: Skeleton3D) -> Dictionary:
	var holder := Node3D.new()
	add_child(holder)
	var icon := Sprite3D.new()
	icon.texture = Assets.texture("images/sprayy.png")
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.pixel_size = 0.12
	icon.shaded = false
	holder.add_child(icon)
	var sp := {"data": sd.duplicate(), "node": holder, "decal": Paint.new(sd["quad"], false, figure), "icon": icon, "tagged": false, "next": 0, "face": 0.0, "sides": [],
			"by": null, "size": maxi(int(sd["level"]) - 1, 0), "count": 0, "counts": false, "first": Vector3.ZERO, "open": false}
	list.append(sp)
	return sp


## Where the carrier of a spot is now, and whether it can be sprayed there.
func move(sp: Dictionary, frame: Transform3D, open: bool) -> void:
	# FUN_004A6DA0
	var sd: Dictionary = sp["data"]
	sp["open"] = open and not sp["tagged"]
	sp["sides"] = sd["volume"].map(func(v: Array) -> Plane: return Plane((frame.basis * Vector3(v[3], v[4], v[5])).normalized(), frame * Vector3(v[0], v[1], v[2])))
	sp["first"] = frame * Vector3(sd["pos"][0], sd["pos"][1], sd["pos"][2])
	var front := frame.basis * Vector3(sp.get_or_add("front", sd["front"])[0], sp["front"][1], sp["front"][2])
	sd["front"] = [front.x, front.y, front.z]


func drop(sp: Dictionary) -> void:
	list.erase(sp)
	sp["node"].queue_free()


func near(at: Vector3) -> int:
	# FUN_004A6B50: behind all six sides of a spot that is not done; where two overlap the later one is taken
	var found := -1
	for i in list.size():
		var sp: Dictionary = list[i]
		if not sp["tagged"] and sp.get("open", true) and int(sp["count"]) == 0 and sp["sides"].all(func(side: Plane) -> bool: return side.distance_to(at) <= 0.0):
			found = i
	return found


func tick() -> void:
	for i in list.size():
		var sp: Dictionary = list[i]
		var icon: Sprite3D = sp["icon"]
		if int(sp["count"]) > 0:
			sp["count"] = int(sp["count"]) - 1
			(sp["decal"] as Paint).cover(0, float(SMALL_TICKS - int(sp["count"])) * Paint.FULL / SMALL_TICKS, Graffiti.picture(sp["size"]))
			if int(sp["count"]) == 0:
				finish(sp)
				var by: Tagger = sp["by"]
				if by:
					by.finished.emit()
				if by and by.goals():
					by.goals().sprayed()
		icon.visible = not sp["tagged"] and sp.get("open", true)
		if not sp["tagged"]:
			icon.position = (sp["first"] as Vector3) + Vector3.UP * (14.0 + sin(Time.get_ticks_msec() * 0.004 + i) * 1.5)


func finish(sp: Dictionary) -> void:
	sp["tagged"] = true
	(sp["decal"] as Paint).cover(1000, 0.0, Graffiti.picture(sp["size"]))
