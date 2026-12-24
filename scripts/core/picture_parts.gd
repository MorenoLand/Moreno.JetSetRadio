class_name PictureParts
# A picture of the game's sheets: a list of parts, each with a place, a size, a colour and a rectangle of a sheet (tools/interface.py).


## The same parts in another colour.
static func tinted(parts: Array, color: int) -> Array:
	return parts.map(func(part: Dictionary) -> Dictionary: return part.merged({"color": color}, true))


static func draw(on: CanvasItem, parts: Array, at := Vector2.ZERO, scale_by := 1.0) -> void:
	for part in parts:
		var sheet := Assets.texture(part["sheet"])
		if sheet == null:
			continue
		var place: Array = part["place"]
		var uv: Array = part["uv"]
		var whole := sheet.get_size()
		var target := Rect2(at + Vector2(place[0], place[1]) * scale_by, Vector2(place[2], place[3]) * scale_by)
		target.size *= Vector2(-1.0 if part["flip"][0] else 1.0, -1.0 if part["flip"][1] else 1.0)
		on.draw_texture_rect_region(sheet, target, Rect2(uv[0] * whole.x, uv[1] * whole.y, (uv[2] - uv[0]) * whole.x, (uv[3] - uv[1]) * whole.y),
				Color.hex((int(part["color"]) & 0xFFFFFF) << 8 | 0xFF))
