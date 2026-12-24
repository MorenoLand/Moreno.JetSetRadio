class_name Spots
extends Node3D
# The places of a stage that can be sprayed, with what is on the walls there.
const SMALL_TICKS := 32                # +9 a tick until 288
const MARKERS := ["models/marker0.glb", "models/marker1.glb"]     # over a spot, and over one the mission has marked
const TURN := 120                      # frames of their motion

var busy := -1                         # the one that is being sprayed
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
		var icon := _marker(holder, 1 if mission != null and mission.marked(int(sd["district"]), int(sd["number"])) else 0)
		list.append({"data": sd, "node": holder, "decal": decal, "icon": icon, "turned": 0, "tagged": false, "next": 0,
				"face": yaw + PI, "sides": sides, "by": null, "size": int(sd["level"]) - 1, "count": 0,
				"counts": mission != null and mission.counts(int(sd["district"]), int(sd["number"])),
				"first": first})


## A spot somebody carries (FUN_00506A80): its picture goes with the bones of the figure, and `move` says where it is.
func carry(sd: Dictionary, figure: Skeleton3D) -> Dictionary:
	var holder := Node3D.new()
	add_child(holder)
	var icon := _marker(holder, 0)
	var sp := {"data": sd.duplicate(), "node": holder, "turned": 0, "decal": Paint.new(sd["quad"], false, figure), "icon": icon, "tagged": false, "next": 0, "face": 0.0, "sides": [],
			"by": null, "size": maxi(int(sd["level"]) - 1, 0), "count": 0, "counts": false, "first": Vector3.ZERO, "open": false}
	list.append(sp)
	return sp


func _marker(holder: Node3D, colour: int) -> Node3D:
	var icon := Assets.model(MARKERS[colour])
	holder.add_child(icon)
	icon.set_meta("figure", Figure.of(icon, MARKERS[colour], [TURN]))
	return icon


## Where the carrier of a spot is now, and whether it can be sprayed there.
func move(sp: Dictionary, frame: Transform3D, open: bool) -> void:
	# FUN_004A6DA0
	var sd: Dictionary = sp["data"]
	sp["open"] = open and not sp["tagged"]
	sp["carried"] = frame
	sp["sides"] = sd["volume"].map(func(v: Array) -> Plane: return Plane((frame.basis * Vector3(v[3], v[4], v[5])).normalized(), frame * Vector3(v[0], v[1], v[2])))
	var points: Array = sp.get_or_add("points", sd["points"])
	sd["points"] = points.map(func(p: Array) -> Array:
		var there := frame * Vector3(p[0], p[1], p[2])
		return [there.x, there.y, there.z])
	sp["first"] = frame * Vector3(sd["pos"][0], sd["pos"][1], sd["pos"][2])
	var front := frame.basis * Vector3(sp.get_or_add("front", sd["front"])[0], sp["front"][1], sp["front"][2])
	sd["front"] = [front.x, front.y, front.z]
	sp["face"] = atan2(front.x, front.z) + PI
	var over: Array = sp.get_or_add("marker", sd["marker"])
	var there := frame * Vector3(over[0], over[1], over[2])
	sd["marker"] = [there.x, there.y, there.z] + over.slice(3)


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
		var icon: Node3D = sp["icon"]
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
		icon.visible = not sp["tagged"] and sp.get("open", true) and i != busy
		if icon.visible:
			# FUN_0042BA20: it turns by its motion and faces the camera
			var over: Array = sp["data"]["marker"]
			sp["turned"] = (int(sp["turned"]) + 1) % TURN
			var figure: Figure = icon.get_meta("figure")
			figure.show(figure.pose(0, float(sp["turned"])))
			var view := get_viewport().get_camera_3d()
			icon.global_transform = Transform3D((view.global_basis.orthonormalized() if view else Basis.IDENTITY).scaled_local(Vector3(over[3], over[4], over[5])), Vector3(over[0], over[1], over[2]))


func finish(sp: Dictionary) -> void:
	sp["tagged"] = true
	(sp["decal"] as Paint).cover(1000, 0.0, Graffiti.picture(sp["size"]))
