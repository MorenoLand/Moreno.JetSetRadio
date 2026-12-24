class_name Fade
# Makes meshes clearer by an amount taken off the alpha of their materials (FUN_005B4E80). `transparency` of a mesh does nothing in the
# compatibility renderer, so a cleared mesh wears copies of its materials, and its own again once it is solid.

const KEPT := &"cleared"


static func all(node: Node, by: float) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		one(mesh, by)


static func one(mesh: MeshInstance3D, by: float) -> void:
	if mesh.mesh == null or mesh.is_in_group(Shadows.GROUP) or by <= 0.0 and not mesh.has_meta(KEPT):
		return
	if by <= 0.0:
		var own: Array = mesh.get_meta(KEPT)
		for i in own.size():
			mesh.set_surface_override_material(i, own[i])
		mesh.remove_meta(KEPT)
		return
	if not mesh.has_meta(KEPT):
		mesh.set_meta(KEPT, range(mesh.mesh.get_surface_count()).map(func(i: int) -> Material: return mesh.get_surface_override_material(i)))
		for i in mesh.mesh.get_surface_count():
			var from := mesh.get_active_material(i) as BaseMaterial3D
			if from:
				var made := from.duplicate() as BaseMaterial3D
				if made.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
					# a solid one still hides its own far side; cut-out pictures have holes that must not hide anything
					made.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS if made.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
					made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				made.set_meta(KEPT, from.albedo_color.a)
				mesh.set_surface_override_material(i, made)
	for i in mesh.mesh.get_surface_count():
		var paint := mesh.get_surface_override_material(i) as BaseMaterial3D
		if paint and paint.has_meta(KEPT):
			paint.albedo_color.a = clampf(float(paint.get_meta(KEPT)) - by, 0.0, 1.0)
